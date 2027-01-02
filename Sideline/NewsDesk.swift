import SwiftUI
import Translation

private struct Edition: Codable {
    var feeds: [FeedSource: [Story]] = [:]
    var sync: [FeedSource: Date] = [:]
    var stories: [Story] {
        feeds.values.flatMap { $0 }.sorted { a, b in
            a.date == b.date ? a.url.absoluteString < b.url.absoluteString : a.date > b.date
        }
    }
}

enum Local {
    static func load<T: Decodable>(_ key: String, _ fallback: T) -> T {
        guard let data = UserDefaults.standard.data(forKey: key),
              let result = try? JSONDecoder().decode(T.self, from: data) else { return fallback }
        return result
    }

    static func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
    }
}

@Observable @MainActor
final class NewsDesk {
    private var edition = Local.load("edition.1", Edition())
    private(set) var stories: [Story] = []
    private(set) var failures = Set<FeedSource>()
    private(set) var busy = false
    private(set) var lastAttempt: Date?
    private(set) var saved = Local.load("bookmarks.1", [Story]())
    private(set) var history = Local.load("history.1", [Story]())
    private(set) var follows = Local.load("follows.1", [String]())
    private(set) var chinese = Local.load("translations.1", [String: String]())
    var current: Story?
    var match: Fixture?
    let scores = ScoreBoard.shared
    var tickets: TicketBook { scores.tickets }
    var alarms = Set<String>()
    var translationFailed = false
    var revision = 0
    var newestSync: Date? { edition.sync.values.max() }
    func sync(_ source: FeedSource) -> Date? { edition.sync[source] }

    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var warmup: Task<Void, Never>?
    private(set) var imageRevision = 0

    init() {
        if let data = try? Data(contentsOf: PressCache.edition),
           let cached = try? JSONDecoder().decode(Edition.self, from: data) { edition = cached }
        let bootstrap = PressCache.initialNews()
        for source in FeedSource.allCases {
            let seed = bootstrap.filter { $0.source == source }
            if edition.feeds[source]?.isEmpty != false {
                edition.feeds[source] = seed
            } else {
                let photos = Dictionary(seed.compactMap { story in story.image.map { (story.id, $0) } },
                                        uniquingKeysWith: { first, _ in first })
                edition.feeds[source] = applying(photos, to: edition.feeds[source] ?? [])
            }
        }
        stories = edition.stories
    }

    private func applying(_ photos: [URL: URL], to items: [Story]) -> [Story] {
        items.map { story in
            var result = story
            if let photo = photos[story.id] { result.image = photo }
            return result
        }
    }

    func open(_ item: Story) {
        guard !tickets.visible([item]).isEmpty else { return }
        record(item)
        current = item
    }

    func record(_ item: Story) {
        history.removeAll { $0.id == item.id }
        history.insert(item, at: 0)
        history = Array(history.prefix(100))
        Local.save(history, "history.1")
    }

    func clearHistory() {
        history = []
        Local.save(history, "history.1")
    }

    func bookmarked(_ item: Story) -> Bool { saved.contains { $0.id == item.id } }

    func toggleBookmark(_ item: Story) {
        if bookmarked(item) { saved.removeAll { $0.id == item.id } }
        else { saved.insert(item, at: 0) }
        Local.save(saved, "bookmarks.1")
    }

    func follows(_ topic: String) -> Bool {
        follows.contains { $0.caseInsensitiveCompare(topic) == .orderedSame }
    }

    func includes(_ game: Fixture, in filter: String) -> Bool {
        if filter == "我的主队" {
            let names = MatchIndex(game)
            return (names.left + names.right).contains(where: follows)
        }
        return filter == "全部" || filter == game.league.rawValue
    }

    func toggle(_ value: String) {
        let topic = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !topic.isEmpty, topic.count <= 32 else { return }
        if follows(topic) { follows.removeAll { $0.caseInsensitiveCompare(topic) == .orderedSame } }
        else { follows.insert(topic, at: 0) }
        Local.save(follows, "follows.1")
    }

    func followed(_ story: Story) -> Bool {
        follows.contains { story.matches($0, translated: chinese[story.title]) }
    }

    private enum ResultBatch: Sendable {
        case news(FeedSource, [Story])
        case failure(FeedSource, Int)
        case photos([String: URL])
    }

    func refresh(force: Bool = false) async {
        if let running { await running.value; return }
        busy = true
        lastAttempt = .now
        if force { imageRevision += 1 }
        // A permission alert or change of tab should not cancel the data transfer.
        let job = Task { await self.syncFeeds(force: force) }
        running = job
        await job.value
        running = nil
        busy = false
        warmup?.cancel()
        warmup = Task(priority: .utility) { [stories] in await CoverWarmup.prepare(stories) }
    }

    private func syncFeeds(force: Bool) async {
        let needMarket = force || Date().timeIntervalSince(edition.sync[.market] ?? .distantPast) >= 300
        var covers: [String: URL] = [:]
        await FeedHealth.shared.record("started", String(Int(Date().timeIntervalSince1970)))
        await withTaskGroup(of: ResultBatch.self) { group in
            group.addTask { .photos(await SportsFeed.covers()) }
            for source in FeedSource.allCases where source != .market || needMarket {
                group.addTask {
                    do { return .news(source, try await SportsFeed.load(source)) }
                    catch { return .failure(source, (error as NSError).code) }
                }
            }
            for await result in group {
                switch result {
                case let .failure(source, code):
                    failures.insert(source)
                    await FeedHealth.shared.record(source.rawValue, "error \(code)")
                    continue
                case let .photos(index):
                    guard !index.isEmpty else { continue }
                    covers = index
                case let .news(source, items):
                    failures.remove(source)
                    let previous = edition.feeds[source] ?? []
                    let oldPhotos = Dictionary(previous.compactMap { item in item.image.map { (item.id, $0) } },
                                               uniquingKeysWith: { first, _ in first })
                    let fresh = applying(oldPhotos, to: items)
                    let absent = League.channels.filter { league in
                        league.source == source && !fresh.contains { $0.leagues.contains(league) }
                    }
                    let ids = Set(fresh.map(\.id))
                    let extra = previous.filter { !ids.contains($0.id) && $0.leagues.contains(where: absent.contains) }
                    edition.feeds[source] = fresh + extra
                    edition.sync[source] = .now
                    await FeedHealth.shared.record(source.rawValue, "\(fresh.count) items")
                }
                if !covers.isEmpty {
                    for source in [FeedSource.football, .basketball] {
                        guard var rows = edition.feeds[source] else { continue }
                        for i in rows.indices {
                            if let url = covers[rows[i].url.path] { rows[i].image = url }
                        }
                        edition.feeds[source] = rows
                    }
                }
                stories = edition.stories
                tickets.tick()
                tickets.collect(stories)
                if let data = try? JSONEncoder().encode(edition) { PressCache.write(data, at: PressCache.edition) }
            }
        }
        imageRevision += 1
        await FeedHealth.shared.record("completed", String(stories.count))
    }

    var translationInput: [String] {
        var seen = Set<String>()
        return (stories + saved + history).filter { $0.source == .market }
            .flatMap { [$0.title, $0.excerpt] }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    func translate(_ strings: [String], with session: TranslationSession) async {
        let missing = strings.filter { chinese[$0] == nil }
        guard !missing.isEmpty else { translationFailed = false; return }
        do {
            try await session.prepareTranslation()
            let requests = missing.map { TranslationSession.Request(sourceText: $0, clientIdentifier: $0) }
            for try await response in session.translate(batch: requests) {
                guard !Task.isCancelled else { break }
                if let key = response.clientIdentifier, !response.targetText.isEmpty {
                    chinese[key] = response.targetText
                }
            }
        } catch { }
        if chinese.count > 360 {
            let keep = Set(translationInput)
            chinese = chinese.filter { keep.contains($0.key) }
        }
        Local.save(chinese, "translations.1")
        if !Task.isCancelled { translationFailed = missing.contains { chinese[$0] == nil } }
    }
}

struct LocalTranslation: ViewModifier {
    @Environment(NewsDesk.self) private var desk
    @State private var configuration: TranslationSession.Configuration?
    @State private var batch: [String] = []

    func body(content: Content) -> some View {
        #if targetEnvironment(simulator)
        content
        #else
        let input = desk.translationInput
        content
            .task(id: [String(desk.revision)] + input) {
                guard input.contains(where: { desk.chinese[$0] == nil }) else { return }
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                batch = input
                let source = Locale.Language(identifier: "en")
                let target = Locale.Language(identifier: "zh-Hans")
                if configuration != nil {
                    configuration?.invalidate()
                } else if #available(iOS 26.4, *) {
                    configuration = .init(source: source, target: target, preferredStrategy: .highFidelity)
                } else {
                    configuration = .init(source: source, target: target)
                }
            }
            .translationTask(configuration) { [batch] session in
                await desk.translate(batch, with: session)
            }
        #endif
    }
}

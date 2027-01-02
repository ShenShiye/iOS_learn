import Foundation
import Observation

// Match the source's club labels first. Restrict shorter names to the same league.
struct MatchIndex: Sendable {
    private static let aliases = [
        ["皇家马德里", "皇马"], ["巴塞罗那", "巴萨"], ["马德里竞技", "马竞"],
        ["曼联", "曼彻斯特联"], ["曼城", "曼彻斯特城"], ["利兹联", "利兹"],
        ["托特纳姆热刺", "热刺"], ["阿斯顿维拉", "维拉"], ["纽卡斯尔联", "纽卡"],
        ["诺丁汉森林", "诺丁汉"], ["拜仁慕尼黑", "拜仁"], ["多特蒙德", "多特"],
        ["AC米兰", "米兰"], ["国际米兰", "国米"], ["尤文图斯", "尤文"],
        ["巴黎圣日耳曼", "大巴黎"], ["独行侠", "小牛"], ["凯尔特人", "绿军"],
        ["北京国安", "国安"], ["上海申花", "申花"], ["上海海港", "海港"], ["山东泰山", "鲁能"]
    ]

    enum Side { case left, right, both }

    let game: Fixture
    let left: [String]
    let right: [String]

    init(_ game: Fixture) {
        self.game = game
        left = Self.names(for: game.left)
        right = Self.names(for: game.right)
    }

    static func names(for team: String) -> [String] {
        aliases.first { $0.contains(team) } ?? [team]
    }

    func side(tags: [String], title: String) -> Side? {
        func mentions(_ names: [String]) -> Bool {
            if names.contains(where: tags.contains) { return true }
            guard tags.contains(game.league.rawValue) else { return false }
            return names.contains { name in
                if name == "米兰" { return title.replacingOccurrences(of: "国际米兰", with: "").contains("米兰") }
                return title.contains(name)
            }
        }
        let l = mentions(left), r = mentions(right)
        if l && r { return .both }
        if l { return .left }
        if r { return .right }
        return nil
    }

    func side(_ story: Story) -> Side? {
        guard story.source == game.league.source else { return nil }
        return side(tags: story.tags, title: story.title)
    }

    // Keep quieter teams and stories about both clubs in the mix, even on a busy news day.
    func reports(_ candidates: [Story]) -> [Story] {
        var seen = Set<URL>()
        var counters: [Side: Int] = [:]
        let start = game.date.addingTimeInterval(-7 * 86400)
        let end = min(Date.now, game.date.addingTimeInterval(24 * 3600))
        return candidates.sorted { $0.date > $1.date }.filter { item in
            guard item.date >= start, item.date <= end, seen.insert(item.id).inserted,
                  let group = side(item), counters[group, default: 0] < 16 else { return false }
            counters[group, default: 0] += 1
            return true
        }
    }
}

// The full archive already travels with each homepage refresh. Reuse it without
// extra downloads or keeping thousands of decoded articles on the main thread.
actor MatchArchive {
    static let shared = MatchArchive()
    private var pages: [FeedSource: Data] = [:]

    func fanPages() -> [FeedSource: Data] { pages }

    func remember(_ data: Data, from source: FeedSource) {
        if source != .market { pages[source] = data }
    }

    func stories(for game: Fixture) throws -> [Story] {
        guard let data = pages[game.league.source] else { return [] }
        return try SportsFeed.parse(data, source: game.league.source, match: MatchIndex(game))
    }
}

struct MatchTicket: Codable, Identifiable {
    var game: Fixture
    var note = ""
    var opened = false
    var reports: [Story] = []
    var id: String { game.id }
}

@Observable @MainActor
final class TicketBook {
    private let location: URL
    private(set) var all: [MatchTicket] = []
    private(set) var now = Date.now

    init(location: URL = URL.applicationSupportDirectory.appending(path: "MatchTickets.json")) {
        self.location = location
        if let data = try? Data(contentsOf: location),
           let items = try? JSONDecoder().decode([MatchTicket].self, from: data) { all = items }
    }

    var active: [Fixture] { all.filter { !$0.opened && $0.game.date <= now }.map(\.game) }
    var nextStart: Date? { all.lazy.filter { !$0.opened && $0.game.date > self.now }.map(\.game.date).min() }

    func tick() { now = .now }
    func ticket(_ game: Fixture) -> MatchTicket? { all.first { $0.id == game.id } }
    func shields(_ id: String) -> Bool { all.contains { $0.id == id && !$0.opened } }

    func visible(_ rows: [Story]) -> [Story] {
        let filters = active.map(MatchIndex.init)
        if filters.isEmpty { return rows }
        return rows.filter { item in
            !filters.contains { filter in
                item.date >= filter.game.date &&
                    (item.leagues.contains(filter.game.league) || filter.side(item) != nil)
            }
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(all) { PressCache.write(data, at: location) }
    }

    func keep(_ game: Fixture, reports: [Story]) {
        guard ticket(game) == nil else { return }
        tick()
        all.insert(MatchTicket(game: game, reports: reports), at: 0)
        persist()
    }

    func write(_ text: String, for game: Fixture) {
        guard let i = all.firstIndex(where: { $0.id == game.id && !$0.opened && $0.game.date > Date.now }) else { return }
        all[i].note = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        persist()
    }

    func reveal(_ game: Fixture) {
        guard let i = all.firstIndex(where: { $0.id == game.id && $0.game.date <= Date.now }) else { return }
        all[i].opened = true
        persist()
    }

    func remove(_ game: Fixture) {
        all.removeAll { $0.id == game.id }
        persist()
    }

    func reconcile(_ fixtures: [Fixture]) {
        var changed = false
        for i in all.indices where !all[i].opened && all[i].game.date > Date.now {
            if let game = fixtures.first(where: { $0.id == all[i].id }), game != all[i].game {
                all[i].game = game
                changed = true
            }
        }
        if changed { persist() }
    }

    func collect(_ rows: [Story], only game: Fixture? = nil) {
        var changed = false
        for i in all.indices where game == nil || all[i].id == game?.id {
            let ticket = all[i]
            if game == nil && ticket.game.date.timeIntervalSinceNow < -86400 { continue }
            let merged = MatchIndex(ticket.game).reports(rows + ticket.reports)
            if merged != ticket.reports {
                all[i].reports = merged
                changed = true
            }
        }
        if changed { persist() }
    }
}

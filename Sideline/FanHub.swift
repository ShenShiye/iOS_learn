import SwiftUI
import AVFAudio

struct FanHub: View {
    let active: Bool
    @Environment(NewsDesk.self) private var desk
    @Environment(\.scenePhase) private var phase
    @State private var shelf = FanShelf()
    @State private var page = "醒来一分钟"
    @State private var fixtures = Local.load("fixtures.1", [Fixture]())
    @State private var clock = Date.now
    @State private var refreshing = false
    private let sections = ["醒来一分钟", "伤病室", "转会追踪"]

    var body: some View {
        let rows = shelf.readable(desk.tickets)
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        Text("球迷手册").font(.title.bold())
                        if shelf.loading || desk.busy {
                            Text("整理中").font(.caption).foregroundStyle(Pitch.muted)
                        } else if let stamp = desk.newestSync {
                            Text("\(stamp.clock) 更新").font(.caption.monospacedDigit()).foregroundStyle(Pitch.muted)
                        }
                        Spacer()
                        ToolButton(symbol: "arrow.clockwise", name: "刷新球迷手册", busy: refreshing) {
                            Task { await refresh() }
                        }
                    }
                    .padding(.leading, 16).padding(.trailing, 6).padding(.top, 5)
                    Strip(labels: sections, choice: $page)
                }
                .background(Pitch.surface)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if !desk.tickets.active.isEmpty {
                            TicketShelf(games: desk.tickets.active, compact: true)
                        }
                        if !desk.failures.subtracting([.market]).isEmpty && !desk.busy {
                            Label("部分来源未更新，以下含缓存报道", systemImage: "wifi.exclamationmark")
                                .font(.footnote).foregroundStyle(Pitch.orange)
                        }
                        if page == sections[1] {
                            SquadRoom(games: fixtures, rows: rows, now: clock, active: active && phase == .active)
                        } else if rows.isEmpty && (shelf.loading || desk.busy) {
                            ProgressView("正在整理报道").frame(maxWidth: .infinity, minHeight: 220)
                        } else if page == sections[2] {
                            TransferLog(rows: rows, shelf: shelf)
                        } else {
                            MorningView(rows: rows, now: clock, active: active && phase == .active)
                        }
                    }
                    .frame(maxWidth: 740).padding(14).frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
                .id(page)
                .refreshable { await refresh() }
            }
            .foregroundStyle(Pitch.ink)
            .background(Pitch.paper.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .task(id: active && phase == .active) {
            guard active && phase == .active else { return }
            clock = .now
            await schedule()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(45)) } catch { return }
                clock = .now
            }
        }
        .task(id: refreshKey) {
            guard active, phase == .active, !desk.busy else { return }
            await shelf.update(desk.stories)
        }
    }

    private var refreshKey: String {
        "\(active)-\(phase == .active)-\(desk.busy)-\(desk.sync(.football)?.timeIntervalSince1970 ?? 0)-\(desk.sync(.basketball)?.timeIntervalSince1970 ?? 0)"
    }

    private func schedule() async {
        fixtures = Local.load("fixtures.1", fixtures)
        if let updated = try? await Fixture.fetch(), !Task.isCancelled {
            fixtures = updated
            desk.scores.remember(updated)
            desk.tickets.reconcile(updated)
            Local.save(updated, "fixtures.1")
        }
    }

    private func refresh() async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        clock = .now
        async let calendar: Void = schedule()
        await desk.refresh(force: true)
        await calendar
    }
}

@MainActor private final class BriefVoice: NSObject, AVSpeechSynthesizerDelegate, ObservableObject {
    private let speaker = AVSpeechSynthesizer()
    @Published private(set) var playing = false
    private var current: AVSpeechUtterance?

    override init() { super.init(); speaker.delegate = self }

    func toggle(_ text: String) {
        if playing { stop(); return }
        let phrase = AVSpeechUtterance(string: text)
        phrase.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        phrase.rate = 0.52
        current = phrase
        playing = true
        speaker.speak(phrase)
    }

    func stop() {
        current = nil
        speaker.stopSpeaking(at: .immediate)
        playing = false
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            if self?.current.map(ObjectIdentifier.init) == id { self?.playing = false; self?.current = nil }
        }
    }
}

private struct MorningView: View {
    let rows: [FanReport]
    let now: Date
    let active: Bool
    @Environment(NewsDesk.self) private var desk
    @StateObject private var voice = BriefVoice()
    @State private var expanded = false
    @State private var finished: [String: ScoreRow] = [:]

    var body: some View {
        let edition = MorningEdition(rows, now: now)
        let picks = edition.highlights(following: desk.follows)
        let matches = edition.rows.filter { $0.matchID != nil }
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Text(edition.from, format: .dateTime.month().day())
                Text("\(edition.from.clock) — 今天 \(edition.through.clock)")
                Spacer()
                if !picks.isEmpty {
                    Button {
                        let lines = picks.map { $0.0 + "。" + $0.1.story.title }
                        voice.toggle(lines.joined(separator: "。"))
                    } label: {
                        Label(voice.playing ? "停止" : "听早报", systemImage: voice.playing ? "stop.fill" : "headphones")
                            .font(.footnote.bold()).padding(.horizontal, 11).frame(minHeight: 37)
                            .foregroundStyle(Pitch.green).background(Pitch.wash, in: Capsule())
                    }
                    .accessibilityIdentifier("brief.read")
                }
            }
            .font(.caption.monospacedDigit()).foregroundStyle(Pitch.muted)
            if let lead = picks.first {
                Button { desk.open(lead.1.story) } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        if let id = lead.1.matchID {
                            finalBoard(id, article: lead.1)
                        } else if lead.1.story.image != nil {
                            Cover(item: lead.1.story, ratio: 2.25)
                        }
                        VStack(alignment: .leading, spacing: 9) {
                            HStack {
                                Label(lead.0, systemImage: "sunrise.fill").font(.subheadline.bold())
                                Spacer()
                                Text(lead.1.story.date.clock).font(.caption.monospacedDigit())
                            }
                            .foregroundStyle(Color(red: 0.94, green: 0.88, blue: 0.66))
                            Text(lead.1.story.title).font(.title3.bold()).lineSpacing(4).foregroundStyle(.white)
                        }
                        .padding(16)
                    }
                    .multilineTextAlignment(.leading)
                    .background(Pitch.field, in: RoundedRectangle(cornerRadius: 16))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain).accessibilityIdentifier("brief.lead")
                if picks.count > 1 {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(picks.dropFirst()), id: \.1.id) { label, row in
                            FanHeadline(item: row.story, label: label)
                            Divider()
                        }
                    }
                    .padding(.horizontal, 14)
                    .background(Pitch.surface, in: RoundedRectangle(cornerRadius: 14))
                }
                if !matches.isEmpty {
                    Button { expanded.toggle() } label: {
                        HStack {
                            Label("全部战报 · \(matches.count) 场", systemImage: "sportscourt")
                            Spacer()
                            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        }
                        .font(.headline).foregroundStyle(Pitch.green)
                        .padding(16).background(Pitch.wash, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .accessibilityIdentifier("brief.games")
                    if expanded {
                        ForEach(matches) { row in
                            let result = finished[row.matchID ?? ""]
                            VStack(alignment: .leading, spacing: 3) {
                                if let result, let score = result.state.score {
                                    HStack {
                                        Text(result.left).frame(maxWidth: .infinity, alignment: .leading)
                                        Text(score).font(.title3.bold().monospacedDigit()).foregroundStyle(Pitch.green)
                                        Text(result.right).frame(maxWidth: .infinity, alignment: .trailing)
                                    }
                                    .font(.subheadline.bold())
                                    .padding(.top, 12)
                                }
                                FanHeadline(item: row.story, label: row.story.leagues.first?.rawValue ?? "战报")
                            }
                            .padding(.horizontal, 14).background(Pitch.surface, in: RoundedRectangle(cornerRadius: 12))
                            .task(id: row.matchID) { await fetchScore(row) }
                        }
                    }
                }
            } else {
                ContentUnavailableView("暂时没有可读的早报", systemImage: "sunrise",
                                       description: Text("汇集昨晚 20 点到今天 14 点的报道。已开启防剧透的场次会跳过。"))
            }
        }
        .onDisappear { voice.stop() }
        .onChange(of: desk.tickets.active) { voice.stop(); finished = [:] }
        .onChange(of: active) { if !active { voice.stop() } }
        .onChange(of: desk.current) { if desk.current != nil { voice.stop() } }
    }

    @ViewBuilder private func finalBoard(_ id: String, article: FanReport) -> some View {
        let game = desk.scores.game(id)
        VStack(spacing: 10) {
            if let final = finished[id], let score = final.state.score {
                HStack(spacing: 6) {
                    clubBadge(final.left, game)
                    VStack(spacing: 3) {
                        Text(score).font(.system(size: 32, weight: .black, design: .rounded))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
                        Text("完赛").font(.caption.bold()).foregroundStyle(.white.opacity(0.8))
                    }
                    clubBadge(final.right, game)
                }
            } else {
                HStack {
                    Image(systemName: article.story.source == .basketball ? "basketball.fill" : "soccerball")
                    Text(article.story.leagues.first?.rawValue ?? "早报")
                    Spacer()
                    Text("昨夜焦点").font(.subheadline.weight(.medium))
                }
            }
            Divider().overlay(.white.opacity(0.26))
        }
        .padding(.horizontal, 15).padding(.top, 16)
        .foregroundStyle(.white)
        .task(id: id) { await fetchScore(article) }
    }

    private func clubBadge(_ name: String, _ game: Fixture?) -> some View {
        let photo: URL? = {
            guard let game, game.logos.count == 2 else { return nil }
            if game.left == name { return game.logos[0] }
            if game.right == name { return game.logos[1] }
            return nil
        }()
        return VStack(spacing: 6) {
            AsyncImage(url: photo) { phase in
                if let image = phase.image { image.resizable().scaledToFit() }
                else { Text(name.prefix(1)).font(.headline.bold()).foregroundStyle(Pitch.field) }
            }
            .padding(6).frame(width: 43, height: 43).background(.white, in: Circle()).accessibilityHidden(true)
            Text(name).font(.subheadline.bold()).lineLimit(2).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    private func fetchScore(_ row: FanReport) async {
        guard let id = row.matchID, !desk.tickets.shields(id), finished[id] == nil else { return }
        for day in [row.story.date, row.story.date.addingTimeInterval(-86400)] {
            guard !Task.isCancelled else { return }
            if let score = await ScoreFeed.detail(id: id, start: day), score.state.phase == .final,
               !desk.tickets.shields(id) {
                finished[id] = score
                return
            }
        }
    }
}

struct FanHeadline: View {
    let item: Story
    let label: String
    @Environment(NewsDesk.self) private var desk

    var body: some View {
        Button { desk.open(item) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(label).font(.caption.bold()).foregroundStyle(Pitch.green)
                    Text(item.credit.isEmpty ? item.byline : item.credit).font(.caption).foregroundStyle(Pitch.muted).lineLimit(1)
                    Spacer()
                    Text(item.date.ago(.now)).font(.caption.monospacedDigit()).foregroundStyle(Pitch.muted)
                }
                Text(item.title).font(.subheadline.weight(.semibold)).lineSpacing(4)
                    .foregroundStyle(Pitch.ink)
            }
            .multilineTextAlignment(.leading).padding(.vertical, 14).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityIdentifier("fan.headline")
    }
}

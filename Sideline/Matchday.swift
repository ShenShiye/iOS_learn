import SwiftUI
import UserNotifications

struct Fixture: Codable, Identifiable, Hashable {
    let id: String
    let league: League
    let round: String
    let date: Date
    let left: String
    let right: String
    let logos: [URL]
    let url: URL

    static func fetch() async throws -> [Fixture] {
        let data = try await Web.data(URL(string: "https://www.zhibo8.com/")!)
        return try parse(data)
    }

    static func parse(_ data: Data) throws -> [Fixture] {
        let html = String(decoding: data, as: UTF8.self)
        let rows = Web.matches(#"<li label="([^"]+)" id="saishi(\d+)" data-time="([^"]+)"[^>]*>(.*?)</li>"#, html)
        guard !rows.isEmpty else { throw URLError(.cannotParseResponse) }
        let formatter = Web.chinaClock(minutes: true)
        var seen = Set<String>()
        var games: [Fixture] = []
        for row in rows {
            let tags = row[0].split(separator: ",").map(String.init)
            guard let league = tags.compactMap(League.init(rawValue:)).first, league != .market,
                  let time = formatter.date(from: row[2]),
                  let names = Web.matches(#"class="_teams">\s*([^<]+?)\s*<img[^>]+>.*?<img[^>]+>\s*([^<]+?)\s*</span>"#, row[3]).first,
                  let path = Web.matches(#"href="(?:https?://www.zhibo8.com)?(/zhibo/(?:zuqiu|nba)/\d+/match\d+v\.htm)""#, row[3]).first?[0],
                  let url = URL(string: "https://www.zhibo8.com" + path), seen.insert(row[1]).inserted else { continue }
            let logos = Web.matches(#"<img [^>]*src="([^"]+)""#, row[3]).prefix(2).compactMap { Web.photo($0[0]) }
            let round = Web.matches(#"class="_league">([^<]+)"#, row[3]).first?[0] ?? league.rawValue
            games.append(Fixture(id: row[1], league: league, round: round, date: time,
                                 left: Web.plain(names[0]), right: Web.plain(names[1]), logos: logos, url: url))
        }
        return games.sorted { $0.date < $1.date }
    }

    var alarmID: String { "kickoff." + id }

    func schedule() async throws -> Bool {
        let center = UNUserNotificationCenter.current()
        guard try await center.requestAuthorization(options: [.sound, .alert]) else { return false }
        let content = UNMutableNotificationContent()
        content.title = "\(left) vs \(right)"
        content.body = "\(round) 将于 \(date.clock) 开始"
        content.sound = .default
        let alarm = date.addingTimeInterval(-600)
        guard alarm > Date() else { return false }
        let fields = Calendar.current.dateComponents([.year,.month,.day,.hour,.minute,.timeZone], from: alarm)
        try await center.add(UNNotificationRequest(identifier: alarmID, content: content,
                                                   trigger: UNCalendarNotificationTrigger(dateMatching: fields, repeats: false)))
        return true
    }
}

struct Matchday: View {
    let active: Bool
    @Environment(NewsDesk.self) private var desk
    @Environment(\.scenePhase) private var phase
    @State private var games = Local.load("fixtures.1", [Fixture]())
    @State private var picked = "全部"
    @State private var busy = false
    @State private var failed = false
    @State private var lastUpdate: Date?
    @State private var clock = Date()

    var body: some View {
        let upcoming = games.filter { $0.date > clock && desk.includes($0, in: picked) }
        let groups = Dictionary(grouping: upcoming) { Calendar.current.startOfDay(for: $0.date) }
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack {
                    Text("比分与赛程").font(.title.bold())
                    Spacer()
                    ToolButton(symbol: "arrow.clockwise", name: "刷新赛程", busy: busy) { Task { await refresh() } }
                }
                .padding(.leading, 16).padding(.trailing, 6).padding(.top, 5)
                Strip(labels: ["全部","我的主队"] + League.allCases.dropFirst().map(\.rawValue), choice: $picked)
            }
            .background(Pitch.surface)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if picked == "我的主队" { FavoriteSchedule(games: games, upcoming: upcoming) }
                    if !desk.tickets.all.isEmpty {
                        TicketShelf(games: desk.tickets.all.map(\.game))
                    }
                    LiveRail(picked: picked, now: clock)
                    Text(failed ? "赛程暂时无法更新，以下为本机记录" : "直播吧 · 当地时间 · 点对阵看档案，点铃铛设提醒")
                        .font(.footnote).foregroundStyle(failed ? Pitch.orange : Pitch.muted)
                        .padding(.vertical, 6)
                    if upcoming.isEmpty && !desk.scores.recent.contains(where: { desk.includes($0, in: picked) }) {
                        if busy { ProgressView().frame(maxWidth: .infinity, minHeight: 220) }
                        else {
                            if picked == "我的主队" {
                                Text("暂无主队赛程。点「选主队」添加球队，已关注的队名也会自动匹配。")
                                    .font(.subheadline).foregroundStyle(Pitch.muted).padding(.top, 15)
                            } else if failed {
                                ContentUnavailableView("暂时无法同步赛程", systemImage: "wifi.exclamationmark",
                                                       description: Text("下拉再试，或稍后刷新。"))
                            } else if picked != "全部", let last = games.last?.date, last > clock {
                                ContentUnavailableView {
                                    Label("\(picked) 暂无近期对阵", systemImage: "calendar")
                                } description: {
                                    Text("目前公布的赛程到 \(last.formatted(.dateTime.month().day()))，这段时间没有待开赛的\(picked)比赛。")
                                } actions: {
                                    Button("查看全部赛程") { picked = "全部" }
                                }
                            } else {
                                ContentUnavailableView("暂无近期对阵", systemImage: "calendar",
                                                       description: Text("只展示来源已公布且尚未开赛的比赛。"))
                            }
                        }
                    }
                    ForEach(groups.keys.sorted(), id: \.self) { day in
                        Text(day, format: .dateTime.month().day().weekday(.wide))
                            .font(.headline).padding(.top, 8)
                        ForEach(groups[day] ?? []) { match in game(match) }
                    }
                }
                .frame(maxWidth: 710)
                .padding(14).frame(maxWidth: .infinity)
            }
            .id(picked)
            .refreshable { await refresh() }
        }
        .foregroundStyle(Pitch.ink)
        .background(Pitch.paper.ignoresSafeArea())
        .task(id: active && phase == .active) {
            guard active && phase == .active else { return }
            while !Task.isCancelled {
                clock = .now
                if clock.timeIntervalSince(lastUpdate ?? .distantPast) > 180 { await refresh() }
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
            }
        }
    }

    private func refresh() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        async let labels: Void = desk.scores.refreshLabels()
        do {
            let result = try await Fixture.fetch()
            guard !Task.isCancelled else { return }
            games = result
            desk.tickets.reconcile(result)
            desk.scores.remember(result)
            failed = false
            lastUpdate = .now
            Local.save(games, "fixtures.1")
        } catch { if !Task.isCancelled { failed = true } }
        await labels
        if !Task.isCancelled { await desk.scores.refresh(force: true) }
    }

    private func game(_ match: Fixture) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(match.round).font(.caption.bold()).foregroundStyle(Pitch.green)
                Spacer()
                GameBell(game: match, now: clock)
            }
            .frame(minHeight: 44)
            Button { desk.match = match } label: {
                HStack(alignment: .top, spacing: 8) {
                    team(match.left, match: match, at: 0)
                    VStack(spacing: 11) {
                        Text(match.date.clock)
                            .font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit()
                        HStack(spacing: 3) {
                            Text(desk.tickets.shields(match.id) ? "防剧透" : desk.scores.tracking.contains(match.id) ? "已追踪" : "比赛档案")
                            Image(systemName: "chevron.right").imageScale(.small)
                        }
                        .font(.caption.weight(.medium)).foregroundStyle(Pitch.green)
                    }
                    .padding(.top, 6)
                    team(match.right, match: match, at: 1)
                }
                .padding(.bottom, 20)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("match.open")
        }
        .padding(.horizontal, 12)
        .background(Pitch.surface, in: RoundedRectangle(cornerRadius: 12))
    }

    private func team(_ name: String, match: Fixture, at index: Int) -> some View {
        VStack(spacing: 9) {
            AsyncImage(url: match.logos.count == 2 ? match.logos[index] : nil) { phase in
                if let image = phase.image { image.resizable().scaledToFit() }
                else { Image(systemName: match.league == .nba ? "basketball" : "soccerball").foregroundStyle(Pitch.muted) }
            }
            .frame(width: 40, height: 40).accessibilityHidden(true)
            Text(name).font(.subheadline.bold()).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}

struct GameBell: View {
    let game: Fixture
    let now: Date
    var labeled = false
    @Environment(NewsDesk.self) private var desk
    @State private var failed = false
    @State private var pending = false

    var body: some View {
        let enabled = desk.alarms.contains(game.alarmID)
        if game.date.timeIntervalSince(now) > 600 {
            Button {
                if enabled {
                    UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [game.alarmID])
                    desk.alarms.remove(game.alarmID)
                } else {
                    pending = true
                    Task {
                        if (try? await game.schedule()) == true { desk.alarms.insert(game.alarmID) }
                        else { failed = true }
                        pending = false
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: enabled ? "bell.fill" : "bell")
                    if labeled { Text(enabled ? "已设提醒" : "提前 10 分钟提醒").font(.subheadline.weight(.medium)) }
                }
                .frame(minWidth: 44, minHeight: 44)
                .foregroundStyle(enabled ? Pitch.orange : (labeled ? Pitch.green : Pitch.muted))
            }
            .disabled(pending)
            .accessibilityLabel(enabled ? "取消赛前提醒" : "赛前十分钟提醒")
            .alert("无法设置提醒", isPresented: $failed) {
                Button("知道了") {}
            } message: { Text("请确认已允许通知，且距离开赛还有 10 分钟以上。") }
        }
    }
}

private struct LiveRail: View {
    @Environment(NewsDesk.self) private var desk
    let picked: String
    let now: Date
    @State private var expanded = false

    var body: some View {
        let games = desk.scores.recent.filter { desk.includes($0, in: picked) }
        if !games.isEmpty {
            VStack(spacing: 9) {
                HStack(spacing: 8) {
                    Label("即时比分", systemImage: "waveform.path.ecg").font(.headline)
                    if desk.scores.offline {
                        Text("更新失败").font(.caption).foregroundStyle(Pitch.orange)
                    } else if let date = desk.scores.lastSync {
                        Text(date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute().second())
                            .font(.caption.monospacedDigit()).foregroundStyle(Pitch.muted)
                    }
                    Spacer()
                    if games.count > 1 {
                        Button(expanded ? "收起" : "全部 \(games.count) 场") { expanded.toggle() }
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Pitch.green)
                    }
                }
                if expanded || games.count == 1 {
                    ForEach(games) { game in row(game) }
                } else {
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 10) {
                            ForEach(games) { game in row(game).frame(width: 224) }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.viewAligned)
                    .scrollIndicators(.hidden)
                }
            }
        } else if desk.scores.offline {
            Text("比分暂时无法更新，可下拉重试。").font(.footnote).foregroundStyle(Pitch.orange)
        }
    }

    private func row(_ game: Fixture) -> some View {
        let hidden = desk.tickets.shields(game.id)
        let state = desk.scores.state(game)
        let stale = (state?.expiry ?? .distantFuture) < now
        let playing = state?.phase == .playing && !stale
        return Button { desk.match = game } label: {
            VStack(spacing: 10) {
                HStack {
                    Text(game.league.rawValue)
                    if desk.scores.tracking.contains(game.id) && !hidden { Image(systemName: "pin.fill") }
                    Spacer()
                    if hidden {
                        Label("防剧透", systemImage: "eye.slash.fill")
                    } else if stale {
                        Text("待刷新 · \(state?.checked.clock ?? "")")
                    } else {
                        if playing { Circle().fill(Pitch.orange).frame(width: 6, height: 6) }
                        Text(state?.period ?? "等待比分")
                    }
                }
                .font(.caption.bold().monospacedDigit()).foregroundStyle(playing ? Pitch.orange : Pitch.green)
                team(game.left, score: state?.left)
                team(game.right, score: state?.right)
            }
            .padding(14)
            .background(Pitch.surface, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("score.open")
    }

    private func team(_ name: String, score: Int?) -> some View {
        HStack {
            Text(name).font(.subheadline.bold()).lineLimit(1)
            Spacer()
            Text(score.map { String($0) } ?? "—")
                .font(.system(.title3, design: .rounded, weight: .black)).monospacedDigit()
                .contentTransition(.numericText())
        }
    }
}

private struct FavoriteSchedule: View {
    let games: [Fixture]
    let upcoming: [Fixture]
    @Environment(NewsDesk.self) private var desk
    @State private var picking = false
    @State private var query = ""
    @State private var batch: [Fixture] = []
    @State private var confirm = false
    @State private var saving = false
    @State private var report = ""

    private var teams: [String] {
        var names = Set<String>()
        return (games + desk.scores.recent).flatMap { [$0.left, $0.right] }.filter { names.insert($0).inserted }
    }

    var body: some View {
        let eligible = upcoming.filter { $0.date.timeIntervalSinceNow > 600 && !desk.alarms.contains($0.alarmID) }
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Button { picking = true } label: {
                    Label("选主队", systemImage: "star").frame(minHeight: 40)
                }
                .accessibilityIdentifier("clubs.pick")
                Spacer()
                if saving { ProgressView() }
                else if !eligible.isEmpty {
                    Button { batch = eligible; confirm = true } label: {
                        Label("提醒我 · \(eligible.count) 场", systemImage: "bell")
                    }
                    .accessibilityIdentifier("clubs.alerts")
                }
            }
            .font(.subheadline.bold()).foregroundStyle(Pitch.green)
            if let next = upcoming.first {
                Text("下一场").font(.caption.bold()).foregroundStyle(Pitch.muted)
                Button { desk.match = next } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("\(next.left)  vs  \(next.right)").font(.headline)
                        Text(next.date, format: .dateTime.month().day().weekday().hour().minute()).font(.subheadline.monospacedDigit())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            if !report.isEmpty { Text(report).font(.footnote).foregroundStyle(Pitch.green) }
        }
        .padding(.horizontal, 15).padding(.vertical, 10)
        .background(Pitch.surface, in: RoundedRectangle(cornerRadius: 13))
        .confirmationDialog("为这 \(batch.count) 场比赛设置开赛前 10 分钟提醒？", isPresented: $confirm, titleVisibility: .visible) {
            Button("设置提醒") {
                let chosen = batch
                saving = true
                Task {
                    var count = 0
                    for game in chosen where !desk.alarms.contains(game.alarmID) {
                        if (try? await game.schedule()) == true {
                            count += 1
                            desk.alarms.insert(game.alarmID)
                        }
                    }
                    saving = false
                    report = count == chosen.count ? "已设好 \(count) 场提醒，点赛程旁的铃铛可取消。" :
                        "已设好 \(count) 场，共 \(chosen.count) 场。请检查通知权限和开赛时间。"
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("仅针对当前已公布且还没设置提醒的比赛。提醒里不会出现比分。")
        }
        .sheet(isPresented: $picking) {
            NavigationStack {
                let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
                List {
                    Section("关注球队后也会在「看台」收到相关报道") {
                        if !term.isEmpty && !teams.contains(term) && term.count <= 32 { choice(term) }
                        ForEach(teams.filter { term.isEmpty || $0.localizedCaseInsensitiveContains(term) }, id: \.self) { name in
                            choice(name)
                        }
                    }
                }
                .navigationTitle("选主队").navigationBarTitleDisplayMode(.inline)
                .searchable(text: $query, prompt: "搜索或添加完整队名")
                .toolbar { Button("完成") { picking = false }.accessibilityIdentifier("clubs.done") }
            }
        }
    }

    private func choice(_ name: String) -> some View {
        Button { desk.toggle(name) } label: {
            HStack {
                Text(name).foregroundStyle(Pitch.ink)
                Spacer()
                Image(systemName: desk.follows(name) ? "star.fill" : "star").foregroundStyle(Pitch.green)
            }
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("clubs.team")
        .accessibilityValue(desk.follows(name) ? "已关注" : "未关注")
    }
}

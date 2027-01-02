import SwiftUI

struct SquadReport: Codable, Sendable {
    struct Absence: Codable, Identifiable {
        let id: String
        let name: String
        let reason: String
        let returnDate: String
        let avatar: URL?
    }

    struct Club: Codable, Identifiable {
        let name: String
        var absences: [Absence] = []
        var starters: [String] = []
        var id: String { name }
    }

    let fixtureID: String
    let checked: Date
    let clubs: [Club]

    static func fetch(_ match: Fixture) async throws -> Self {
        let day = String(Web.chinaClock().string(from: match.date).prefix(10))
        let kind = match.league == .nba ? "player" : "match_lineup"
        guard match.id.allSatisfy(\.isNumber),
              let url = URL(string: "https://dc4pc.qiumibao.com/dc/matchs/data/\(day)/\(kind)_\(match.id).htm") else {
            throw URLError(.badURL)
        }
        let data = try await Web.data(url, limit: 1_000_000)
        return try parse(data, game: match)
    }

    static func parse(_ data: Data, game: Fixture) throws -> Self {
        typealias Object = [String: Any]
        func value(_ item: Object, _ key: String) -> String {
            (item[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let root = try JSONSerialization.jsonObject(with: data) as? Object,
              String(describing: root["id"] ?? "") == game.id else { throw URLError(.cannotParseResponse) }
        var teams = [Club(name: game.left), Club(name: game.right)]
        func index(_ name: String) -> Int? {
            teams.firstIndex { MatchIndex.names(for: $0.name).contains(name) }
        }
        let injuries = (root["injury"] as? Object)?["list"] as? [Object] ?? []
        for side in injuries {
            guard let i = index(value(side, "name")) else { continue }
            var seen = Set<String>()
            for person in side["list"] as? [Object] ?? [] {
                let name = value(person, "name")
                guard !name.isEmpty, seen.insert(name).inserted else { continue }
                let reason = value(person, "reason")
                let end = ["end_date", "end_time", "recover"].map { value(person, $0) }
                    .first { !$0.isEmpty && !$0.contains("未知") && $0 != "-" }
                let suspension = reason.contains("停赛") || reason.contains("禁赛")
                let forecast = end.map { returnLabel($0, asOf: .now) }
                    ?? (suspension ? "复赛时间待定" : "复出时间待定")
                let photo = Web.photo(value(person, "v1_avatar"))
                teams[i].absences.append(Absence(id: name, name: name, reason: reason.isEmpty ? "原因未公布" : reason,
                                                 returnDate: forecast, avatar: photo))
            }
        }
        let payload = root["data"] as? Object ?? [:]
        let info = root["info"] as? Object ?? [:]
        for (key, list) in payload {
            let players: [Object]
            let team: String
            if game.league == .nba, let basketball = list as? Object {
                players = basketball["on"] as? [Object] ?? []
                team = value(basketball, "team_name_cn")
            } else {
                players = list as? [Object] ?? []
                team = value(info[key] as? Object ?? [:], "name")
            }
            guard let i = index(team) else { continue }
            teams[i].starters = players.compactMap { person in
                guard value(person, game.league == .nba ? "position" : "status_cn") == "首发" else { return nil }
                let name = value(person, "player_name_cn")
                return name.isEmpty ? nil : name
            }
        }
        return SquadReport(fixtureID: game.id, checked: .now, clubs: teams)
    }

    private static func returnLabel(_ raw: String, asOf today: Date) -> String {
        let label = raw.contains("年") && !raw.contains("预计") ? "预计" + raw : raw
        if let parts = Web.matches(#"(\d{4})年(\d{1,2})月"#, raw).first,
           let year = Int(parts[0]), let month = Int(parts[1]) {
            let calendar = Calendar(identifier: .gregorian)
            let current = calendar.component(.year, from: today) * 12 + calendar.component(.month, from: today)
            if year * 12 + month < current { return "原" + label + " · 待更新" }
        }
        return label
    }
}

struct SquadRoom: View {
    let games: [Fixture]
    let rows: [FanReport]
    let now: Date
    let active: Bool
    @Environment(NewsDesk.self) private var desk
    @State private var selection: String?
    @State private var choosing = false
    @State private var search = ""
    @State private var mode = "本场"
    @State private var topic = "全部"
    @State private var limit = 12
    @State private var report: SquadReport?
    @State private var loading = false
    @State private var failed = false
    @State private var reload = 0
    @State private var expanded = Set<String>()

    private var fixtures: [Fixture] {
        var seen = Set<String>()
        let pool = (games + desk.scores.recent).filter {
            $0.date.timeIntervalSince(now) > -86400 && seen.insert($0.id).inserted
        }
        return pool.sorted { a, b in
            let af = desk.includes(a, in: "我的主队"), bf = desk.includes(b, in: "我的主队")
            if af != bf { return af }
            if (a.date > now) != (b.date > now) { return a.date > now }
            return a.date > now ? a.date < b.date : a.date > b.date
        }
    }

    var body: some View {
        let options = fixtures
        let selected = options.first { $0.id == selection } ?? options.first
        let hidden = selected.map { desk.tickets.shields($0.id) && $0.date <= now } ?? false
        if let game = selected {
            VStack(alignment: .leading, spacing: 12) {
                Button { choosing = true } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 5) {
                                if desk.includes(game, in: "我的主队") { Image(systemName: "star.fill") }
                                Text(game.round)
                                Text(game.date, format: .dateTime.month().day())
                                Text(game.date.clock)
                            }
                            .font(.caption.bold()).foregroundStyle(Pitch.green)
                            Text("\(game.left)  vs  \(game.right)").font(.headline)
                        }
                        Spacer()
                        Label("换场", systemImage: "chevron.up.chevron.down")
                            .font(.subheadline.bold()).foregroundStyle(Pitch.green)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityIdentifier("squad.pick")
                Divider()
                if hidden {
                    Label("本场已开启防剧透，拆票后查看名单。", systemImage: "eye.slash")
                        .font(.subheadline).foregroundStyle(Pitch.muted)
                } else {
                    if let report, report.fixtureID == game.id {
                        ForEach(report.clubs) { club in clubView(club) }
                    } else if loading {
                        ProgressView("正在核对名单").frame(maxWidth: .infinity, minHeight: 64)
                    } else {
                        Text("暂未取到本场名单，请查看下方报道，或临近开赛时再刷新。")
                            .font(.subheadline).foregroundStyle(Pitch.muted)
                    }
                    HStack {
                        let synced = report?.fixtureID == game.id ? report?.checked : nil
                        Text(synced.map { failed ? "更新失败 · 上次记录 \($0.ago(now))" : "直播吧 · \($0.ago(now))更新" }
                             ?? "直播吧 · 以发布的比赛名单为准")
                            .font(.caption).foregroundStyle(Pitch.muted)
                        Spacer()
                        ToolButton(symbol: "arrow.clockwise", name: "刷新名单", busy: loading) { reload += 1 }
                    }
                }
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 8)
            .background(Pitch.surface, in: RoundedRectangle(cornerRadius: 15))
            .task(id: "\(game.id)-\(active)-\(hidden)-\(reload)") {
                guard active, !hidden else { return }
                if report?.fixtureID != game.id {
                    report = Local.load("squad.last", Optional<SquadReport>.none)
                    expanded.removeAll()
                }
                repeat {
                    loading = true
                    let latest = try? await SquadReport.fetch(game)
                    guard !Task.isCancelled else { return }
                    if let latest {
                        report = latest
                        Local.save(latest, "squad.last")
                    }
                    failed = latest == nil
                    loading = false
                    do { try await Task.sleep(for: .seconds(120)) } catch { return }
                } while !Task.isCancelled
            }
            .sheet(isPresented: $choosing) { picker(options) }
        }
        news(for: selected)
    }

    private func picker(_ options: [Fixture]) -> some View {
        NavigationStack {
            List(options.filter { game in
                search.isEmpty || [game.round, game.left, game.right].contains { $0.localizedCaseInsensitiveContains(search) }
            }) { game in
                Button {
                    selection = game.id
                    choosing = false
                    search = ""
                    mode = "本场"
                    topic = "全部"
                    limit = 12
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(game.left)  vs  \(game.right)").font(.headline).foregroundStyle(Pitch.ink)
                            HStack {
                                Text(game.round)
                                Text(game.date, format: .dateTime.month().day().hour().minute())
                            }.font(.caption).foregroundStyle(Pitch.muted)
                        }
                        Spacer()
                        if desk.includes(game, in: "我的主队") { Image(systemName: "star.fill") }
                    }
                }
                .accessibilityIdentifier("squad.fixture")
            }
            .navigationTitle("选择比赛").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "搜索球队或联赛")
            .toolbar { Button("关闭") { choosing = false } }
        }
    }

    private func clubView(_ club: SquadReport.Club) -> some View {
        let showingAll = expanded.contains(club.id)
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(club.name).font(.subheadline.bold())
                Spacer()
                if !club.absences.isEmpty {
                    Text("伤停名单 · \(club.absences.count)").font(.caption.bold()).foregroundStyle(Pitch.orange)
                }
            }
            if !club.starters.isEmpty {
                DisclosureGroup("首发名单 · \(club.starters.count) 人") {
                    Text(club.starters.joined(separator: "、")).font(.subheadline).lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 7)
                }
                .font(.subheadline.weight(.medium)).tint(Pitch.green)
            }
            if club.absences.isEmpty {
                Text(club.starters.isEmpty ? "暂无伤停和首发数据" : "来源未列出伤停球员")
                    .font(.footnote).foregroundStyle(Pitch.muted)
            }
            ForEach(club.absences.prefix(showingAll ? club.absences.count : 3)) { athlete in
                HStack(spacing: 9) {
                    AsyncImage(url: athlete.avatar) { phase in
                        if let image = phase.image { image.resizable().scaledToFit() }
                        else { Image(systemName: "person.fill").foregroundStyle(Pitch.muted) }
                    }
                    .frame(width: 36, height: 36).background(Pitch.paper, in: Circle()).clipShape(Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        Text(athlete.name).font(.subheadline.weight(.medium))
                        Text(athlete.reason).font(.caption).foregroundStyle(Pitch.muted)
                    }
                    Spacer(minLength: 4)
                    Text(athlete.returnDate).font(.caption).foregroundStyle(Pitch.muted)
                        .multilineTextAlignment(.trailing).frame(maxWidth: 133, alignment: .trailing)
                }
            }
            if club.absences.count > 3 {
                Button(showingAll ? "收起" : "再看 \(club.absences.count - 3) 人") {
                    if showingAll { expanded.remove(club.id) } else { expanded.insert(club.id) }
                }
                .font(.footnote.bold()).foregroundStyle(Pitch.green).frame(minHeight: 32)
                .accessibilityIdentifier("squad.more")
            }
            Divider()
        }
    }

    @ViewBuilder private func news(for game: Fixture?) -> some View {
        let index = game.map(MatchIndex.init)
        let reports = rows.filter { row in
            guard let kind = row.squad, now.timeIntervalSince(row.story.date) <= 7 * 86400,
                  topic == "全部" || topic == kind.rawValue else { return false }
            if mode == "本场", let index { return index.side(row.story) != nil }
            if mode == "关注" { return desk.follows.contains(where: row.mentions) }
            return true
        }
        HStack {
            Text("近七天报道").font(.headline)
            Spacer()
            Menu {
                Picker("消息类型", selection: $topic) {
                    Text("全部").tag("全部")
                    ForEach(SquadTopic.allCases, id: \.self) { Text($0.rawValue).tag($0.rawValue) }
                }
            } label: { Label(topic, systemImage: "line.3.horizontal.decrease").font(.subheadline) }
        }
        Picker("报道范围", selection: $mode) {
            Text("双方").tag("本场").disabled(game == nil)
            Text("关注").tag("关注")
            Text("全部球队").tag("所有")
        }
        .pickerStyle(.segmented)
        if reports.isEmpty {
            Text("这组筛选下暂无报道，可切换到全部球队。").font(.subheadline).foregroundStyle(Pitch.muted)
        }
        ForEach(reports.prefix(limit)) { row in
            FanHeadline(item: row.story, label: row.squad?.rawValue ?? "动态")
                .padding(.horizontal, 14).background(Pitch.surface, in: RoundedRectangle(cornerRadius: 12))
        }
        if reports.count > limit { Button("查看更多报道") { limit += 15 } }
    }
}

import SwiftUI
import EventKitUI

struct TicketShelf: View {
    let games: [Fixture]
    var compact = false
    @Environment(NewsDesk.self) private var desk

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !compact {
                HStack {
                    Label("我的票根", systemImage: "ticket").font(.headline)
                    Spacer()
                    if games.count > 1 { Text("左右滑动 · \(games.count) 张").font(.caption).foregroundStyle(Pitch.muted) }
                }
            }
            if let game = games.first, games.count == 1 {
                stub(game)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 9) {
                        ForEach(games) { game in stub(game).frame(width: 282) }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func stub(_ game: Fixture) -> some View {
        let opened = desk.tickets.ticket(game)?.opened == true
        let started = game.date <= desk.tickets.now
        return Button { desk.match = game } label: {
            HStack(spacing: 11) {
                Image(systemName: opened ? "ticket" : "eye.slash.fill").font(.title3)
                VStack(alignment: .leading, spacing: 4) {
                    if !compact { Text("\(game.left) － \(game.right)").font(.subheadline.bold()) }
                    if started && !opened {
                        Text("\(game.league.rawValue) 防剧透中 · 查看票根").font(compact ? .subheadline.bold() : .caption)
                    } else {
                        HStack(spacing: 6) {
                            Text(game.date, format: .dateTime.month().day())
                            Text(game.date.clock)
                            Text(opened ? "已拆票" : "开赛后防剧透")
                        }
                        .font(.caption)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.bold())
            }
            .multilineTextAlignment(.leading).foregroundStyle(Pitch.green)
            .padding(.horizontal, 14).padding(.vertical, compact ? 12 : 14)
            .background(Pitch.wash, in: RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("ticket.view")
    }
}

struct MatchRoom: View {
    let fixture: Fixture
    @Environment(NewsDesk.self) private var desk
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var archive: [Story] = []
    @State private var press: Story?
    @State private var page: WebPage?
    @State private var calendarEditor = false
    @State private var action: Decision?
    @State private var editing = false
    @State private var draft = ""
    @State private var category = "全部"
    @State private var chronological = false
    @State private var indexing = true

    private var ticket: MatchTicket? { desk.tickets.ticket(fixture) }
    private var game: Fixture { ticket?.game ?? fixture }
    private var protected: Bool { desk.tickets.active.contains { $0.id == game.id } }
    private var leagueHidden: Bool { desk.tickets.active.contains { $0.league == game.league } }

    private enum Decision: Identifiable {
        case reveal, discard, website
        var id: Self { self }
    }

    var body: some View {
        let index = MatchIndex(game)
        let reports = index.reports(desk.stories + (ticket?.reports ?? []) + archive)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    TimelineView(.periodic(from: .now, by: 15)) { time in
                        VStack(spacing: 0) {
                            MatchCard(game: game, now: time.date, score: desk.scores.state(game))
                            HStack {
                                GameBell(game: game, now: time.date, labeled: true)
                                Spacer(minLength: 6)
                                if game.date > time.date {
                                    Button { calendarEditor = true } label: {
                                        Image(systemName: "calendar.badge.plus").frame(width: 44, height: 44)
                                    }
                                    .accessibilityLabel("添加到日历")
                                    .accessibilityIdentifier("match.calendar")
                                }
                                Button {
                                    if desk.tickets.active.isEmpty { openWebsite() }
                                    else { action = .website }
                                } label: {
                                    HStack(spacing: 4) {
                                        Text("赛事原页")
                                        Image(systemName: "arrow.up.right")
                                    }
                                    .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                                }
                                .accessibilityIdentifier("match.web")
                            }
                            .padding(.horizontal, 17).padding(.vertical, 2)
                            if !desk.tickets.shields(game.id) {
                                ScoreControls(game: game, now: time.date)
                            }
                        }
                        .background(Pitch.surface, in: RoundedRectangle(cornerRadius: 17))
                    }
                    ticketPanel(reports)
                    HStack {
                        Text("关注主队").font(.subheadline.weight(.medium)).foregroundStyle(Pitch.muted)
                        Spacer()
                        TopicButton(name: game.left)
                        TopicButton(name: game.right)
                    }
                    .padding(.horizontal, 13).padding(.vertical, 4)
                    .background(Pitch.surface, in: RoundedRectangle(cornerRadius: 12))
                    coverage(index, rows: desk.tickets.visible(reports))
                }
                .frame(maxWidth: 650)
                .padding(14).frame(maxWidth: .infinity)
            }
            .background(Pitch.paper.ignoresSafeArea())
            .navigationTitle("比赛档案")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }.accessibilityIdentifier("match.close")
                }
                if ticket != nil && !protected {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { action = .discard } label: { Image(systemName: "trash") }
                            .accessibilityLabel("移除票根")
                    }
                }
            }
            .task(id: desk.tickets.shields(game.id)) {
                if desk.tickets.shields(game.id) { await desk.scores.enforceShields() }
                else if game.date <= .now { await desk.scores.refresh(focus: game, force: true) }
            }
            .refreshable {
                await desk.scores.refresh(focus: game, force: true)
                await desk.refresh(force: true)
            }
            .sheet(item: $press) { StoryReader(item: $0) }
            .sheet(item: $page) { Browser(page: $0).ignoresSafeArea() }
            .sheet(isPresented: $calendarEditor) { GameCalendarEditor(game: game).ignoresSafeArea() }
            .sheet(isPresented: $editing) { notebook }
            .alert(item: $action) { selection in
                switch selection {
                case .reveal:
                    return Alert(title: Text("已经看完回放了吗？"),
                                 message: Text("拆票将恢复展示相关报道和图片。其他票根的防剧透设置会保留。"),
                                 primaryButton: .default(Text("确认拆票")) {
                                     category = "全部"
                                     withAnimation(reduceMotion ? nil : .snappy) { desk.tickets.reveal(game) }
                                 }, secondaryButton: .cancel(Text("再等等")))
                case .discard:
                    return Alert(title: Text("移除这张票根？"),
                                 message: Text("本场的防剧透设置、手记和票根内的报道记录将一并移除。收藏和提醒会保留。"),
                                 primaryButton: .destructive(Text("移除")) {
                                     let past = game.date <= .now
                                     desk.tickets.remove(game)
                                     if past { dismiss() }
                                 },
                                 secondaryButton: .cancel())
                case .website:
                    return Alert(title: Text("赛事原页可能包含赛果"), message: Text("防剧透只在「边线」的报道列表中生效。"),
                                 primaryButton: .default(Text("继续打开")) { openWebsite() }, secondaryButton: .cancel())
                }
            }
            .task(id: desk.sync(game.league.source)) {
                let result = try? await MatchArchive.shared.stories(for: game)
                guard !Task.isCancelled else { return }
                archive = result ?? []
                indexing = false
                if ticket != nil { desk.tickets.collect(desk.stories + archive, only: game) }
            }
            .onChange(of: desk.tickets.active) {
                if let item = press, desk.tickets.visible([item]).isEmpty { press = nil }
                if protected { editing = false }
            }
            .sensoryFeedback(.success, trigger: ticket?.opened)
        }
    }

    private func openWebsite() { page = WebPage(url: game.url) }

    private func ticketPanel(_ reports: [Story]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let ticket {
                if ticket.opened {
                    Label("已拆票", systemImage: "ticket.fill")
                        .font(.headline).foregroundStyle(Pitch.green)
                    if !ticket.note.isEmpty {
                        Text("赛前的我写道").font(.caption).foregroundStyle(Pitch.muted)
                        Text(ticket.note).font(.body.weight(.medium)).lineSpacing(4)
                            .textSelection(.enabled)
                    }
                    if chronological || desk.tickets.visible(reports).contains(where: { $0.date >= game.date }) {
                        Button {
                            withAnimation(reduceMotion ? nil : .snappy) { chronological.toggle() }
                            category = "全部"
                        } label: {
                            Label(chronological ? "恢复最新在前" : "按时间回看开赛后的报道",
                                  systemImage: chronological ? "arrow.up" : "clock.arrow.circlepath")
                                .font(.subheadline.bold()).frame(minHeight: 40)
                        }
                        .accessibilityIdentifier("ticket.timeline")
                    }
                } else if protected {
                    Label("\(game.league.rawValue) 防剧透中", systemImage: "eye.slash.fill")
                        .font(.headline).foregroundStyle(Pitch.green)
                    Text("现在只展示开赛前的本联赛报道。看完回放，拆票再读后续。")
                        .font(.subheadline).foregroundStyle(Pitch.muted).lineSpacing(3)
                    Button { action = .reveal } label: {
                        Label("看完了，拆票", systemImage: "ticket").font(.headline)
                            .foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 46)
                            .background(Pitch.field, in: RoundedRectangle(cornerRadius: 11))
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("ticket.reveal")
                } else {
                    Label("已存票根 · 开赛自动防剧透", systemImage: "checkmark.circle.fill")
                        .font(.headline).foregroundStyle(Pitch.green)
                    Text("届时将隐藏\(game.league.rawValue)新报道。看完回放，从「看台」或「赛程」拆票。")
                        .font(.subheadline).foregroundStyle(Pitch.muted).lineSpacing(3)
                    Button {
                        draft = ticket.note
                        editing = true
                    } label: {
                        Label(ticket.note.isEmpty ? "给赛后的自己留句话" : "编辑赛前手记", systemImage: "square.and.pencil")
                            .font(.subheadline.bold()).frame(minHeight: 40)
                    }
                    .accessibilityIdentifier("ticket.note")
                }
            } else {
                Button {
                    desk.tickets.keep(game, reports: reports)
                    Task { await desk.scores.enforceShields() }
                } label: {
                    HStack {
                        Label("存票根，开启防剧透", systemImage: "eye.slash")
                        Spacer()
                        Image(systemName: "plus.circle.fill").font(.title2)
                    }
                    .font(.headline).foregroundStyle(Pitch.green).frame(minHeight: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityIdentifier("ticket.keep")
                Text("开启后隐藏本场比分，撤下锁屏和灵动岛追踪。从开赛到拆票，隐藏「\(game.league.rawValue)」的新报道和图片。")
                    .font(.subheadline).foregroundStyle(Pitch.muted).lineSpacing(3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Pitch.surface, in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private func coverage(_ index: MatchIndex, rows: [Story]) -> some View {
        let ordered = chronological ? Array(rows.filter { $0.date >= game.date }.reversed()) : rows
        let matching = ordered.filter { story in
            let side = index.side(story)
            if category == game.left { return side != .right }
            if category == game.right { return side != .left }
            if category == "双方同篇" { return side == .both }
            return true
        }
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(chronological ? "开赛后时间线" : "两队报道").font(.title3.bold()).foregroundStyle(Pitch.ink)
                Spacer()
                if indexing || desk.busy { ProgressView().controlSize(.small) }
                Text("\(matching.count) 篇").font(.subheadline.monospacedDigit()).foregroundStyle(Pitch.muted)
            }
            Text(chronological ? "按发布时间从早到晚 · 开赛后 24 小时内" : "按队名和标签收录 · 赛前 7 天至开赛后 24 小时")
                .font(.caption).foregroundStyle(Pitch.muted)
            if leagueHidden && !protected {
                Text("另一张\(game.league.rawValue)票根仍在防剧透，部分报道暂时隐藏。")
                    .font(.footnote).foregroundStyle(Pitch.green)
            }
            Strip(labels: ["全部", game.left, game.right, "双方同篇"], choice: $category)
                .padding(.horizontal, -14)
            if !matching.isEmpty {
                NewsList(items: matching, now: .now, showClock: chronological, onOpen: read)
            } else if !indexing && !desk.busy {
                Text(category == "双方同篇" ? "暂时没有同时提到两队的报道。" : "还没收录到相关报道，可下拉刷新或查看赛事原页。")
                    .font(.subheadline).foregroundStyle(Pitch.muted)
                    .frame(maxWidth: .infinity, minHeight: 78).padding(.horizontal)
                    .background(Pitch.surface, in: RoundedRectangle(cornerRadius: 12))
                if rows.isEmpty && !leagueHidden {
                    let other = desk.tickets.visible(desk.stories).filter { $0.leagues.contains(game.league) }
                    if !other.isEmpty {
                        Text("\(game.league.rawValue)其他报道").font(.headline).padding(.top, 12)
                        NewsList(items: Array(other.prefix(5)), now: .now, onOpen: read)
                    }
                }
            }
        }
        .padding(.top, 4)
    }

    private func read(_ item: Story) {
        guard !desk.tickets.visible([item]).isEmpty else { return }
        desk.record(item)
        press = item
    }

    private var notebook: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("\(game.left) － \(game.right)").font(.headline)
                TextField("猜个比分，或写下你最期待的一幕…", text: $draft, axis: .vertical)
                    .lineLimit(3...6).padding(12).background(Pitch.paper, in: RoundedRectangle(cornerRadius: 10))
                    .onChange(of: draft) { draft = String(draft.prefix(100)) }
                    .accessibilityIdentifier("ticket.draft")
                HStack {
                    Text("仅保存在本机。开赛后封存，拆票时再见。")
                    Spacer()
                    Text("\(draft.count)/100").monospacedDigit()
                }
                .font(.caption).foregroundStyle(Pitch.muted)
                Spacer()
            }
            .padding()
            .navigationTitle("赛前手记").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { editing = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { desk.tickets.write(draft, for: game); editing = false }
                        .accessibilityIdentifier("ticket.save")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct MatchCard: View {
    let game: Fixture
    let now: Date
    let score: ScoreState?

    private var remaining: String {
        if let score { return (score.expiry ?? .distantFuture) < now ? "待刷新" : score.period }
        let minutes = Int(ceil(game.date.timeIntervalSince(now) / 60))
        if minutes <= 0 { return "计划开赛时间" }
        if minutes < 60 { return "还有 \(minutes) 分钟" }
        let hours = minutes / 60
        if hours >= 24 { return "还有 \(hours / 24) 天 \(hours % 24) 小时" }
        return "还有 \(hours) 时 \(minutes % 60) 分"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(game.round).font(.subheadline.bold())
                Spacer()
                Text(game.date, format: .dateTime.month().day().weekday(.wide))
                    .font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 19).padding(.top, 16)
            HStack(alignment: .top, spacing: 4) {
                team(game.left, at: 0)
                VStack(spacing: 6) {
                    Text(score?.score ?? game.date.clock)
                        .font(.system(size: 36, weight: .black, design: .rounded)).monospacedDigit()
                        .minimumScaleFactor(0.68).lineLimit(1).contentTransition(.numericText())
                    Text(remaining).font(.caption.bold().monospacedDigit())
                        .foregroundStyle(Color(red: 1, green: 0.88, blue: 0.56))
                }
                .padding(.top, 9)
                team(game.right, at: 1)
            }
            .padding(.horizontal, 10).padding(.vertical, 19)
            HStack(spacing: 0) {
                Circle().fill(Pitch.paper).frame(width: 17, height: 17)
                Rectangle().stroke(style: StrokeStyle(lineWidth: 0.5, dash: [4, 4]))
                    .frame(height: 0.5).opacity(0.5)
                Circle().fill(Pitch.paper).frame(width: 17, height: 17)
            }
            .padding(.horizontal, -8.5)
            HStack {
                Text("边线").font(.subheadline.weight(.black).italic())
                Text(" /  MATCHDAY").font(.system(size: 10, weight: .bold)).tracking(1.7)
                Spacer()
                Text("NO. \(game.id)").font(.caption.monospaced())
            }
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 18).padding(.top, 3).padding(.bottom, 13)
        }
        .foregroundStyle(.white)
        .background {
            ZStack {
                Pitch.field
                Court(basketball: game.league == .nba)
                    .stroke(.white.opacity(0.12), lineWidth: 1.5)
                    .padding(.vertical, 12).padding(.horizontal, -10)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 17))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .combine)
    }

    private func team(_ name: String, at index: Int) -> some View {
        VStack(spacing: 9) {
            AsyncImage(url: game.logos.count == 2 ? game.logos[index] : nil) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFit()
                } else {
                    Image(systemName: game.league == .nba ? "basketball" : "soccerball")
                        .font(.title).foregroundStyle(Pitch.field)
                }
            }
            .padding(8).frame(width: 62, height: 62)
            .background(.white, in: Circle())
            .accessibilityHidden(true)
            Text(name).font(.headline).multilineTextAlignment(.center)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct Court: Shape {
    let basketball: Bool

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height, r = min(w, h) * 0.21
        var p = Path()
        p.addRect(rect)
        p.move(to: CGPoint(x: w / 2, y: 0))
        p.addLine(to: CGPoint(x: w / 2, y: h))
        p.addEllipse(in: CGRect(x: w / 2 - r, y: h / 2 - r, width: 2 * r, height: 2 * r))
        for x in [CGFloat.zero, w] {
            let mid = CGPoint(x: x, y: h / 2)
            if basketball {
                p.addEllipse(in: CGRect(x: mid.x - h * 0.42, y: h * 0.08, width: h * 0.84, height: h * 0.84))
            }
            let depth: CGFloat = basketball ? 0.19 : 0.15
            p.addRect(CGRect(x: x == 0 ? 0 : w * (1 - depth), y: h * 0.27, width: w * depth, height: h * 0.46))
            if !basketball {
                p.addRect(CGRect(x: x == 0 ? 0 : w * 0.94, y: h * 0.39, width: w * 0.06, height: h * 0.22))
            }
        }
        return p
    }
}

private struct ScoreControls: View {
    @Environment(NewsDesk.self) private var desk
    let game: Fixture
    let now: Date
    @State private var message = ""
    @State private var switching = false

    var body: some View {
        let tracking = desk.scores.tracking.contains(game.id)
        let result = desk.scores.state(game)
        let scheduled = game.date.timeIntervalSince(now) > 900
        VStack(alignment: .leading, spacing: 7) {
            Divider()
            if game.date <= now {
                HStack(spacing: 5) {
                    if let value = result {
                        Text(value.checked, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute().second())
                            .monospacedDigit()
                        Text("更新")
                        if value.phase == .final { Text("· 已完赛") }
                    } else { Text(desk.scores.offline ? "比分源暂不可用" : "等待比分源更新") }
                    Spacer()
                    ToolButton(symbol: "arrow.clockwise", name: "刷新比分", busy: desk.scores.loading) {
                        Task { await desk.scores.refresh(focus: game, force: true) }
                    }
                }
                .font(.footnote).foregroundStyle(Pitch.muted)
            }
            if tracking || (result?.phase != .final && result?.phase != .interrupted && game.date.timeIntervalSince(now) > -6 * 3600) {
                Button {
                    switching = true
                    Task {
                        defer { switching = false }
                        if tracking { await desk.scores.stop(game.id) }
                        else {
                            do { try desk.scores.watch(game) }
                            catch { message = error.localizedDescription }
                        }
                    }
                } label: {
                    Label(tracking ? "停止追踪" : (scheduled ? "预约开赛追踪" : "追踪到灵动岛和锁屏"),
                          systemImage: tracking ? "pin.slash" : "pin.fill")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(Pitch.green)
                        .background(Pitch.wash, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .disabled(switching)
                .accessibilityIdentifier(tracking ? "score.stop" : "score.watch")
                Text(scheduled ? "开赛时在灵动岛和锁屏显示。锁屏更新由系统调度，可点刷新。" : "前台约每 20 秒更新。锁屏更新由系统调度，可直接点刷新。")
                    .font(.caption).foregroundStyle(Pitch.muted).lineSpacing(2)
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 12)
        .alert("暂时无法追踪", isPresented: Binding(get: { !message.isEmpty }, set: { if !$0 { message = "" } })) {
            Button("知道了") { message = "" }
        } message: { Text(message) }
    }
}

// The system editor saves only after confirmation. No access to the user's calendars is requested.
private struct GameCalendarEditor: UIViewControllerRepresentable {
    let game: Fixture
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: dismiss) }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let editor = EKEventEditViewController()
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        event.title = "\(game.league.rawValue) · \(game.left) vs \(game.right)"
        event.startDate = game.date
        event.endDate = game.date.addingTimeInterval(game.league == .nba ? 9000 : 7200)
        event.notes = "结束时间为估算值，以实际比赛为准。"
        event.url = URL(string: "sideline://match/" + game.id)
        editor.eventStore = store
        editor.event = event
        editor.editViewDelegate = context.coordinator
        return editor
    }

    func updateUIViewController(_ editor: EKEventEditViewController, context: Context) {}

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let dismiss: DismissAction
        init(dismiss: DismissAction) { self.dismiss = dismiss }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            dismiss()
        }
    }
}

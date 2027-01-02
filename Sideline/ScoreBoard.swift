import ActivityKit
import BackgroundTasks
import SwiftUI

@MainActor @Observable
final class ScoreBoard {
    static let shared = ScoreBoard()
    static let backgroundID = "com.shenshiye.Sideline.refreshScores"
    typealias MatchActivity = Activity<ScoreActivity>

    let tickets = TicketBook()
    private var known: [String: Fixture] = [:]
    private var results = Local.load("scores.1", [String: ScoreState]())
    private var labels = [String: League]()
    private(set) var tracking = Set<String>()
    private(set) var lastSync: Date?
    private(set) var offline = false
    private(set) var loading = false
    @ObservationIgnored private var inflight: Task<Void, Never>?
    @ObservationIgnored private var lastDetail = [String: Date]()

    private init() {
        remember(Local.load("scores.games.1", [Fixture]()) + Local.load("fixtures.1", [Fixture]()) + tickets.all.map(\.game))
        reconcileTracking()
    }

    var recent: [Fixture] {
        known.values.filter {
            let age = -$0.date.timeIntervalSinceNow
            return age >= 0 && age < 86400 && (age < 4 * 3600 || results[$0.id] != nil || tracking.contains($0.id))
        }.sorted { a, b in
            let aTracked = tracking.contains(a.id), bTracked = tracking.contains(b.id)
            if aTracked != bTracked { return aTracked }
            if a.league == .championship && b.league != .championship { return false }
            if b.league == .championship && a.league != .championship { return true }
            return a.date == b.date ? a.id < b.id : a.date > b.date
        }
    }

    func game(_ id: String) -> Fixture? { known[id] }
    func state(_ game: Fixture) -> ScoreState? {
        guard !tickets.shields(game.id) else { return nil }
        return results[game.id]
    }

    func remember(_ games: [Fixture]) {
        for game in games { known[game.id] = game }
        prune()
        Local.save(Array(known.values), "scores.games.1")
    }

    private func prune() {
        known = known.filter { $0.value.date.timeIntervalSinceNow > -86400 || tracking.contains($0.key) }
        results = results.filter { known[$0.key] != nil && !tickets.shields($0.key) }
    }

    func refreshLabels() async {
        let found = await ScoreFeed.liveLeagues()
        if !found.isEmpty { labels = found }
    }

    func reconcileTracking() {
        tracking = Set(MatchActivity.activities.map(\.attributes.gameID))
    }

    func refresh(focus: Fixture? = nil, force: Bool = false) async {
        if let inflight { await inflight.value }
        if let focus, known[focus.id] == nil { remember([focus]) }
        if !force, let lastSync, -lastSync.timeIntervalSinceNow < 12,
           focus == nil || results[focus!.id] != nil { return }
        if let inflight { await inflight.value; return }
        let job = Task { await self.load(focus: focus) }
        inflight = job
        await job.value
        inflight = nil
    }

    private func load(focus: Fixture?) async {
        loading = true
        defer { loading = false }
        reconcileTracking()
        await enforceShields()
        let rows = try? await ScoreFeed.current()
        var received = Set<String>()
        if let rows {
            for row in rows {
                guard let fixture = row.fixture(known: known[row.id], label: labels[row.id]),
                      fixture.date.timeIntervalSinceNow > -86400 else { continue }
                known[row.id] = fixture
                if tickets.shields(row.id) { continue }
                if let state = row.oriented(to: fixture) {
                    accept(state, for: row.id)
                    received.insert(row.id)
                }
            }
            await FeedHealth.shared.record("scoreFeed", "\(rows.count) events")
        }
        // The compact feed drops finished games. Consult the per-game archive for
        // tracked games and recently disappeared scores without flooding the host.
        var wanted = Array(tracking)
        if let focus { wanted.insert(focus.id, at: 0) }
        wanted += recent.map(\.id)
        var searched = Set<String>()
        var attempts = 0
        for id in wanted {
            guard !received.contains(id), searched.insert(id).inserted,
                  !tickets.shields(id), let game = known[id], game.date <= .now,
                  results[id]?.phase != .final else { continue }
            if focus?.id != id && !tracking.contains(id) {
                if attempts >= 2 || Date.now.timeIntervalSince(lastDetail[id] ?? .distantPast) < 180 { continue }
                attempts += 1
            }
            lastDetail[id] = .now
            if let row = await ScoreFeed.detail(id: id, start: game.date),
               let value = row.oriented(to: game), !tickets.shields(id) {
                accept(value, for: id)
                received.insert(id)
            }
        }
        prune()
        offline = rows == nil && received.isEmpty
        if !offline { lastSync = .now }
        Local.save(results, "scores.1")
        Local.save(Array(known.values), "scores.games.1")
        for activity in MatchActivity.activities {
            await update(activity)
        }
        reconcileTracking()
    }

    private func accept(_ state: ScoreState, for id: String) {
        guard !tickets.shields(id), results[id]?.checked ?? .distantPast <= state.checked else { return }
        if results[id]?.phase == .final && state.phase != .final { return }
        results[id] = state
    }

    func watch(_ game: Fixture) throws {
        guard !tickets.shields(game.id), state(game)?.phase != .final else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { throw WatchError.disabled }
        reconcileTracking()
        guard !tracking.contains(game.id) else { return }
        let attributes = ScoreActivity(gameID: game.id, start: game.date, left: game.left, right: game.right,
                                       round: game.round, basketball: game.league == .nba)
        let waiting = ScoreState(phase: .waiting, period: game.date > .now ? "待开赛" : "待更新", checked: .now)
        let value = state(game) ?? waiting
        let content = ActivityContent(state: value, staleDate: value.expiry ?? max(.now, game.date).addingTimeInterval(60))
        if game.date.timeIntervalSinceNow > 15 * 60 {
            if #available(iOS 26.0, *) {
                let alert = AlertConfiguration(title: "边线 · 开赛了", body: "\(game.left) 对阵 \(game.right)", sound: .default)
                _ = try MatchActivity.request(attributes: attributes, content: content, pushType: nil,
                                              style: .standard, alertConfiguration: alert, start: game.date)
            } else { throw WatchError.early }
        } else {
            _ = try MatchActivity.request(attributes: attributes, content: content, pushType: nil)
        }
        tracking.insert(game.id)
        remember([game])
        scheduleRefresh()
    }

    enum WatchError: LocalizedError {
        case early, disabled
        var errorDescription: String? {
            switch self {
            case .disabled: "请在系统设置的「边线」里允许实时活动。"
            case .early: "此系统版本请在开赛前 15 分钟内或比赛中开启。"
            }
        }
    }

    func stop(_ id: String) async {
        tracking.remove(id)
        for activity in MatchActivity.activities where activity.attributes.gameID == id {
            await end(activity)
        }
        if tracking.isEmpty { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.backgroundID) }
    }

    private func end(_ activity: MatchActivity) async {
        // Even a final snapshot retained during dismissal must be scoreless.
        await activity.end(ActivityContent(state: .hidden, staleDate: nil), dismissalPolicy: .immediate)
    }

    func enforceShields() async {
        let hidden = Set(tickets.all.filter { !$0.opened }.map(\.id))
        guard !hidden.isEmpty else { return }
        let hadScore = results.keys.contains(where: hidden.contains)
        results = results.filter { !hidden.contains($0.key) }
        if hadScore { Local.save(results, "scores.1") }
        for activity in MatchActivity.activities where hidden.contains(activity.attributes.gameID) {
            tracking.remove(activity.attributes.gameID)
            await end(activity)
        }
    }

    private func update(_ activity: MatchActivity) async {
        let id = activity.attributes.gameID
        if tickets.shields(id) { await end(activity); return }
        guard let value = results[id], value.checked >= activity.content.state.checked,
              activity.activityState != .ended, activity.activityState != .dismissed else { return }
        if #available(iOS 26.0, *), activity.activityState == .pending { return }
        if value.phase == .final, activity.content.state.phase == .final,
           Date.now.timeIntervalSince(activity.content.state.checked) > 180 {
            await end(activity)
            return
        }
        if value.phase == .final && activity.content.state.phase == .final { return }
        await activity.update(ActivityContent(state: value, staleDate: value.expiry))
        if tickets.shields(id) { await end(activity) }
    }

    func refreshActivity(_ id: String) async {
        guard let activity = MatchActivity.activities.first(where: { $0.attributes.gameID == id }) else { return }
        if tickets.shields(id) { await end(activity); return }
        guard let game = known[id] else { return }
        await refresh(focus: game, force: true)
        if tickets.shields(id) { await enforceShields() }
    }

    func scheduleRefresh() {
        let games = MatchActivity.activities.map(\.attributes)
        guard let first = games.map(\.start).min() else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.backgroundID)
        request.earliestBeginDate = max(Date.now.addingTimeInterval(120), first)
        do { try BGTaskScheduler.shared.submit(request) }
        catch { /* Low Power Mode and background refresh settings can prevent scheduling. */ }
    }

    func backgroundRefresh() async {
        reconcileTracking()
        guard !tracking.isEmpty else { return }
        scheduleRefresh()
        await refresh(force: true)
    }
}

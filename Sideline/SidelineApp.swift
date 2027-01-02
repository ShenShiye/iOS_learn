import SwiftUI
import UserNotifications

@main
struct SidelineApp: App {
    @State private var desk = NewsDesk()

    var body: some Scene {
        WindowGroup {
            Root()
                .environment(desk)
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .tint(Pitch.green)
        }
        .backgroundTask(.appRefresh(ScoreBoard.backgroundID)) {
            await ScoreBoard.shared.backgroundRefresh()
        }
    }
}

struct Root: View {
    @Environment(NewsDesk.self) private var desk
    @Environment(\.scenePhase) private var phase
    @AppStorage("interval") private var interval = 60
    @State private var tab = 0

    var body: some View {
        @Bindable var desk = desk
        TabView(selection: $tab) {
            Tab("看台", systemImage: "rectangle.grid.2x2", value: 0) { Stands() }
            Tab("赛程", systemImage: "calendar", value: 1) { Matchday(active: tab == 1) }
            Tab("球迷", systemImage: "sportscourt", value: 3) { FanHub(active: tab == 3) }
            Tab("我的", systemImage: "bookmark", value: 2) { Library() }
        }
        .sheet(item: $desk.current) { item in StoryReader(item: item) }
        .sheet(item: $desk.match) { game in MatchRoom(fixture: game) }
        .onOpenURL { link in
            guard link.scheme == "sideline", link.host == "match",
                  let game = desk.scores.game(link.lastPathComponent) else { return }
            desk.current = nil
            tab = 1
            desk.match = game
        }
        .task(id: phase == .active && (tab == 1 || desk.match != nil || !desk.scores.tracking.isEmpty)) {
            guard phase == .active, tab == 1 || desk.match != nil || !desk.scores.tracking.isEmpty else { return }
            while !Task.isCancelled {
                if tab == 1 || desk.match != nil || desk.scores.tracking.contains(where: {
                    (desk.scores.game($0)?.date ?? .distantPast).timeIntervalSinceNow < 60
                }) {
                    await desk.scores.refresh(focus: desk.match)
                }
                do { try await Task.sleep(for: .seconds(20)) } catch { return }
            }
        }
        .task(id: phase == .active ? desk.tickets.nextStart : nil) {
            guard phase == .active, let next = desk.tickets.nextStart else { return }
            do { try await Task.sleep(for: .seconds(max(0, next.timeIntervalSinceNow))) } catch { return }
            desk.tickets.tick()
        }
        .onChange(of: desk.tickets.active) {
            if let story = desk.current, desk.tickets.visible([story]).isEmpty { desk.current = nil }
        }
        .modifier(LocalTranslation())
        .task(id: phase) {
            if phase == .background { desk.scores.scheduleRefresh() }
            guard phase == .active else { return }
            desk.tickets.tick()
            desk.scores.reconcileTracking()
            await desk.scores.enforceShields()
            desk.alarms = Set(await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier))
            if Date().timeIntervalSince(desk.lastAttempt ?? .distantPast) >= 30 {
                await desk.refresh()
            }
        }
        .task(id: phase == .active ? interval : 0) {
            guard phase == .active, interval > 0 else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(interval)) } catch { return }
                if Date().timeIntervalSince(desk.lastAttempt ?? .distantPast) > Double(interval) - 1 {
                    await desk.refresh()
                }
            }
        }
    }
}

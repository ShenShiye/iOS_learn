import Foundation
import ActivityKit
import AppIntents

struct ScoreActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        enum Phase: String, Codable, Sendable { case waiting, playing, final, interrupted, hidden }
        var phase: Phase
        var period: String
        var left: Int?
        var right: Int?
        var checked: Date

        var score: String? {
            guard phase == .playing || phase == .final, let left, let right else { return nil }
            return "\(left) : \(right)"
        }

        var expiry: Date? {
            phase == .playing ? checked.addingTimeInterval(75) : nil
        }

        static var hidden: Self { .init(phase: .hidden, period: "防剧透", checked: .now) }
    }

    let gameID: String
    let start: Date
    let left: String
    let right: String
    let round: String
    let basketball: Bool

    var link: URL? { URL(string: "sideline://match/" + gameID) }
}

struct RefreshMatchScore: LiveActivityIntent {
    static var title: LocalizedStringResource = "刷新比赛比分"
    static var isDiscoverable: Bool { false }
    @Parameter(title: "比赛编号") var gameID: String

    init() {}
    init(gameID: String) { self.gameID = gameID }

    func perform() async throws -> some IntentResult {
        // LiveActivityIntent is executed by the host application, including from the Lock Screen.
        #if !SIDELINE_EXTENSION
        await ScoreBoard.shared.refreshActivity(gameID)
        #endif
        return .result()
    }
}

import ActivityKit
import SwiftUI
import WidgetKit

@main
struct ScoreWidgets: WidgetBundle {
    var body: some Widget { SidelineLiveScore() }
}

private let mint = Color(red: 0.49, green: 0.94, blue: 0.72)
private typealias ScoreContext = ActivityViewContext<ScoreActivity>

struct SidelineLiveScore: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ScoreActivity.self) { context in
            VStack(spacing: 11) {
                HStack {
                    Image(systemName: context.attributes.basketball ? "basketball.fill" : "soccerball")
                    Text(context.attributes.round).lineLimit(1)
                    Spacer()
                    Text("边线").italic()
                }
                .font(.caption.bold()).foregroundStyle(mint)
                ScoreLine(context: context)
                Controls(context: context)
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            .foregroundStyle(.white)
            .activityBackgroundTint(Color(red: 0.02, green: 0.12, blue: 0.095))
            .activitySystemActionForegroundColor(.white)
            .widgetURL(context.attributes.link)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.attributes.round).font(.caption.bold()).foregroundStyle(mint).padding(.leading, 5)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("边线").font(.caption.bold().italic()).foregroundStyle(mint).padding(.trailing, 5)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        ScoreLine(context: context)
                        Controls(context: context)
                    }
                    .padding(.horizontal, 5)
                }
            } compactLeading: {
                CompactSide(context: context, left: true)
            } compactTrailing: {
                CompactSide(context: context, left: false)
            } minimal: {
                if let score = context.state.score, !context.isStale {
                    Text(score.replacingOccurrences(of: " ", with: ""))
                        .font(.caption2.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.65)
                } else {
                    Image(systemName: context.state.phase == .hidden ? "eye.slash" : "sportscourt")
                        .foregroundStyle(mint)
                }
            }
            .keylineTint(mint)
            .widgetURL(context.attributes.link)
        }
    }
}

private struct CompactSide: View {
    let context: ScoreContext
    let left: Bool

    var body: some View {
        if let value = left ? context.state.left : context.state.right,
           context.state.score != nil, !context.isStale {
            let name = left ? context.attributes.left : context.attributes.right
            HStack(spacing: 3) {
                if left { Text(name.prefix(1)).font(.caption2.bold()).foregroundStyle(mint) }
                Text("\(value)").font(.subheadline.bold().monospacedDigit())
                    .contentTransition(.numericText())
                if !left { Text(name.prefix(1)).font(.caption2.bold()).foregroundStyle(mint) }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
        } else if left {
            Image(systemName: context.state.phase == .hidden ? "eye.slash" : context.attributes.basketball ? "basketball.fill" : "soccerball")
                .foregroundStyle(mint)
        } else {
            Text(context.isStale ? "待刷新" : context.state.period).font(.caption2.bold()).lineLimit(1)
        }
    }
}

private struct ScoreLine: View {
    let context: ScoreContext
    var body: some View {
        HStack(spacing: 8) {
            Text(context.attributes.left).frame(maxWidth: .infinity, alignment: .leading)
            Text(context.state.score ?? (context.state.phase == .hidden ? "—" : "VS"))
                .font(.system(size: 30, weight: .heavy, design: .rounded)).monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(context.isStale ? Color.secondary : .white)
            Text(context.attributes.right).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .font(.headline).lineLimit(1).minimumScaleFactor(0.62)
    }
}

private struct Controls: View {
    let context: ScoreContext
    var body: some View {
        HStack(spacing: 7) {
            if context.isStale {
                Text("待刷新").foregroundStyle(.orange)
            } else {
                Text(context.state.period).foregroundStyle(mint)
            }
            if context.state.phase == .waiting {
                Text(context.attributes.start, style: .time)
            } else if context.state.phase != .hidden {
                Text(context.state.checked, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute().second())
                Text("更新")
            }
            Spacer(minLength: 0)
            if context.state.phase != .hidden && context.state.phase != .final {
                Button(intent: RefreshMatchScore(gameID: context.attributes.gameID)) {
                    Label("刷新", systemImage: "arrow.clockwise").font(.caption.bold())
                        .padding(.horizontal, 2).frame(minHeight: 25)
                }
                .buttonStyle(.bordered).tint(mint)
            }
        }
        .font(.caption.weight(.semibold).monospacedDigit())
        .lineLimit(1).minimumScaleFactor(0.72)
    }
}

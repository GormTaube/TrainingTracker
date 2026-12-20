import ActivityKit
import SwiftUI
import WidgetKit

/// Colours from the app's Figma variables (day mode; the lock screen card is always light).
private enum Ink {
    static let base = Color(red: 0xE6 / 255, green: 0xE5 / 255, blue: 0xE3 / 255)
    static let sage = Color(red: 0xC0 / 255, green: 0xC3 / 255, blue: 0xB0 / 255)
    static let accent = Color(red: 0xDB / 255, green: 0x71 / 255, blue: 0x4F / 255)
    static let primary = Color(red: 0x2B / 255, green: 0x2D / 255, blue: 0x2C / 255)
}

/// Lock screen: REST and the exercise in mono, the countdown big, a thin progress line.
/// Dynamic Island: "Rest" and the countdown; minimal shows the countdown only.
struct RestTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestActivityAttributes.self) { context in
            LockScreenRest(state: context.state, exercise: context.attributes.exercise)
                .activityBackgroundTint(Ink.base)
                .activitySystemActionForegroundColor(Ink.primary)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text("REST").font(.system(size: 16, weight: .medium, design: .monospaced))
                        .foregroundStyle(Ink.sage)
                        .padding(.leading, 8)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    countdown(context.state)
                        .font(.system(size: 32, weight: .medium, design: .monospaced))
                        .foregroundStyle(Ink.accent)
                        .padding(.trailing, 8)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.attributes.exercise)
                        .font(.system(size: 12, weight: .light, design: .rounded))
                        .foregroundStyle(Ink.sage)
                        .lineLimit(1)
                }
            } compactLeading: {
                Text("Rest").font(.system(size: 14, weight: .light, design: .rounded))
                    .foregroundStyle(Ink.sage)
            } compactTrailing: {
                countdown(context.state)
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .foregroundStyle(Ink.accent)
                    .frame(maxWidth: 52)
            } minimal: {
                countdown(context.state)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(Ink.accent)
            }
            .keylineTint(Ink.accent)
        }
    }
}

/// Counts down to the end date while running; shows the frozen time while paused.
@ViewBuilder
private func countdown(_ state: RestActivityAttributes.ContentState) -> some View {
    if let end = state.endDate, end > .now {
        Text(timerInterval: Date.now...end, countsDown: true)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
    } else if let paused = state.pausedSeconds {
        Text(String(format: "%d:%02d", paused / 60, paused % 60)).monospacedDigit()
    } else {
        Text("0:00").monospacedDigit()
    }
}

private struct LockScreenRest: View {
    let state: RestActivityAttributes.ContentState
    let exercise: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(state.pausedSeconds != nil ? "REST · PAUSED" : "REST")
                    .font(.system(size: 16, weight: .medium, design: .monospaced))
                Spacer()
                Text(exercise)
                    .font(.system(size: 12, weight: .light, design: .rounded))
                    .lineLimit(1)
            }
            countdown(state)
                .font(.system(size: 48, weight: .medium, design: .monospaced))
                .foregroundStyle(Ink.accent)
            if let end = state.endDate, state.totalSeconds > 0 {
                ProgressView(timerInterval: end.addingTimeInterval(-Double(state.totalSeconds))...end,
                             countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                    .tint(Ink.primary)
            }
        }
        .foregroundStyle(Ink.primary)
        .padding(20)
    }
}

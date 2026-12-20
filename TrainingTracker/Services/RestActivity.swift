import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif

/// Starts, updates and ends the rest timer's Live Activity. Does nothing when Live Activities
/// are off for the app (Settings > WERKS) or before the widget extension is installed.
@MainActor
enum RestActivity {
    /// Set by the logger before the timer starts, shown on the lock screen.
    static var exercise = ""

    static func show(endDate: Date?, pausedSeconds: Int?, totalSeconds: Int) {
        #if canImport(ActivityKit)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = RestActivityAttributes.ContentState(endDate: endDate, pausedSeconds: pausedSeconds,
                                                        totalSeconds: totalSeconds)
        // Stale a minute after rest ends, so a forgotten timer clears itself.
        let stale = (endDate ?? .now.addingTimeInterval(Double(pausedSeconds ?? 0))).addingTimeInterval(60)
        let content = ActivityContent(state: state, staleDate: stale)
        if let current = Activity<RestActivityAttributes>.activities.first {
            Task { await current.update(content) }
        } else {
            _ = try? Activity.request(attributes: RestActivityAttributes(exercise: exercise),
                                      content: content, pushType: nil)
        }
        #endif
    }

    static func end() {
        #if canImport(ActivityKit)
        for activity in Activity<RestActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        #endif
    }
}

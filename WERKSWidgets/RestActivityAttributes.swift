import Foundation
#if canImport(ActivityKit)
import ActivityKit

/// The rest timer's Live Activity (lock screen and Dynamic Island). The same file is in the
/// WERKSWidgets extension, which draws it; keep the two copies identical.
struct RestActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// When rest ends, while running.
        var endDate: Date?
        /// Seconds left, while paused.
        var pausedSeconds: Int?
        /// Length of this rest, for the progress bar.
        var totalSeconds: Int
    }

    /// The exercise just logged ("BARBELL SQUAT"), or empty.
    var exercise: String
}
#endif

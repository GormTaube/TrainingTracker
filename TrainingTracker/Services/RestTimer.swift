import Foundation
import Observation
import UIKit
import UserNotifications

/// Rest timer between sets. Shows in the app and sends a notification
/// when rest is over, so it also works with the phone locked.
@Observable
final class RestTimer {
    /// When rest ends, while running.
    private(set) var endDate: Date?
    /// Seconds left, while paused.
    private(set) var pausedSeconds: Int?
    /// Length of the rest last started, used by reset.
    private(set) var totalSeconds = 0

    @ObservationIgnored private var task: Task<Void, Never>?
    private static let notificationID = "rest-timer"

    var isRunning: Bool { endDate != nil }
    var isPaused: Bool { pausedSeconds != nil }
    /// Running or paused.
    var isActive: Bool { isRunning || isPaused }

    /// Starts a new rest of the given length.
    func start(seconds: Int) {
        totalSeconds = seconds
        run(seconds: seconds)
    }

    /// Adds (or with a negative value removes) time from a running or paused timer.
    func add(_ seconds: Int) {
        if let paused = pausedSeconds {
            pausedSeconds = max(0, paused + seconds)
            return
        }
        guard let endDate else { return }
        let remaining = Int(endDate.timeIntervalSinceNow.rounded()) + seconds
        if remaining <= 0 { stop() } else { run(seconds: remaining) }
    }

    func pause() {
        guard let endDate else { return }
        let remaining = max(0, Int(endDate.timeIntervalSinceNow.rounded()))
        cancel()
        pausedSeconds = remaining
    }

    func resume() {
        guard let paused = pausedSeconds else { return }
        if paused > 0 { run(seconds: paused) } else { stop() }
    }

    /// Starts the last rest again from the beginning.
    func reset() {
        guard totalSeconds > 0 else { return }
        run(seconds: totalSeconds)
    }

    func stop() {
        cancel()
    }

    private func run(seconds: Int) {
        guard seconds > 0 else { stop(); return }
        let end = Date().addingTimeInterval(TimeInterval(seconds))
        endDate = end
        pausedSeconds = nil
        scheduleNotification(at: end)

        task?.cancel()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            self.endDate = nil
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    private func cancel() {
        task?.cancel()
        task = nil
        endDate = nil
        pausedSeconds = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
    }

    private func scheduleNotification(at date: Date) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Rest is over"
            content.body = "Time for the next set."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
            center.add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger))
        }
    }
}

import Foundation
import Observation
import UIKit
import UserNotifications

/// Rest timer between sets. Shows in the app and sends a notification
/// when rest is over, so it also works with the phone locked.
@Observable
final class RestTimer {
    private(set) var endDate: Date?
    private(set) var totalSeconds = 0

    @ObservationIgnored private var task: Task<Void, Never>?
    private static let notificationID = "rest-timer"

    var isRunning: Bool { endDate != nil }

    func start(seconds: Int) {
        guard seconds > 0 else { stop(); return }
        let end = Date().addingTimeInterval(TimeInterval(seconds))
        endDate = end
        totalSeconds = seconds
        scheduleNotification(at: end)

        task?.cancel()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            self.endDate = nil
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    /// Adds (or with a negative value removes) time from a running timer.
    func add(_ seconds: Int) {
        guard let endDate else { return }
        let remaining = Int(endDate.timeIntervalSinceNow.rounded()) + seconds
        if remaining <= 0 { stop() } else { start(seconds: remaining) }
    }

    func stop() {
        task?.cancel()
        task = nil
        endDate = nil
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

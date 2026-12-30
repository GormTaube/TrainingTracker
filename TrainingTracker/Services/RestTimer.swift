import Foundation
import AVFoundation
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

    /// Rest ran out and nothing has been started since: the pill stays accent.
    private(set) var timedOut = false
    /// Flips on each countdown beep (3, 2, 1) so the pill can pulse accent / primary.
    private(set) var pulse = false
    /// In the last three seconds.
    private(set) var isEnding = false

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var beepTask: Task<Void, Never>?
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
        Task { @MainActor in RestActivity.show(endDate: nil, pausedSeconds: remaining, totalSeconds: totalSeconds) }
    }

    /// Notifications were just allowed: also signal the rest that is running.
    func signalRunningRest() {
        if let endDate, endDate > .now { scheduleNotification(at: endDate) }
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
        Task { @MainActor in RestActivity.end() }
    }

    private func run(seconds: Int) {
        guard seconds > 0 else { stop(); return }
        let end = Date().addingTimeInterval(TimeInterval(seconds))
        endDate = end
        pausedSeconds = nil
        timedOut = false
        isEnding = false
        scheduleNotification(at: end)
        scheduleBeeps(until: end)
        let total = max(totalSeconds, seconds)
        Task { @MainActor in RestActivity.show(endDate: end, pausedSeconds: nil, totalSeconds: total) }

        task?.cancel()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            self.endDate = nil
            self.isEnding = false
            self.timedOut = true
            RestActivity.end()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    /// Start-lights countdown: a short beep at 3, 2 and 1 seconds left, a long higher one at 0.
    private func scheduleBeeps(until end: Date) {
        beepTask?.cancel()
        beepTask = Task { @MainActor [weak self] in
            for left in [3, 2, 1, 0] {
                let wait = end.timeIntervalSinceNow - Double(left)
                if wait < -0.3 { continue }
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                guard !Task.isCancelled, let self else { return }
                if left > 0 {
                    self.isEnding = true
                    self.pulse.toggle()
                    Beeper.shared.play(.short)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } else {
                    Beeper.shared.play(.long)
                }
            }
        }
    }

    private func cancel() {
        task?.cancel()
        task = nil
        beepTask?.cancel()
        beepTask = nil
        endDate = nil
        pausedSeconds = nil
        isEnding = false
        timedOut = false
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
    }

    private func scheduleNotification(at date: Date) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        // Never asks by itself: the logger explains first (RestSignal).
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
            else { return }
            let content = UNMutableNotificationContent()
            content.title = "Rest is over"
            content.body = "Time for the next set."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
            center.add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger))
        }
    }
}

/// The notification when rest is over (Gorm, 30 Dec: explain it before the iPhone asks).
enum RestSignal {
    case notAsked, on, off

    /// "Not now" on the logger's card: don't bring it up again. Settings still has it.
    static let explainedKey = "restSignal.explained"

    var label: String {
        switch self {
        case .notAsked: "Turn on"
        case .on: "On"
        case .off: "Off"
        }
    }

    static func status() async -> RestSignal {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .off
        default: .on
        }
    }

    /// Shows the iPhone's question.
    static func ask() async -> RestSignal {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        return await status()
    }

    /// The logger's card is due: never explained and the iPhone hasn't asked.
    static func needsExplaining() async -> Bool {
        guard !UserDefaults.standard.bool(forKey: explainedKey) else { return false }
        return await status() == .notAsked
    }
}

/// Keeps the screen on while an exercise is open (Gorm, 30 Dec). Counted, because the next
/// exercise's logger appears before the last one is gone.
@MainActor
enum ScreenAwake {
    private static var holders = 0
    static func hold() { holders += 1; UIApplication.shared.isIdleTimerDisabled = true }
    static func release() {
        holders = max(0, holders - 1)
        UIApplication.shared.isIdleTimerDisabled = holders > 0
    }
}

/// Plays the countdown beeps: short 880 Hz blips and a long 1320 Hz tone, made in code (no
/// sound files). Uses the ambient session so music keeps playing and the mute switch is honoured.
final class Beeper {
    static let shared = Beeper()
    enum Kind { case short, long }

    private var players: [Kind: AVAudioPlayer] = [:]

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        players[.short] = try? AVAudioPlayer(data: Self.tone(hz: 880, seconds: 0.14))
        players[.long] = try? AVAudioPlayer(data: Self.tone(hz: 1320, seconds: 0.6))
        players.values.forEach { $0.prepareToPlay() }
    }

    func play(_ kind: Kind) {
        try? AVAudioSession.sharedInstance().setActive(true)
        guard let player = players[kind] else { return }
        player.currentTime = 0
        player.play()
    }

    /// A 16-bit mono WAV sine tone with 8 ms fades so it doesn't click.
    private static func tone(hz: Double, seconds: Double, rate: Double = 44_100) -> Data {
        let count = Int(seconds * rate)
        var samples = [Int16](repeating: 0, count: count)
        let fade = Int(0.008 * rate)
        for i in 0..<count {
            let envelope = min(1, Double(min(i, count - 1 - i)) / Double(fade))
            samples[i] = Int16(sin(2 * .pi * hz * Double(i) / rate) * envelope * 0.6 * Double(Int16.max))
        }
        var data = Data()
        func put<T>(_ value: T) { withUnsafeBytes(of: value) { data.append(contentsOf: $0) } }
        let bytes = UInt32(count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); put(UInt32(36 + bytes).littleEndian)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16).littleEndian)
        put(UInt16(1).littleEndian); put(UInt16(1).littleEndian)
        put(UInt32(rate).littleEndian); put(UInt32(rate * 2).littleEndian)
        put(UInt16(2).littleEndian); put(UInt16(16).littleEndian)
        data.append(contentsOf: Array("data".utf8)); put(bytes.littleEndian)
        samples.forEach { put($0.littleEndian) }
        return data
    }
}

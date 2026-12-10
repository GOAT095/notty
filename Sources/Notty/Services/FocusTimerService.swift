import SwiftUI
import UserNotifications

enum FocusPhase: String, CaseIterable {
    case focus = "Focus"
    case shortBreak = "Short Break"
    case longBreak = "Long Break"

    var defaultMinutes: Int {
        switch self {
        case .focus: return 25
        case .shortBreak: return 5
        case .longBreak: return 15
        }
    }

    var color: Color {
        switch self {
        case .focus: return .orange
        case .shortBreak: return .green
        case .longBreak: return .cyan
        }
    }
}

@MainActor
final class FocusTimerService: ObservableObject {
    @Published var phase: FocusPhase = .focus
    @Published var isRunning: Bool = false
    @Published var remainingSeconds: Int = 25 * 60
    @Published var totalSeconds: Int = 25 * 60
    @Published var completedSessionsToday: Int = 0

    private var timer: Timer?

    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return 1.0 - (Double(remainingSeconds) / Double(totalSeconds))
    }

    var formattedRemaining: String {
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    func selectPhase(_ newPhase: FocusPhase) {
        pause()
        phase = newPhase
        totalSeconds = newPhase.defaultMinutes * 60
        remainingSeconds = totalSeconds
    }

    func setCustomMinutes(_ minutes: Int) {
        pause()
        let clamped = max(1, min(180, minutes))
        totalSeconds = clamped * 60
        remainingSeconds = totalSeconds
    }

    func toggleStartPause() {
        if isRunning {
            pause()
        } else {
            start()
        }
    }

    func start() {
        guard !isRunning else { return }
        if remainingSeconds <= 0 {
            remainingSeconds = totalSeconds
        }
        isRunning = true
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
    }

    func pause() {
        isRunning = false
        timer?.invalidate()
        timer = nil
    }

    func reset() {
        pause()
        remainingSeconds = totalSeconds
    }

    private func tick() {
        if remainingSeconds > 1 {
            remainingSeconds -= 1
        } else {
            remainingSeconds = 0
            pause()
            handleCompletion()
        }
    }

    private func handleCompletion() {
        if phase == .focus {
            completedSessionsToday += 1
        }
        AppState.shared.showHUD(
            HUDBanner(
                icon: "checkmark.circle.fill",
                title: "\(phase.rawValue) Complete",
                subtitle: phase == .focus ? "Time for a break" : "Ready to focus",
                tint: phase.color
            ),
            duration: 3.5
        )
        sendNotification(title: "\(phase.rawValue) Complete", body: phase == .focus ? "Great session! Take a short break." : "Break is over. Ready for the next focus block.")
        // Auto-advance phase
        let next: FocusPhase = (phase == .focus) ? .shortBreak : .focus
        selectPhase(next)
    }

    private func sendNotification(title: String, body: String) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            center.add(req)
        }
    }
}

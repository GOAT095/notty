import SwiftUI
import Combine
import ServiceManagement

enum NotchTab: String, CaseIterable, Identifiable {
    case home = "Home"
    case shelf = "Shelf"
    case clipboard = "Clipboard"
    case focus = "Focus"
    case terminal = "Terminal"
    case utilities = "Tools"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "music.note.house.fill"
        case .shelf: return "tray.and.arrow.down.fill"
        case .clipboard: return "doc.on.clipboard.fill"
        case .focus: return "timer"
        case .terminal: return "terminal.fill"
        case .utilities: return "square.grid.2x2.fill"
        }
    }
}

enum NotchDisplayMode: String, CaseIterable, Identifiable {
    case auto = "Auto"
    case attached = "Top Bezel"
    case floating = "Floating Pill"

    var id: String { rawValue }
}

struct HUDBanner: Equatable, Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let value: Double?
    let subtitle: String?
    let tint: Color

    init(icon: String, title: String, value: Double? = nil, subtitle: String? = nil, tint: Color = .white) {
        self.icon = icon
        self.title = title
        self.value = value
        self.subtitle = subtitle
        self.tint = tint
    }
}

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    // MARK: - Island UI State
    @Published var isExpanded: Bool = false
    @Published var isPinnedOpen: Bool = false
    @Published var isHoveringNotch: Bool = false
    @Published var isDraggingOver: Bool = false
    @Published var isCommandPaletteOpen: Bool = false
    @Published var isKeyboardLocked: Bool = false
    @Published var isCleanScreenActive: Bool = false
    @Published var isCameraMirrorActive: Bool = false
    @Published var activeTab: NotchTab = .home
    @Published var hudBanner: HUDBanner?

    // MARK: - Settings (persisted)
    @AppStorage("notty.hoverToOpen") var hoverToOpen: Bool = true
    @AppStorage("notty.hoverDelayMs") var hoverDelayMs: Double = 90
    @AppStorage("notty.autoCollapseDelay") var autoCollapseDelay: Double = 0.35
    @AppStorage("notty.hideNotchBlackBar") var hideNotchBlackBar: Bool = false
    @AppStorage("notty.displayMode") var displayModeRaw: String = NotchDisplayMode.auto.rawValue
    @AppStorage("notty.autoStageScreenshots") var autoStageScreenshots: Bool = true
    @AppStorage("notty.enableOCR") var enableOCR: Bool = true
    @AppStorage("notty.maxClipboardItems") var maxClipboardItems: Int = 50
    @AppStorage("notty.showIdlePill") var showIdlePill: Bool = true
    @AppStorage("notty.enableSystemHUD") var enableSystemHUD: Bool = true
    @AppStorage("notty.accentName") var accentName: String = "Blue"
    @AppStorage("notty.scratchpad") var scratchpadText: String = ""

    var displayMode: NotchDisplayMode {
        get { NotchDisplayMode(rawValue: displayModeRaw) ?? .auto }
        set { displayModeRaw = newValue.rawValue }
    }

    var accentColor: Color {
        switch accentName {
        case "Purple": return .purple
        case "Pink": return .pink
        case "Orange": return .orange
        case "Green": return .green
        case "Cyan": return .cyan
        default: return .blue
        }
    }

    // MARK: - Services
    let media = MediaService()
    let clipboard = ClipboardService()
    let shelf = FileShelfService()
    let system = SystemMonitorService()
    let focus = FocusTimerService()
    let terminal = TerminalService()
    let windowSnap = WindowSnapService()
    let devMonitor = DevMonitorService()

    private var hudDismissTask: Task<Void, Never>?

    private init() {
        clipboard.onClipboardCaptured = { [weak self] item in
            guard let self else { return }
            if item.kind == .image, self.enableOCR {
                self.clipboard.runOCR(on: item.id)
            }
        }
        system.onVolumeOrBrightnessHUD = { [weak self] banner in
            guard let self, self.enableSystemHUD else { return }
            self.showHUD(banner)
        }
    }

    func showHUD(_ banner: HUDBanner, duration: TimeInterval = 1.8) {
        hudDismissTask?.cancel()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            hudBanner = banner
        }
        hudDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    self?.hudBanner = nil
                }
            }
        }
    }

    func expand(to tab: NotchTab? = nil) {
        if let tab { activeTab = tab }
        withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
            isExpanded = true
        }
    }

    func collapse(force: Bool = false) {
        if !force && (isPinnedOpen || isDraggingOver || isCommandPaletteOpen || isCameraMirrorActive) {
            return
        }
        withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
            isExpanded = false
            isCommandPaletteOpen = false
        }
    }

    func toggleExpanded() {
        if isExpanded {
            isPinnedOpen = false
            collapse(force: true)
        } else {
            expand()
        }
    }

    func toggleLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Silently ignore if running outside signed bundle
        }
    }
}

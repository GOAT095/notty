import SwiftUI
import AppKit
import Combine

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class NotchWindowController: NSObject {
    private var panel: NotchPanel?
    private var blackBarWindow: NSWindow?
    private var cleanLockWindow: NSWindow?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var globalClickMonitor: Any?
    private var hoverTimer: Timer?
    private var collapseTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    private let state = AppState.shared
    private let openSettingsAction: () -> Void

    private var notchWidth: CGFloat = 196
    private var notchHeight: CGFloat = 34
    private var isFloating: Bool = true

    // Fixed panel canvas so SwiftUI animates at 120Hz with zero NSWindow resize stutter
    private let panelSize = CGSize(width: 720, height: 400)
    private let expandedSize = CGSize(width: 630, height: 326)

    init(openSettingsAction: @escaping () -> Void) {
        self.openSettingsAction = openSettingsAction
        super.init()
        setupPanel()
        setupMonitors()
        bindState()
    }

    deinit {
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        if let globalClickMonitor { NSEvent.removeMonitor(globalClickMonitor) }
    }

    private func detectScreenGeometry() -> (screen: NSScreen, notchW: CGFloat, notchH: CGFloat, floating: Bool) {
        let screen = NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
        let hasPhysicalNotch = screen.safeAreaInsets.top > 0

        let floating: Bool
        switch state.displayMode {
        case .auto: floating = !hasPhysicalNotch
        case .attached: floating = false
        case .floating: floating = true
        }

        var nWidth: CGFloat = 196
        var nHeight: CGFloat = 34
        if hasPhysicalNotch,
           let leftRect = screen.auxiliaryTopLeftArea,
           let rightRect = screen.auxiliaryTopRightArea {
            let gap = rightRect.minX - leftRect.maxX
            if gap > 80 {
                nWidth = gap
            }
            nHeight = max(screen.safeAreaInsets.top, 32)
        }
        return (screen, nWidth, nHeight, floating)
    }

    private func setupPanel() {
        let geom = detectScreenGeometry()
        self.notchWidth = geom.notchW
        self.notchHeight = geom.notchH
        self.isFloating = geom.floating

        let x = geom.screen.frame.midX - panelSize.width / 2
        let y = geom.screen.frame.maxY - panelSize.height
        let panelRect = NSRect(x: x, y: y, width: panelSize.width, height: panelSize.height)

        let p = NotchPanel(
            contentRect: panelRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .statusBar + 2
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false

        let rootView = NotchContainerView(
            state: state,
            media: state.media,
            focus: state.focus,
            system: state.system,
            shelf: state.shelf,
            notchWidth: notchWidth,
            notchHeight: notchHeight,
            isFloating: isFloating,
            expandedSize: expandedSize,
            openSettingsAction: openSettingsAction
        )

        let hosting = NSHostingView(rootView: rootView)
        hosting.frame = NSRect(origin: .zero, size: panelSize)
        hosting.autoresizingMask = [.width, .height]
        p.contentView = hosting
        p.orderFrontRegardless()

        self.panel = p
        updateBlackBar()
    }

    func rebuildPanel() {
        panel?.close()
        panel = nil
        setupPanel()
    }

    private func bindState() {
        state.$isExpanded
            .receive(on: DispatchQueue.main)
            .sink { [weak self] expanded in
                guard let self, let panel = self.panel else { return }
                panel.ignoresMouseEvents = !expanded
                if expanded {
                    panel.makeKeyAndOrderFront(nil)
                }
            }
            .store(in: &cancellables)

        state.$isCommandPaletteOpen
            .receive(on: DispatchQueue.main)
            .sink { [weak self] open in
                if open {
                    self?.state.expand()
                    self?.panel?.ignoresMouseEvents = false
                    self?.panel?.makeKeyAndOrderFront(nil)
                }
            }
            .store(in: &cancellables)

        state.$isKeyboardLocked
            .receive(on: DispatchQueue.main)
            .sink { [weak self] locked in
                if locked {
                    self?.showKeyboardCleanOverlay()
                } else {
                    self?.cleanLockWindow?.close()
                    self?.cleanLockWindow = nil
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.rebuildPanel()
            }
            .store(in: &cancellables)
    }

    func updateBlackBar() {
        blackBarWindow?.close()
        blackBarWindow = nil

        guard state.hideNotchBlackBar else { return }
        let geom = detectScreenGeometry()
        guard geom.screen.safeAreaInsets.top > 0 else { return }

        let barHeight = geom.screen.safeAreaInsets.top
        let rect = NSRect(
            x: geom.screen.frame.minX,
            y: geom.screen.frame.maxY - barHeight,
            width: geom.screen.frame.width,
            height: barHeight
        )
        let win = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        win.backgroundColor = .black
        win.level = .normal + 1
        win.ignoresMouseEvents = true
        win.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        win.orderFrontRegardless()
        blackBarWindow = win
    }

    // MARK: - Mouse Hover, Drag & Click-Through Hit Testing
    private func setupMonitors() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            Task { @MainActor in
                self?.handleMouseMoved(isDragging: event.type == .leftMouseDragged)
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            Task { @MainActor in
                self?.handleMouseMoved(isDragging: event.type == .leftMouseDragged)
            }
            return event
        }
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.state.isExpanded else { return }
                let loc = NSEvent.mouseLocation
                let geom = self.detectScreenGeometry()
                let expandedRect = NSRect(
                    x: geom.screen.frame.midX - self.expandedSize.width / 2,
                    y: geom.screen.frame.maxY - self.expandedSize.height - (self.isFloating ? 8 : 0),
                    width: self.expandedSize.width,
                    height: self.expandedSize.height + 12
                )
                if !expandedRect.contains(loc) {
                    self.state.collapse(force: false)
                }
            }
        }
    }

    private func handleMouseMoved(isDragging: Bool) {
        let loc = NSEvent.mouseLocation
        let geom = detectScreenGeometry()
        let screen = geom.screen

        let hitRect: NSRect
        if state.isExpanded {
            let hitWidth = expandedSize.width + 16
            let hitHeight = expandedSize.height + (isFloating ? 16 : 8)
            hitRect = NSRect(
                x: screen.frame.midX - hitWidth / 2,
                y: screen.frame.maxY - hitHeight,
                width: hitWidth,
                height: hitHeight
            )
        } else if isDragging {
            let hitWidth = max((isFloating ? 196 : notchWidth) + 24, 210)
            let hitHeight = (isFloating ? 42 : notchHeight + 8)
            hitRect = NSRect(
                x: screen.frame.midX - hitWidth / 2,
                y: screen.frame.maxY - hitHeight,
                width: hitWidth,
                height: hitHeight
            )
        } else {
            // Strictly inside the notch/pill bounds so hovering near the outside never triggers it
            let baseW = isFloating ? 196 : notchWidth
            let baseH = isFloating ? 32 : notchHeight
            let hitWidth = max(baseW - 14, 110)
            let hitHeight = max(baseH - 4, 22)
            let hitTop = isFloating ? (screen.frame.maxY - 8) : screen.frame.maxY
            hitRect = NSRect(
                x: screen.frame.midX - hitWidth / 2,
                y: hitTop - hitHeight,
                width: hitWidth,
                height: hitHeight
            )
        }

        let inside = hitRect.contains(loc)

        // Only intercept clicks when cursor is actually over the island
        if let panel {
            let shouldAcceptMouse = inside || state.isExpanded
            if panel.ignoresMouseEvents == shouldAcceptMouse {
                panel.ignoresMouseEvents = !shouldAcceptMouse
            }
        }

        if inside {
            collapseTimer?.invalidate()
            collapseTimer = nil
            state.isHoveringNotch = true

            if !state.isExpanded && (state.hoverToOpen || isDragging) {
                let delay = isDragging ? 0.0 : max(0.0, state.hoverDelayMs / 1000.0)
                if delay <= 0.015 {
                    hoverTimer?.invalidate()
                    hoverTimer = nil
                    state.expand(to: isDragging ? .shelf : nil)
                } else if hoverTimer == nil {
                    hoverTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
                        Task { @MainActor in
                            self?.hoverTimer = nil
                            if self?.state.isHoveringNotch == true {
                                self?.state.expand(to: isDragging ? .shelf : nil)
                            }
                        }
                    }
                }
            }
        } else {
            hoverTimer?.invalidate()
            hoverTimer = nil
            state.isHoveringNotch = false

            if state.isExpanded && collapseTimer == nil {
                let delay = max(0.20, state.autoCollapseDelay)
                collapseTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
                    Task { @MainActor in
                        self?.collapseTimer = nil
                        if self?.state.isHoveringNotch == false {
                            self?.state.collapse()
                        }
                    }
                }
            }
        }
    }

    // MARK: - Keyboard Cleaning Lock Overlay
    private func showKeyboardCleanOverlay() {
        cleanLockWindow?.close()
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }

        let win = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.level = .screenSaver
        win.backgroundColor = NSColor.black.withAlphaComponent(0.75)
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let view = KeyboardCleanLockView { [weak self] in
            self?.state.isKeyboardLocked = false
        }
        win.contentView = NSHostingView(rootView: view)
        win.makeKeyAndOrderFront(nil)
        cleanLockWindow = win
    }
}

struct KeyboardCleanLockView: View {
    let onUnlock: () -> Void
    @StateObject private var remaining = LocalBox(20)
    @StateObject private var monitor = LocalBox<Any?>(nil)

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "keyboard.badge.ellipsis")
                .font(.system(size: 52))
                .foregroundStyle(.orange)
            Text("Keyboard Cleaning Mode")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(.white)
            Text("Wipe your keyboard safely. Auto-unlocks in \(remaining.value)s or click Unlock.")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.7))
            Button("Unlock Now (⌘⎋)") {
                onUnlock()
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            monitor.value = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                if event.modifierFlags.contains(.command) && event.keyCode == 53 {
                    onUnlock()
                }
                return nil
            }
            Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
                Task { @MainActor in
                    if remaining.value > 1 {
                        remaining.value -= 1
                    } else {
                        timer.invalidate()
                        onUnlock()
                    }
                }
            }
        }
        .onDisappear {
            if let mon = monitor.value { NSEvent.removeMonitor(mon) }
        }
    }
}

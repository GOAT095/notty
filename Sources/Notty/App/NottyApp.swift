import SwiftUI
import AppKit
import Carbon

@main
struct NottyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @ObservedObject private var state = AppState.shared

    var body: some Scene {
        MenuBarExtra("Notty", systemImage: "menubar.rectangle") {
            Button(state.isExpanded ? "Collapse Island" : "Open Island (⌥Space)") {
                state.toggleExpanded()
            }
            Button("Command Palette (⌘⇧K)") {
                state.expand()
                state.isCommandPaletteOpen = true
            }

            Divider()

            Button("Capture Screenshot to Shelf") {
                state.shelf.captureScreenshotToShelf()
            }
            Button(state.system.isKeepAwakeActive ? "Disable Keep Awake" : "Keep Mac Awake") {
                state.system.toggleKeepAwake()
            }
            Button("Sample Screen Color") {
                state.windowSnap.pickScreenColor()
            }

            Divider()

            Button("Settings...") {
                appDelegate.openSettings()
            }
            .keyboardShortcut(",", modifiers: .command)

            Divider()

            Button("Quit Notty") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var notchController: NotchWindowController?
    private var settingsWindow: NSWindow?
    private var hotKeyRefs: [EventHotKeyRef?] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        notchController = NotchWindowController { [weak self] in
            self?.openSettings()
        }
        registerGlobalHotKeys()
    }

    func openSettings() {
        if settingsWindow == nil {
            let view = SettingsView(
                state: AppState.shared,
                onRebuildNotch: { [weak self] in
                    self?.notchController?.rebuildPanel()
                },
                onUpdateBlackBar: { [weak self] in
                    self?.notchController?.updateBlackBar()
                }
            )
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 470, height: 460),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            win.title = "Notty Settings"
            win.center()
            win.contentView = NSHostingView(rootView: view)
            win.isReleasedWhenClosed = false
            settingsWindow = win
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func registerGlobalHotKeys() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hkID = EventHotKeyID()
            GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hkID
            )
            Task { @MainActor in
                switch hkID.id {
                case 1:
                    AppState.shared.toggleExpanded()
                case 2:
                    AppState.shared.expand()
                    AppState.shared.isCommandPaletteOpen = true
                default:
                    break
                }
            }
            return noErr
        }, 1, &eventType, nil, nil)

        // ⌥ Space (keyCode 49 = Space, optionKey)
        var ref1: EventHotKeyRef?
        let id1 = EventHotKeyID(signature: OSType(0x4E4F5431), id: 1)
        RegisterEventHotKey(49, UInt32(optionKey), id1, GetApplicationEventTarget(), 0, &ref1)
        hotKeyRefs.append(ref1)

        // ⌘⇧ K (keyCode 40 = K, cmdKey + shiftKey)
        var ref2: EventHotKeyRef?
        let id2 = EventHotKeyID(signature: OSType(0x4E4F5432), id: 2)
        RegisterEventHotKey(40, UInt32(cmdKey | shiftKey), id2, GetApplicationEventTarget(), 0, &ref2)
        hotKeyRefs.append(ref2)
    }
}

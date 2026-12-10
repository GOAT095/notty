import SwiftUI
import AppKit
import ApplicationServices

enum WindowSnapLayout: String, CaseIterable, Identifiable {
    case leftHalf = "Left"
    case rightHalf = "Right"
    case topHalf = "Top"
    case bottomHalf = "Bottom"
    case maximize = "Maximize"
    case center = "Center"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .leftHalf: return "rectangle.lefthalf.filled"
        case .rightHalf: return "rectangle.righthalf.filled"
        case .topHalf: return "rectangle.tophalf.filled"
        case .bottomHalf: return "rectangle.bottomhalf.filled"
        case .maximize: return "arrow.up.left.and.arrow.down.right"
        case .center: return "rectangle.center.inset.filled"
        }
    }
}

@MainActor
final class WindowSnapService: ObservableObject {
    @Published var hasAccessibilityPermission: Bool = AXIsProcessTrusted()

    func refreshPermission() {
        hasAccessibilityPermission = AXIsProcessTrusted()
    }

    func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            self.refreshPermission()
        }
    }

    func snapFrontmostWindow(_ layout: WindowSnapLayout) {
        refreshPermission()
        guard hasAccessibilityPermission else {
            requestAccessibilityPermission()
            AppState.shared.showHUD(HUDBanner(icon: "lock.shield", title: "Grant Accessibility", subtitle: "Enable Notty in Settings", tint: .yellow))
            return
        }

        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.bundleIdentifier != Bundle.main.bundleIdentifier else {
            return
        }

        let appElement = AXUIElementCreateApplication(frontApp.processIdentifier)
        var focusedWindow: AnyObject?
        let res = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedWindow)
        guard res == .success, let windowElement = focusedWindow else { return }
        let axWindow = windowElement as! AXUIElement

        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let fullFrame = screen.frame

        // Accessibility coordinates use top-left origin of primary screen
        let primaryHeight = NSScreen.screens.first?.frame.height ?? fullFrame.height
        let visibleTop = primaryHeight - visible.maxY

        var targetRect: CGRect
        switch layout {
        case .leftHalf:
            targetRect = CGRect(x: visible.minX, y: visibleTop, width: visible.width / 2, height: visible.height)
        case .rightHalf:
            targetRect = CGRect(x: visible.minX + visible.width / 2, y: visibleTop, width: visible.width / 2, height: visible.height)
        case .topHalf:
            targetRect = CGRect(x: visible.minX, y: visibleTop, width: visible.width, height: visible.height / 2)
        case .bottomHalf:
            targetRect = CGRect(x: visible.minX, y: visibleTop + visible.height / 2, width: visible.width, height: visible.height / 2)
        case .maximize:
            targetRect = CGRect(x: visible.minX, y: visibleTop, width: visible.width, height: visible.height)
        case .center:
            let w = visible.width * 0.72
            let h = visible.height * 0.78
            targetRect = CGRect(
                x: visible.minX + (visible.width - w) / 2,
                y: visibleTop + (visible.height - h) / 2,
                width: w,
                height: h
            )
        }

        var origin = targetRect.origin
        var size = targetRect.size
        if let posVal = AXValueCreate(.cgPoint, &origin) {
            AXUIElementSetAttributeValue(axWindow, kAXPositionAttribute as CFString, posVal)
        }
        if let sizeVal = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(axWindow, kAXSizeAttribute as CFString, sizeVal)
        }

        AppState.shared.showHUD(HUDBanner(icon: layout.icon, title: "Snapped \(layout.rawValue)", tint: .blue))
    }

    func pickScreenColor() {
        let sampler = NSColorSampler()
        sampler.show { color in
            guard let srgb = color?.usingColorSpace(.sRGB) else { return }
            let r = Int(round(srgb.redComponent * 255))
            let g = Int(round(srgb.greenComponent * 255))
            let b = Int(round(srgb.blueComponent * 255))
            let hex = String(format: "#%02X%02X%02X", r, g, b)

            Task { @MainActor in
                AppState.shared.clipboard.copyText(hex)
                AppState.shared.showHUD(HUDBanner(icon: "eyedropper.halffull", title: "Copied \(hex)", tint: Color(red: srgb.redComponent, green: srgb.greenComponent, blue: srgb.blueComponent)))
            }
        }
    }
}

import SwiftUI

struct SettingsView: View {
    @ObservedObject var state: AppState
    let onRebuildNotch: () -> Void
    let onUpdateBlackBar: () -> Void

    @StateObject private var launchAtLogin = LocalBox(false)

    var body: some View {
        Form {
            Section("Notch & Appearance") {
                Picker("Display Mode", selection: Binding(
                    get: { state.displayMode },
                    set: {
                        state.displayMode = $0
                        onRebuildNotch()
                    }
                )) {
                    ForEach(NotchDisplayMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }

                Picker("Accent Color", selection: $state.accentName) {
                    ForEach(["Blue", "Purple", "Pink", "Orange", "Green", "Cyan"], id: \.self) { name in
                        Text(name).tag(name)
                    }
                }

                Toggle("Hide Notch (Black Menu Bar)", isOn: $state.hideNotchBlackBar)
                    .onChange(of: state.hideNotchBlackBar) { _, _ in
                        onUpdateBlackBar()
                    }

                Toggle("Show System HUDs in Notch", isOn: $state.enableSystemHUD)
            }

            Section("Interaction") {
                Toggle("Hover over Notch to Open", isOn: $state.hoverToOpen)

                HStack {
                    Text("Hover Delay")
                    Slider(value: $state.hoverDelayMs, in: 0...250, step: 10)
                    Text(state.hoverDelayMs == 0 ? "Instant" : "\(Int(state.hoverDelayMs)) ms")
                        .font(.system(.body, design: .monospaced))
                        .frame(width: 66, alignment: .trailing)
                }

                HStack {
                    Text("Auto-Collapse Delay")
                    Slider(value: $state.autoCollapseDelay, in: 0.15...1.5, step: 0.05)
                    Text(String(format: "%.2fs", state.autoCollapseDelay))
                        .font(.system(.body, design: .monospaced))
                        .frame(width: 60, alignment: .trailing)
                }

                Toggle("Launch Notty at Login", isOn: $launchAtLogin.value)
                    .onChange(of: launchAtLogin.value) { _, newValue in
                        state.toggleLaunchAtLogin(newValue)
                    }
            }

            Section("Productivity & Privacy") {
                Toggle("Auto-Stage Desktop Screenshots to Shelf", isOn: $state.autoStageScreenshots)
                Toggle("On-Device Vision OCR for Copied Images", isOn: $state.enableOCR)

                HStack {
                    Text("Window Snapping (Accessibility)")
                    Spacer()
                    if state.windowSnap.hasAccessibilityPermission {
                        Label("Granted", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Grant Access") {
                            state.windowSnap.requestAccessibilityPermission()
                        }
                    }
                }
            }

            Section("Shortcuts") {
                LabeledContent("Toggle Dynamic Island", value: "⌥ Space")
                LabeledContent("Command Palette", value: "⌘ ⇧ K")
            }
        }
        .formStyle(.grouped)
        .frame(width: 470, height: 460)
    }
}

import SwiftUI

struct PaletteAction: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    let run: () -> Void
}

struct CommandPaletteView: View {
    @ObservedObject var state: AppState
    @StateObject private var query = LocalBox("")
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "command")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(state.accentColor)
                TextField("Type a command, math expression (= 24*1.5), or search...", text: $query.value)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                    .focused($isFocused)
                    .onSubmit {
                        if let mathResult = evaluateMath(query.value) {
                            state.clipboard.copyText(mathResult)
                            state.showHUD(HUDBanner(icon: "equal.circle.fill", title: "Copied \(mathResult)", tint: .green))
                            state.isCommandPaletteOpen = false
                        } else if let first = filteredActions.first {
                            first.run()
                            state.isCommandPaletteOpen = false
                        }
                    }

                Button("Esc") {
                    state.isCommandPaletteOpen = false
                }
                .buttonStyle(NottyPillButtonStyle())
                .font(.system(size: 10, design: .monospaced))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            if let mathResult = evaluateMath(query.value) {
                HStack {
                    Image(systemName: "function")
                        .foregroundStyle(.green)
                    Text("= \(mathResult)")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                    Spacer()
                    Text("Press Return to copy")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .padding(12)
                .background(.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 5) {
                    ForEach(filteredActions) { action in
                        Button(action: {
                            action.run()
                            state.isCommandPaletteOpen = false
                        }) {
                            HStack(spacing: 10) {
                                Image(systemName: action.icon)
                                    .font(.system(size: 13))
                                    .foregroundStyle(action.tint)
                                    .frame(width: 22)
                                Text(action.title)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text(action.subtitle)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.45))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .onAppear {
            isFocused = true
        }
    }

    private var allActions: [PaletteAction] {
        var list: [PaletteAction] = [
            PaletteAction(title: "Play / Pause Media", subtitle: "Now Playing", icon: "playpause.fill", tint: .pink) {
                state.media.togglePlayPause()
            },
            PaletteAction(title: "Toggle Keep Awake", subtitle: "Caffeine", icon: "cup.and.saucer.fill", tint: .orange) {
                state.system.toggleKeepAwake()
            },
            PaletteAction(title: "Start 25m Focus Timer", subtitle: "Pomodoro", icon: "timer", tint: .orange) {
                state.focus.selectPhase(.focus)
                state.focus.start()
                state.activeTab = .focus
            },
            PaletteAction(title: "Capture Screenshot to Shelf", subtitle: "Shelf", icon: "camera.viewfinder", tint: .cyan) {
                state.shelf.captureScreenshotToShelf()
            },
            PaletteAction(title: "Sample Screen Color", subtitle: "Eyedropper", icon: "eyedropper.halffull", tint: .pink) {
                state.windowSnap.pickScreenColor()
            },
            PaletteAction(title: "Snap Window Left Half", subtitle: "Window", icon: "rectangle.lefthalf.filled", tint: .blue) {
                state.windowSnap.snapFrontmostWindow(.leftHalf)
            },
            PaletteAction(title: "Snap Window Right Half", subtitle: "Window", icon: "rectangle.righthalf.filled", tint: .blue) {
                state.windowSnap.snapFrontmostWindow(.rightHalf)
            },
            PaletteAction(title: "Maximize Front Window", subtitle: "Window", icon: "arrow.up.left.and.arrow.down.right", tint: .blue) {
                state.windowSnap.snapFrontmostWindow(.maximize)
            },
            PaletteAction(title: "Keyboard Cleaning Lock", subtitle: "Lock Keys", icon: "keyboard.badge.ellipsis", tint: .orange) {
                state.isKeyboardLocked = true
            },
            PaletteAction(title: "Open Notch Terminal", subtitle: "zsh", icon: "terminal.fill", tint: .green) {
                state.activeTab = .terminal
            },
            PaletteAction(title: "Open Clipboard History", subtitle: "OCR Search", icon: "doc.on.clipboard.fill", tint: .purple) {
                state.activeTab = .clipboard
            }
        ]

        // Include top 5 clipboard items
        for item in state.clipboard.items.prefix(5) {
            list.append(PaletteAction(
                title: item.displayTitle,
                subtitle: "Copy Clip",
                icon: "doc.on.doc",
                tint: .white.opacity(0.75)
            ) {
                state.clipboard.copyToPasteboard(item)
                state.showHUD(HUDBanner(icon: "checkmark.circle.fill", title: "Copied", tint: .green))
            })
        }
        return list
    }

    private var filteredActions: [PaletteAction] {
        let trimmed = query.value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return allActions }
        return allActions.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed) ||
            $0.subtitle.localizedCaseInsensitiveContains(trimmed)
        }
    }

    private func evaluateMath(_ input: String) -> String? {
        var exprStr = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if exprStr.hasPrefix("=") {
            exprStr = String(exprStr.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !exprStr.isEmpty,
              exprStr.range(of: "^[0-9+\\-*/().\\s]+$", options: .regularExpression) != nil,
              exprStr.contains(where: { "+-*/".contains($0) }) else {
            return nil
        }
        let expr = NSExpression(format: exprStr)
        if let result = expr.expressionValue(with: nil, context: nil) as? NSNumber {
            let val = result.doubleValue
            if val.truncatingRemainder(dividingBy: 1) == 0 {
                return String(Int(val))
            }
            return String(format: "%.4g", val)
        }
        return nil
    }
}

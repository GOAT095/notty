import SwiftUI

struct TerminalTabView: View {
    @ObservedObject var terminal: TerminalService
    @ObservedObject var state: AppState

    @StateObject private var commandInput = LocalBox("")
    @StateObject private var mode = LocalBox(0) // 0 = Terminal, 1 = Scratchpad

    var body: some View {
        VStack(spacing: 8) {
            // Mode Switcher & Quick Chips
            HStack(spacing: 8) {
                Picker("", selection: $mode.value) {
                    Text("Terminal").tag(0)
                    Text("Scratchpad").tag(1)
                }
                .pickerStyle(.segmented)
                .frame(width: 170)

                if mode.value == 0 {
                    Text(shortPath(terminal.currentDirectory))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.cyan)
                        .lineLimit(1)

                    Spacer()

                    ForEach(["git status", "ls -la", "docker ps"], id: \.self) { preset in
                        Button(preset) {
                            terminal.run(preset)
                        }
                        .buttonStyle(NottyPillButtonStyle(tint: .white.opacity(0.08)))
                        .font(.system(size: 10, design: .monospaced))
                    }
                } else {
                    Spacer()
                    Button("Copy All") {
                        state.clipboard.copyText(state.scratchpadText)
                        state.showHUD(HUDBanner(icon: "doc.on.doc", title: "Notes Copied", tint: .green))
                    }
                    .buttonStyle(NottyPillButtonStyle())
                    .font(.system(size: 10.5))
                }
            }

            if mode.value == 0 {
                // Terminal Output
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: 6) {
                            if terminal.entries.isEmpty {
                                Text("Run any zsh command directly from your notch. Type `clear` to reset.")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.4))
                                    .padding(6)
                            } else {
                                ForEach(terminal.entries) { entry in
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 4) {
                                            Text(entry.directory)
                                                .foregroundStyle(.cyan)
                                            Text("$ \(entry.command)")
                                                .foregroundStyle(.white)
                                                .fontWeight(.semibold)
                                        }
                                        .font(.system(size: 11, design: .monospaced))

                                        Text(entry.output)
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(entry.isError ? .red.opacity(0.9) : .white.opacity(0.75))
                                            .textSelection(.enabled)
                                    }
                                    .id(entry.id)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(8)
                    .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.08), lineWidth: 1))
                    .onChange(of: terminal.entries.count) { _, _ in
                        if let last = terminal.entries.last {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }

                // Command Input
                HStack(spacing: 8) {
                    Text("❯")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.green)

                    TextField("Enter command...", text: $commandInput.value)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.white)
                        .onSubmit {
                            let cmd = commandInput.value
                            commandInput.value = ""
                            terminal.run(cmd)
                        }

                    if terminal.isRunning {
                        ProgressView()
                            .scaleEffect(0.55)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            } else {
                TextEditor(text: $state.scratchpadText)
                    .font(.system(size: 12.5))
                    .scrollContentBackground(.hidden)
                    .foregroundStyle(.white)
                    .padding(8)
                    .background(.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.08), lineWidth: 1))
            }
        }
    }

    private func shortPath(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path == home { return "~" }
        if path.hasPrefix(home) { return "~" + path.dropFirst(home.count) }
        return path
    }
}

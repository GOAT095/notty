import SwiftUI

struct TerminalEntry: Identifiable, Equatable {
    let id = UUID()
    let command: String
    let output: String
    let isError: Bool
    let directory: String
}

@MainActor
final class TerminalService: ObservableObject {
    @Published var entries: [TerminalEntry] = []
    @Published var currentDirectory: String = FileManager.default.homeDirectoryForCurrentUser.path
    @Published var isRunning: Bool = false
    @Published var commandHistory: [String] = []

    func run(_ rawCommand: String) {
        let trimmed = rawCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if trimmed == "clear" {
            entries.removeAll()
            return
        }

        if commandHistory.last != trimmed {
            commandHistory.append(trimmed)
        }

        // Handle `cd` locally so working directory persists across commands
        if trimmed == "cd" || trimmed.hasPrefix("cd ") {
            let targetRaw = trimmed == "cd" ? "~" : String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            let expanded = (targetRaw as NSString).expandingTildeInPath
            let resolvedURL: URL
            if expanded.hasPrefix("/") {
                resolvedURL = URL(fileURLWithPath: expanded)
            } else {
                resolvedURL = URL(fileURLWithPath: currentDirectory).appendingPathComponent(expanded)
            }
            let standardized = resolvedURL.standardized.path
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: standardized, isDirectory: &isDir), isDir.boolValue {
                currentDirectory = standardized
                entries.append(TerminalEntry(command: trimmed, output: standardized, isError: false, directory: shortDir(standardized)))
            } else {
                entries.append(TerminalEntry(command: trimmed, output: "cd: no such directory: \(targetRaw)", isError: true, directory: shortDir(currentDirectory)))
            }
            return
        }

        let workDir = currentDirectory
        let dirLabel = shortDir(workDir)
        isRunning = true

        Task.detached { [weak self] in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/zsh")
            process.arguments = ["-l", "-c", trimmed]
            process.currentDirectoryURL = URL(fileURLWithPath: workDir)

            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe

            do {
                try process.run()
                process.waitUntilExit()
                let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                let outStr = String(data: outData, encoding: .utf8) ?? ""
                let errStr = String(data: errData, encoding: .utf8) ?? ""
                let combined = [outStr, errStr]
                    .map { $0.trimmingCharacters(in: .newlines) }
                    .filter { !$0.isEmpty }
                    .joined(separator: "\n")

                let entry = TerminalEntry(
                    command: trimmed,
                    output: combined.isEmpty ? "(done, exit \(process.terminationStatus))" : combined,
                    isError: process.terminationStatus != 0,
                    directory: dirLabel
                )
                await MainActor.run {
                    self?.entries.append(entry)
                    if (self?.entries.count ?? 0) > 40 {
                        self?.entries.removeFirst()
                    }
                    self?.isRunning = false
                }
            } catch {
                await MainActor.run {
                    self?.entries.append(TerminalEntry(command: trimmed, output: error.localizedDescription, isError: true, directory: dirLabel))
                    self?.isRunning = false
                }
            }
        }
    }

    private func shortDir(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path == home { return "~" }
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return URL(fileURLWithPath: path).lastPathComponent
    }
}

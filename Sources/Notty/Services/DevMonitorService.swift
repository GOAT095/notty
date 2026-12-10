import SwiftUI

struct DevPortInfo: Identifiable, Equatable {
    let id = UUID()
    let process: String
    let port: String
    let address: String
}

struct AIToolStatus: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let detected: Bool
    let detail: String
    let icon: String
}

@MainActor
final class DevMonitorService: ObservableObject {
    @Published var listeningPorts: [DevPortInfo] = []
    @Published var aiTools: [AIToolStatus] = []
    @Published var isScanning: Bool = false

    func refresh() {
        guard !isScanning else { return }
        isScanning = true

        Task.detached(priority: .utility) { [weak self] in
            let ports = Self.scanListeningPorts()
            let tools = Self.scanLocalAITools()
            await MainActor.run {
                self?.listeningPorts = ports
                self?.aiTools = tools
                self?.isScanning = false
            }
        }
    }

    nonisolated private static func scanListeningPorts() -> [DevPortInfo] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-iTCP", "-sTCP:LISTEN", "-n", "-P"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let text = String(data: data, encoding: .utf8) else { return [] }

            var results: [DevPortInfo] = []
            var seenPorts: Set<String> = []
            for line in text.split(separator: "\n").dropFirst() {
                let cols = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
                guard cols.count >= 9 else { continue }
                let procName = String(cols[0])
                let nameCol = String(cols[cols.count - 2] == "(LISTEN)" ? cols[cols.count - 3] : cols[cols.count - 1])
                let cleaned = nameCol.replacingOccurrences(of: "(LISTEN)", with: "").trimmingCharacters(in: .whitespaces)
                if let colonIdx = cleaned.lastIndex(of: ":") {
                    let port = String(cleaned[cleaned.index(after: colonIdx)...])
                    let key = "\(procName):\(port)"
                    if !seenPorts.contains(key) {
                        seenPorts.insert(key)
                        results.append(DevPortInfo(process: procName, port: port, address: cleaned))
                    }
                }
            }
            return Array(results.prefix(12))
        } catch {
            return []
        }
    }

    nonisolated private static func scanLocalAITools() -> [AIToolStatus] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let fm = FileManager.default

        let checks: [(name: String, path: String, icon: String)] = [
            ("Claude Code", ".claude", "sparkles"),
            ("Codex CLI", ".codex", "chevron.left.forwardslash.chevron.right"),
            ("Cursor", ".cursor", "cursorarrow.rays"),
            ("Ollama", ".ollama/models", "cpu")
        ]

        return checks.map { item in
            let url = home.appendingPathComponent(item.path)
            var isDir: ObjCBool = false
            let exists = fm.fileExists(atPath: url.path, isDirectory: &isDir)
            var detail = "Not detected"
            if exists {
                if let contents = try? fm.contentsOfDirectory(atPath: url.path) {
                    detail = "\(contents.count) local items"
                } else {
                    detail = "Active"
                }
            }
            return AIToolStatus(name: item.name, detected: exists, detail: detail, icon: item.icon)
        }
    }
}

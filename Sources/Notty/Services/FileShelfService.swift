import SwiftUI
import AppKit
import QuickLookUI

struct ShelfFileItem: Identifiable, Equatable {
    let id: UUID
    let url: URL
    let name: String
    let sizeString: String
    let dateAdded: Date
    let isScreenshot: Bool

    var icon: NSImage {
        NSWorkspace.shared.icon(forFile: url.path)
    }
}

@MainActor
final class FileShelfService: NSObject, ObservableObject {
    @Published var items: [ShelfFileItem] = []

    private var desktopWatcher: DispatchSourceFileSystemObject?
    private var watchedDirectoryFD: Int32 = -1
    private var knownDesktopFiles: Set<String> = []
    private var screenshotFolder: URL

    override init() {
        let customLoc = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location")
        if let customLoc, !customLoc.isEmpty {
            let expanded = (customLoc as NSString).expandingTildeInPath
            self.screenshotFolder = URL(fileURLWithPath: expanded, isDirectory: true)
        } else {
            self.screenshotFolder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true)
        }
        super.init()
        startWatchingScreenshots()
    }

    deinit {
        desktopWatcher?.cancel()
    }

    func addFiles(_ urls: [URL], isScreenshot: Bool = false) {
        for url in urls {
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            if items.contains(where: { $0.url == url }) { continue }

            let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
            let bytes = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            let formatted = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)

            let item = ShelfFileItem(
                id: UUID(),
                url: url,
                name: url.lastPathComponent,
                sizeString: formatted,
                dateAdded: Date(),
                isScreenshot: isScreenshot
            )
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                items.insert(item, at: 0)
            }
        }
    }

    func removeItem(_ item: ShelfFileItem) {
        withAnimation(.easeOut(duration: 0.2)) {
            items.removeAll { $0.id == item.id }
        }
    }

    func clearAll() {
        withAnimation(.easeOut(duration: 0.2)) {
            items.removeAll()
        }
    }

    func revealInFinder(_ item: ShelfFileItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    func copyPath(_ item: ShelfFileItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(item.url.path, forType: .string)
    }

    func quickLook(_ item: ShelfFileItem) {
        NSWorkspace.shared.open(item.url)
    }

    func pickFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        if panel.runModal() == .OK {
            addFiles(panel.urls)
        }
    }

    func captureScreenshotToShelf() {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let filename = "Notty_Capture_\(formatter.string(from: Date())).png"
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent(filename)

        Task.detached { [weak self] in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = ["-i", "-c", dest.path]
            try? process.run()
            process.waitUntilExit()

            if FileManager.default.fileExists(atPath: dest.path) {
                await MainActor.run {
                    self?.addFiles([dest], isScreenshot: true)
                    AppState.shared.expand(to: .shelf)
                    AppState.shared.showHUD(HUDBanner(icon: "camera.viewfinder", title: "Screenshot Staged", tint: .cyan))
                }
            }
        }
    }

    private func startWatchingScreenshots() {
        let path = screenshotFolder.path
        if let existing = try? FileManager.default.contentsOfDirectory(atPath: path) {
            knownDesktopFiles = Set(existing)
        }

        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return }
        watchedDirectoryFD = fd

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: .write,
            queue: DispatchQueue.global(qos: .utility)
        )

        source.setEventHandler { [weak self] in
            Task { @MainActor in
                self?.checkForNewScreenshots()
            }
        }

        source.setCancelHandler {
            close(fd)
        }

        desktopWatcher = source
        source.resume()
    }

    private func checkForNewScreenshots() {
        guard AppState.shared.autoStageScreenshots else { return }
        guard let current = try? FileManager.default.contentsOfDirectory(atPath: screenshotFolder.path) else { return }
        let currentSet = Set(current)
        let added = currentSet.subtracting(knownDesktopFiles)
        knownDesktopFiles = currentSet

        for file in added {
            let lower = file.lowercased()
            let isShot = (lower.hasPrefix("screenshot") || lower.hasPrefix("capture") || lower.hasPrefix("screen shot"))
                && (lower.hasSuffix(".png") || lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg"))
            if isShot {
                let url = screenshotFolder.appendingPathComponent(file)
                // Small delay to ensure macOS finishes flushing screenshot to disk
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                    self?.addFiles([url], isScreenshot: true)
                    AppState.shared.showHUD(HUDBanner(icon: "photo.badge.plus", title: "Screenshot Staged", tint: .cyan))
                }
            }
        }
    }
}

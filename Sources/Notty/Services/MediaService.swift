import SwiftUI
import AppKit

enum MediaPlayerApp: String {
    case music = "Music"
    case spotify = "Spotify"
    case none = "None"
}

@MainActor
final class MediaService: ObservableObject {
    @Published var isPlaying: Bool = false
    @Published var trackTitle: String = "Not Playing"
    @Published var artistName: String = "Open Music or Spotify"
    @Published var albumName: String = ""
    @Published var duration: Double = 0
    @Published var position: Double = 0
    @Published var artwork: NSImage?
    @Published var dominantColor: Color = .accentColor
    @Published var activePlayer: MediaPlayerApp = .none
    @Published var visualizerLevels: [CGFloat] = Array(repeating: 0.2, count: 14)

    private var pollTimer: Timer?
    private var vizTimer: Timer?
    private var lastArtworkTrackKey: String = ""

    init() {
        setupNotifications()
        startPolling()
    }

    private func setupNotifications() {
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(
            forName: NSNotification.Name("com.apple.Music.playerInfo"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshNowPlaying() }
        }
        dnc.addObserver(
            forName: NSNotification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshNowPlaying() }
        }
    }

    private func startPolling() {
        refreshNowPlaying()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshNowPlaying()
            }
        }
        vizTimer = Timer.scheduledTimer(withTimeInterval: 0.14, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.isPlaying {
                    self.position = min(self.duration, self.position + 0.14)
                    self.visualizerLevels = (0..<14).map { idx in
                        let centerBias = 1.0 - abs(CGFloat(idx) - 6.5) / 8.0
                        return CGFloat.random(in: 0.18...0.95) * (0.55 + 0.45 * centerBias)
                    }
                } else {
                    self.visualizerLevels = Array(repeating: 0.15, count: 14)
                }
            }
        }
    }

    func refreshNowPlaying() {
        let running = NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier }
        let spotifyRunning = running.contains("com.spotify.client")
        let musicRunning = running.contains("com.apple.Music")

        if spotifyRunning, fetchSpotify() {
            return
        }
        if musicRunning, fetchAppleMusic() {
            return
        }

        if activePlayer != .none {
            activePlayer = .none
            isPlaying = false
            trackTitle = "Not Playing"
            artistName = "Open Music or Spotify"
            albumName = ""
            duration = 0
            position = 0
            artwork = nil
            dominantColor = .blue
        }
    }

    @discardableResult
    private func fetchSpotify() -> Bool {
        let script = """
        tell application "Spotify"
            if player state is stopped then return "STOPPED"
            set pState to (player state as string)
            set tName to name of current track
            set tArtist to artist of current track
            set tAlbum to album of current track
            set tDur to (duration of current track) / 1000
            set tPos to player position
            set tArt to artwork url of current track
            return pState & "|||" & tName & "|||" & tArtist & "|||" & tAlbum & "|||" & tDur & "|||" & tPos & "|||" & tArt
        end tell
        """
        guard let output = runAppleScript(script), output != "STOPPED" else { return false }
        let parts = output.components(separatedBy: "|||")
        guard parts.count >= 6 else { return false }

        activePlayer = .spotify
        isPlaying = parts[0].lowercased() == "playing"
        trackTitle = parts[1]
        artistName = parts[2]
        albumName = parts[3]
        duration = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0
        position = Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? 0

        let key = "spotify:\(trackTitle):\(artistName)"
        if parts.count >= 7, key != lastArtworkTrackKey, let url = URL(string: parts[6]) {
            lastArtworkTrackKey = key
            Task.detached { [weak self] in
                if let data = try? Data(contentsOf: url), let img = NSImage(data: data) {
                    let color = Self.extractDominantColor(from: img)
                    await MainActor.run {
                        self?.artwork = img
                        self?.dominantColor = color
                    }
                }
            }
        }
        return true
    }

    @discardableResult
    private func fetchAppleMusic() -> Bool {
        let script = """
        tell application "Music"
            if player state is stopped then return "STOPPED"
            set pState to (player state as string)
            set tName to name of current track
            set tArtist to artist of current track
            set tAlbum to album of current track
            set tDur to duration of current track
            set tPos to player position
            return pState & "|||" & tName & "|||" & tArtist & "|||" & tAlbum & "|||" & tDur & "|||" & tPos
        end tell
        """
        guard let output = runAppleScript(script), output != "STOPPED" else { return false }
        let parts = output.components(separatedBy: "|||")
        guard parts.count >= 6 else { return false }

        activePlayer = .music
        isPlaying = parts[0].lowercased() == "playing"
        trackTitle = parts[1]
        artistName = parts[2]
        albumName = parts[3]
        duration = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0
        position = Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? 0

        let key = "music:\(trackTitle):\(artistName)"
        if key != lastArtworkTrackKey {
            lastArtworkTrackKey = key
            fetchAppleMusicArtwork()
        }
        return true
    }

    private func fetchAppleMusicArtwork() {
        Task.detached { [weak self] in
            let script = """
            tell application "Music"
                if (count of artworks of current track) > 0 then
                    return raw data of artwork 1 of current track
                end if
            end tell
            """
            var error: NSDictionary?
            if let appleScript = NSAppleScript(source: script) {
                let result = appleScript.executeAndReturnError(&error)
                let data = result.data
                if !data.isEmpty, let img = NSImage(data: data) {
                    let color = Self.extractDominantColor(from: img)
                    await MainActor.run {
                        self?.artwork = img
                        self?.dominantColor = color
                    }
                    return
                }
            }
            await MainActor.run {
                self?.artwork = nil
                self?.dominantColor = .pink
            }
        }
    }

    // MARK: - Controls
    func togglePlayPause() {
        switch activePlayer {
        case .spotify:
            _ = runAppleScript("tell application \"Spotify\" to playpause")
        case .music:
            _ = runAppleScript("tell application \"Music\" to playpause")
        case .none:
            launchPreferredPlayer()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.refreshNowPlaying() }
    }

    func nextTrack() {
        switch activePlayer {
        case .spotify: _ = runAppleScript("tell application \"Spotify\" to next track")
        case .music: _ = runAppleScript("tell application \"Music\" to next track")
        case .none: break
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.refreshNowPlaying() }
    }

    func previousTrack() {
        switch activePlayer {
        case .spotify: _ = runAppleScript("tell application \"Spotify\" to previous track")
        case .music: _ = runAppleScript("tell application \"Music\" to previous track")
        case .none: break
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.refreshNowPlaying() }
    }

    func seek(to seconds: Double) {
        position = seconds
        switch activePlayer {
        case .spotify: _ = runAppleScript("tell application \"Spotify\" to set player position to \(seconds)")
        case .music: _ = runAppleScript("tell application \"Music\" to set player position to \(seconds)")
        case .none: break
        }
    }

    func launchPreferredPlayer() {
        if let spotifyURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") {
            NSWorkspace.shared.openApplication(at: spotifyURL, configuration: .init())
        } else if let musicURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") {
            NSWorkspace.shared.openApplication(at: musicURL, configuration: .init())
        }
    }

    private func runAppleScript(_ source: String) -> String? {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let descriptor = script.executeAndReturnError(&error)
        if error != nil { return nil }
        return descriptor.stringValue
    }

    nonisolated private static func extractDominantColor(from image: NSImage) -> Color {
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else { return .blue }
        let w = bitmap.pixelsWide
        let h = bitmap.pixelsHigh
        guard w > 0, h > 0 else { return .blue }

        var rTotal: CGFloat = 0
        var gTotal: CGFloat = 0
        var bTotal: CGFloat = 0
        var count: CGFloat = 0

        let stepX = max(1, w / 8)
        let stepY = max(1, h / 8)
        for x in stride(from: 0, to: w, by: stepX) {
            for y in stride(from: 0, to: h, by: stepY) {
                if let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) {
                    if c.brightnessComponent > 0.2 && c.saturationComponent > 0.2 {
                        rTotal += c.redComponent
                        gTotal += c.greenComponent
                        bTotal += c.blueComponent
                        count += 1
                    }
                }
            }
        }
        guard count > 0 else { return .blue }
        return Color(red: rTotal / count, green: gTotal / count, blue: bTotal / count)
    }
}

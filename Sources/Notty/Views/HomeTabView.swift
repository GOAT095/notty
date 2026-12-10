import SwiftUI

struct HomeTabView: View {
    @ObservedObject var state: AppState
    @ObservedObject var media: MediaService
    @ObservedObject var system: SystemMonitorService
    @ObservedObject var focus: FocusTimerService

    var body: some View {
        HStack(spacing: 14) {
            // Left: Now Playing Card
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ZStack {
                        if let art = media.artwork {
                            Image(nsImage: art)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } else {
                            LinearGradient(
                                colors: [media.dominantColor.opacity(0.75), Color.black.opacity(0.9)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            Image(systemName: "music.note")
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                    }
                    .frame(width: 66, height: 66)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(.white.opacity(0.14), lineWidth: 1)
                    )
                    .shadow(color: media.dominantColor.opacity(media.isPlaying ? 0.45 : 0.1), radius: 10, y: 4)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(media.activePlayer == .none ? "Media" : media.activePlayer.rawValue)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(media.dominantColor)
                                .textCase(.uppercase)
                            Spacer()
                            EqualizerView(levels: media.visualizerLevels, color: media.dominantColor, isPlaying: media.isPlaying)
                        }

                        Text(media.trackTitle)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Text(media.artistName)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                }

                // Scrubber
                VStack(spacing: 4) {
                    GeometryReader { geo in
                        let progress = media.duration > 0 ? min(max(media.position / media.duration, 0), 1) : 0
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(.white.opacity(0.14))
                                .frame(height: 4)
                            Capsule()
                                .fill(media.dominantColor)
                                .frame(width: max(4, geo.size.width * progress), height: 4)
                        }
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onEnded { value in
                                    guard media.duration > 0 else { return }
                                    let pct = min(max(value.location.x / geo.size.width, 0), 1)
                                    media.seek(to: pct * media.duration)
                                }
                        )
                    }
                    .frame(height: 10)

                    HStack {
                        Text(formatTime(media.position))
                        Spacer()
                        Text(formatTime(media.duration))
                    }
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.45))
                }

                // Transport Controls
                HStack(spacing: 22) {
                    Spacer()
                    Button(action: { media.previousTrack() }) {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .buttonStyle(.plain)

                    Button(action: { media.togglePlayPause() }) {
                        Image(systemName: media.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)

                    Button(action: { media.nextTrack() }) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .liquidGlassCard(cornerRadius: 16, tint: media.isPlaying ? media.dominantColor : .white, opacity: media.isPlaying ? 0.08 : 0.04)

            // Right: Quick Controls & Live Status
            VStack(spacing: 8) {
                // Volume Slider
                HStack(spacing: 8) {
                    Button(action: { system.toggleMute() }) {
                        Image(systemName: system.isMuted || system.volumeLevel == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(system.isMuted ? .red : .white.opacity(0.85))
                            .frame(width: 18)
                    }
                    .buttonStyle(.plain)

                    Slider(
                        value: Binding(
                            get: { system.volumeLevel },
                            set: { system.setVolume($0) }
                        ),
                        in: 0...1
                    )
                    .tint(state.accentColor)
                    .controlSize(.mini)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                // 2x2 Quick Action Grid
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    QuickTileButton(
                        icon: system.isKeepAwakeActive ? "cup.and.saucer.fill" : "cup.and.saucer",
                        title: system.isKeepAwakeActive ? "Awake On" : "Keep Awake",
                        isActive: system.isKeepAwakeActive,
                        tint: .orange
                    ) {
                        system.toggleKeepAwake()
                    }

                    QuickTileButton(
                        icon: focus.isRunning ? "timer.circle.fill" : "timer",
                        title: focus.isRunning ? focus.formattedRemaining : "Focus 25m",
                        isActive: focus.isRunning,
                        tint: focus.phase.color
                    ) {
                        if focus.isRunning {
                            state.activeTab = .focus
                        } else {
                            focus.start()
                        }
                    }

                    QuickTileButton(
                        icon: "camera.viewfinder",
                        title: "Capture",
                        isActive: false,
                        tint: .cyan
                    ) {
                        state.shelf.captureScreenshotToShelf()
                    }

                    QuickTileButton(
                        icon: "eyedropper.halffull",
                        title: "Color Pick",
                        isActive: false,
                        tint: .pink
                    ) {
                        state.windowSnap.pickScreenColor()
                    }
                }

                // Live System Footer Strip
                HStack(spacing: 10) {
                    Label("\(Int(system.cpuUsage * 100))%", systemImage: "cpu")
                    Spacer()
                    Label(String(format: "%.1fG", system.memoryUsedGB), systemImage: "memorychip")
                    if system.hasBattery {
                        Spacer()
                        Label("\(system.batteryLevel)%", systemImage: system.isCharging ? "battery.100.bolt" : "battery.75")
                            .foregroundStyle(system.batteryLevel < 20 && !system.isCharging ? .red : .white.opacity(0.7))
                    }
                }
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .frame(width: 225)
        }
    }

    private func formatTime(_ secs: Double) -> String {
        guard secs.isFinite && secs > 0 else { return "0:00" }
        let total = Int(secs)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct QuickTileButton: View {
    let icon: String
    let title: String
    let isActive: Bool
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isActive ? tint : .white.opacity(0.85))
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(isActive ? .white : .white.opacity(0.75))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(
                (isActive ? tint.opacity(0.22) : Color.white.opacity(0.06)),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isActive ? tint.opacity(0.55) : .white.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

struct EqualizerView: View {
    let levels: [CGFloat]
    let color: Color
    let isPlaying: Bool

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<min(levels.count, 8), id: \.self) { idx in
                Capsule()
                    .fill(isPlaying ? color : .white.opacity(0.25))
                    .frame(width: 2.5, height: max(3, levels[idx] * 14))
                    .animation(.easeOut(duration: 0.14), value: levels[idx])
            }
        }
        .frame(height: 15)
    }
}

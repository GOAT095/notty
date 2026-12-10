import SwiftUI

struct FocusTabView: View {
    @ObservedObject var focus: FocusTimerService
    @ObservedObject var system: SystemMonitorService

    var body: some View {
        HStack(spacing: 16) {
            // Left: Circular Timer
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.1), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: focus.progress)
                    .stroke(
                        focus.phase.color,
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.4), value: focus.progress)

                VStack(spacing: 2) {
                    Text(focus.phase.rawValue)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(focus.phase.color)
                        .textCase(.uppercase)
                    Text(focus.formattedRemaining)
                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                    Text("\(focus.completedSessionsToday) done today")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            .frame(width: 148, height: 148)
            .padding(.leading, 8)

            // Right: Controls & Keep Awake
            VStack(alignment: .leading, spacing: 10) {
                // Phase Picker
                HStack(spacing: 6) {
                    ForEach(FocusPhase.allCases, id: \.self) { p in
                        Button(action: { focus.selectPhase(p) }) {
                            Text(p.rawValue)
                                .font(.system(size: 11, weight: focus.phase == p ? .semibold : .medium))
                                .foregroundStyle(focus.phase == p ? .black : .white.opacity(0.8))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(focus.phase == p ? p.color : .white.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Quick Duration Presets
                HStack(spacing: 6) {
                    Text("Presets:")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.5))
                    ForEach([10, 25, 45, 60], id: \.self) { mins in
                        Button("\(mins)m") {
                            focus.setCustomMinutes(mins)
                        }
                        .buttonStyle(NottyPillButtonStyle(tint: .white.opacity(0.08)))
                        .font(.system(size: 10.5, design: .monospaced))
                    }
                }

                // Start / Pause / Reset
                HStack(spacing: 10) {
                    Button(action: { focus.toggleStartPause() }) {
                        Label(focus.isRunning ? "Pause" : "Start Focus", systemImage: focus.isRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 7)
                            .background(focus.phase.color, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button(action: { focus.reset() }) {
                        Label("Reset", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(NottyPillButtonStyle())
                }

                Divider().overlay(.white.opacity(0.1))

                // Keep Awake / Caffeine Bar
                HStack(spacing: 8) {
                    Image(systemName: system.isKeepAwakeActive ? "cup.and.saucer.fill" : "cup.and.saucer")
                        .foregroundStyle(system.isKeepAwakeActive ? .orange : .white.opacity(0.6))
                    Text("Keep Awake")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white)
                    Spacer()

                    if system.isKeepAwakeActive {
                        Button("Turn Off") { system.disableKeepAwake() }
                            .buttonStyle(NottyPillButtonStyle(tint: .orange.opacity(0.3)))
                            .font(.system(size: 10.5, weight: .semibold))
                    } else {
                        Button("15m") { system.enableKeepAwake(minutes: 15) }
                            .buttonStyle(NottyPillButtonStyle())
                            .font(.system(size: 10.5))
                        Button("1h") { system.enableKeepAwake(minutes: 60) }
                            .buttonStyle(NottyPillButtonStyle())
                            .font(.system(size: 10.5))
                        Button("∞") { system.enableKeepAwake(minutes: nil) }
                            .buttonStyle(NottyPillButtonStyle())
                            .font(.system(size: 11))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

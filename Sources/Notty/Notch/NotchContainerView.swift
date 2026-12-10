import SwiftUI
import UniformTypeIdentifiers

struct NotchContainerView: View {
    @ObservedObject var state: AppState
    @ObservedObject var media: MediaService
    @ObservedObject var focus: FocusTimerService
    @ObservedObject var system: SystemMonitorService
    @ObservedObject var shelf: FileShelfService

    let notchWidth: CGFloat
    let notchHeight: CGFloat
    let isFloating: Bool
    let expandedSize: CGSize
    let openSettingsAction: () -> Void

    @StateObject private var isDropTargeted = LocalBox(false)

    private var collapsedWidth: CGFloat {
        if state.hudBanner != nil {
            return max(notchWidth + 130, 310)
        }
        let hasLeft = media.isPlaying
        let hasRight = focus.isRunning || system.isKeepAwakeActive || !shelf.items.isEmpty
        if hasLeft || hasRight {
            return max(notchWidth + (hasLeft ? 54 : 24) + (hasRight ? 74 : 24), 255)
        }
        return isFloating ? 196 : notchWidth
    }

    private var collapsedHeight: CGFloat {
        isFloating ? 32 : notchHeight
    }

    private var currentWidth: CGFloat {
        state.isExpanded ? expandedSize.width : collapsedWidth
    }

    private var currentHeight: CGFloat {
        state.isExpanded ? expandedSize.height : collapsedHeight
    }

    private var islandShape: NotchShape {
        NotchShape(
            topCornerRadius: state.isExpanded ? 16 : 10,
            bottomCornerRadius: state.isExpanded ? 24 : 14,
            isFloating: isFloating
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            // Single morphing Dynamic Island container
            ZStack(alignment: .top) {
                collapsedContent
                    .opacity(state.isExpanded ? 0 : 1)
                    .allowsHitTesting(!state.isExpanded)

                expandedContent
                    .frame(width: expandedSize.width, height: expandedSize.height, alignment: .top)
                    .scaleEffect(state.isExpanded ? 1 : 0.88, anchor: .top)
                    .opacity(state.isExpanded ? 1 : 0)
                    .allowsHitTesting(state.isExpanded)
            }
            .frame(width: currentWidth, height: currentHeight, alignment: .top)
            .background(Color.black)
            .clipShape(islandShape)
            .overlay(
                islandShape
                    .stroke(
                        LinearGradient(
                            colors: [
                                .white.opacity(state.isExpanded ? 0.22 : (isFloating ? 0.14 : 0.0)),
                                .white.opacity(state.isExpanded ? 0.06 : 0.0)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: .black.opacity(state.isExpanded ? 0.60 : (isFloating ? 0.30 : 0.0)),
                radius: state.isExpanded ? 28 : 8,
                y: state.isExpanded ? 14 : 4
            )
            .animation(.spring(response: 0.50, dampingFraction: 0.84), value: state.isExpanded)
            .animation(.spring(response: 0.40, dampingFraction: 0.86), value: collapsedWidth)
            .animation(.spring(response: 0.36, dampingFraction: 0.86), value: state.hudBanner)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, isFloating ? 8 : 0)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted.value) { providers in
            handleDrop(providers)
        }
        .onChange(of: isDropTargeted.value) { _, targeted in
            state.isDraggingOver = targeted
            if targeted && !state.isExpanded {
                state.expand(to: .shelf)
            }
        }
    }

    // MARK: - Collapsed Content
    private var collapsedContent: some View {
        Group {
            if let hud = state.hudBanner {
                HStack(spacing: 8) {
                    Image(systemName: hud.icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(hud.tint)

                    Text(hud.title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    if let val = hud.value {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.white.opacity(0.18))
                                Capsule().fill(hud.tint)
                                    .frame(width: max(4, geo.size.width * min(max(val, 0), 1)))
                            }
                        }
                        .frame(width: 64, height: 5)
                    } else if let sub = hud.subtitle {
                        Text(sub)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    // Left Ear
                    HStack(spacing: 5) {
                        if media.isPlaying {
                            if let art = media.artwork {
                                Image(nsImage: art)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 18, height: 18)
                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            } else {
                                Image(systemName: "music.note")
                                    .font(.system(size: 11))
                                    .foregroundStyle(media.dominantColor)
                            }
                        } else {
                            Circle()
                                .fill(state.accentColor.opacity(0.85))
                                .frame(width: 6, height: 6)
                        }
                    }
                    .frame(minWidth: 26, alignment: .leading)

                    Spacer()

                    if isFloating && !media.isPlaying && !focus.isRunning {
                        Text(Date(), style: .time)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.85))
                    }

                    Spacer()

                    // Right Ear
                    HStack(spacing: 6) {
                        if focus.isRunning {
                            Text(focus.formattedRemaining)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(focus.phase.color)
                        }
                        if system.isKeepAwakeActive {
                            Image(systemName: "cup.and.saucer.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.orange)
                        }
                        if media.isPlaying {
                            EqualizerView(levels: media.visualizerLevels, color: media.dominantColor, isPlaying: true)
                                .scaleEffect(0.75)
                        } else if !focus.isRunning && !system.isKeepAwakeActive {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.45))
                        }
                    }
                    .frame(minWidth: 26, alignment: .trailing)
                }
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            state.expand()
        }
    }

    // MARK: - Expanded Content
    private var expandedContent: some View {
        VStack(spacing: 10) {
            // Top Tab & Action Bar
            HStack(spacing: 6) {
                ForEach(NotchTab.allCases) { tab in
                    Button(action: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            state.isCommandPaletteOpen = false
                            state.activeTab = tab
                        }
                    }) {
                        HStack(spacing: 5) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 11))
                            Text(tab.rawValue)
                                .font(.system(size: 11, weight: state.activeTab == tab && !state.isCommandPaletteOpen ? .semibold : .medium))
                        }
                        .foregroundStyle(state.activeTab == tab && !state.isCommandPaletteOpen ? .black : .white.opacity(0.75))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            (state.activeTab == tab && !state.isCommandPaletteOpen ? Color.white : Color.white.opacity(0.07)),
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button(action: {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                        state.isCommandPaletteOpen.toggle()
                    }
                }) {
                    Image(systemName: "command")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(state.isCommandPaletteOpen ? .black : .white.opacity(0.8))
                        .frame(width: 24, height: 24)
                        .background(state.isCommandPaletteOpen ? Color.white : Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Command Palette (⌘⇧K)")

                Button(action: {
                    state.isPinnedOpen.toggle()
                }) {
                    Image(systemName: state.isPinnedOpen ? "pin.fill" : "pin")
                        .font(.system(size: 11))
                        .foregroundStyle(state.isPinnedOpen ? state.accentColor : .white.opacity(0.75))
                        .frame(width: 24, height: 24)
                        .background(.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Pin Island Open")

                Button(action: openSettingsAction) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 24, height: 24)
                        .background(.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Notty Settings")

                Button(action: {
                    state.isPinnedOpen = false
                    state.collapse(force: true)
                }) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 24, height: 24)
                        .background(.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, isFloating ? 12 : max(notchHeight - 2, 16))
            .padding(.horizontal, 18)

            // Main Content Area
            Group {
                if state.isCommandPaletteOpen {
                    CommandPaletteView(state: state)
                } else {
                    switch state.activeTab {
                    case .home:
                        HomeTabView(state: state, media: media, system: system, focus: focus)
                    case .shelf:
                        ShelfTabView(shelf: shelf, state: state)
                    case .clipboard:
                        ClipboardTabView(clipboard: state.clipboard, state: state)
                    case .focus:
                        FocusTabView(focus: focus, system: system)
                    case .terminal:
                        TerminalTabView(terminal: state.terminal, state: state)
                    case .utilities:
                        UtilitiesTabView(
                            state: state,
                            system: system,
                            windowSnap: state.windowSnap,
                            devMonitor: state.devMonitor
                        )
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                handled = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    var resolvedURL: URL?
                    if let data = item as? Data {
                        resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let url = item as? URL {
                        resolvedURL = url
                    }
                    if let url = resolvedURL {
                        Task { @MainActor in
                            shelf.addFiles([url])
                            state.expand(to: .shelf)
                        }
                    }
                }
            }
        }
        return handled
    }
}

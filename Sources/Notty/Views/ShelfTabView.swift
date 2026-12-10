import SwiftUI
import UniformTypeIdentifiers

struct ShelfTabView: View {
    @ObservedObject var shelf: FileShelfService
    @ObservedObject var state: AppState
    @StateObject private var isDropTargeted = LocalBox(false)

    var body: some View {
        VStack(spacing: 10) {
            // Header Controls
            HStack(spacing: 8) {
                Label("File Shelf", systemImage: "tray.and.arrow.down.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)

                if state.autoStageScreenshots {
                    Text("Auto-Screenshots")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.cyan)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.cyan.opacity(0.15), in: Capsule())
                }

                Spacer()

                Button(action: { shelf.captureScreenshotToShelf() }) {
                    Label("Capture", systemImage: "camera.viewfinder")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(NottyPillButtonStyle())

                Button(action: { shelf.pickFiles() }) {
                    Label("Add", systemImage: "plus")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(NottyPillButtonStyle())

                if !shelf.items.isEmpty {
                    Button(action: { shelf.clearAll() }) {
                        Text("Clear")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(NottyPillButtonStyle(tint: .red.opacity(0.25)))
                }
            }

            if shelf.items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "arrow.down.doc.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(isDropTargeted.value ? state.accentColor : .white.opacity(0.35))
                    Text("Drop files or screenshots here")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                    Text("Drag any item back out to Slack, Mail, Finder, or any app.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            isDropTargeted.value ? state.accentColor : .white.opacity(0.15),
                            style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                        )
                        .background(
                            (isDropTargeted.value ? state.accentColor.opacity(0.12) : .white.opacity(0.03))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        )
                )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(shelf.items) { item in
                            ShelfFileCard(item: item, shelf: shelf)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: .infinity)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted.value) { providers in
            handleDrop(providers)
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
                        }
                    }
                }
            }
        }
        return handled
    }
}

struct ShelfFileCard: View {
    let item: ShelfFileItem
    @ObservedObject var shelf: FileShelfService
    @StateObject private var isHovering = LocalBox(false)

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Image(nsImage: item.icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 48, height: 48)
                    .padding(.top, 4)

                if isHovering.value {
                    Button(action: { shelf.removeItem(item) }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(.white.opacity(0.85), .black.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                    .offset(x: 6, y: -4)
                }
            }

            Text(item.name)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 96)

            Text(item.sizeString)
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundStyle(.white.opacity(0.5))

            HStack(spacing: 8) {
                Button(action: { shelf.quickLook(item) }) {
                    Image(systemName: "eye")
                }
                Button(action: {
                    shelf.copyPath(item)
                    AppState.shared.showHUD(HUDBanner(icon: "doc.on.doc", title: "Path Copied", tint: .blue))
                }) {
                    Image(systemName: "link")
                }
                Button(action: { shelf.revealInFinder(item) }) {
                    Image(systemName: "folder")
                }
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.white.opacity(0.75))
            .buttonStyle(.plain)
        }
        .padding(10)
        .frame(width: 116, height: 152)
        .background(.white.opacity(isHovering.value ? 0.11 : 0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(.white.opacity(isHovering.value ? 0.22 : 0.09), lineWidth: 1)
        )
        .onHover { isHovering.value = $0 }
        .onDrag {
            NSItemProvider(object: item.url as NSURL)
        }
    }
}

struct NottyPillButtonStyle: ButtonStyle {
    var tint: Color = .white.opacity(0.12)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(tint.opacity(configuration.isPressed ? 0.7 : 1), in: Capsule())
    }
}

import SwiftUI

struct ClipboardTabView: View {
    @ObservedObject var clipboard: ClipboardService
    @ObservedObject var state: AppState

    var body: some View {
        VStack(spacing: 8) {
            // Search & Filter Bar
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5))
                    TextField("Search text, links, or OCR inside images...", text: $clipboard.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                    if !clipboard.searchQuery.isEmpty {
                        Button(action: { clipboard.searchQuery = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.45))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                if !clipboard.items.isEmpty {
                    Button(action: { clipboard.clearUnpinned() }) {
                        Text("Clear")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(NottyPillButtonStyle(tint: .red.opacity(0.22)))
                }
            }

            // Filter Pills
            HStack(spacing: 6) {
                FilterChip(title: "All", isSelected: clipboard.selectedFilter == nil) {
                    clipboard.selectedFilter = nil
                }
                ForEach(ClipboardItemKind.allCases, id: \.self) { kind in
                    FilterChip(title: kind.rawValue, isSelected: clipboard.selectedFilter == kind) {
                        clipboard.selectedFilter = (clipboard.selectedFilter == kind) ? nil : kind
                    }
                }
                Spacer()
                Text("\(clipboard.filteredItems.count) items")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.4))
            }

            if clipboard.filteredItems.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 24))
                        .foregroundStyle(.white.opacity(0.3))
                    Text(clipboard.items.isEmpty ? "Copy anything to see it here" : "No matching clips")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 6) {
                        ForEach(clipboard.filteredItems) { item in
                            ClipboardRowView(item: item, clipboard: clipboard)
                        }
                    }
                }
            }
        }
    }
}

struct ClipboardRowView: View {
    let item: ClipboardItem
    @ObservedObject var clipboard: ClipboardService
    @StateObject private var isHovering = LocalBox(false)

    var body: some View {
        HStack(spacing: 10) {
            // Leading preview
            Group {
                if item.kind == .color, let col = item.swiftUIColor {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(col)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.white.opacity(0.25), lineWidth: 1))
                } else if item.kind == .image, let img = item.nsImage {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    Image(systemName: item.kind == .url ? "link" : "text.alignleft")
                        .font(.system(size: 12))
                        .foregroundStyle(item.kind == .url ? .cyan : .white.opacity(0.75))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayTitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(item.date, style: .relative)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))

                    if let ocr = item.ocrText, !ocr.isEmpty {
                        Text("OCR")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(.green.opacity(0.16), in: Capsule())
                    }
                }
            }

            Spacer()

            HStack(spacing: 6) {
                if let ocr = item.ocrText, !ocr.isEmpty {
                    Button(action: {
                        clipboard.copyText(ocr)
                        AppState.shared.showHUD(HUDBanner(icon: "text.viewfinder", title: "OCR Text Copied", tint: .green))
                    }) {
                        Image(systemName: "text.viewfinder")
                            .font(.system(size: 11))
                            .foregroundStyle(.green)
                    }
                    .buttonStyle(.plain)
                    .help("Copy OCR Text")
                }

                Button(action: { clipboard.togglePin(item) }) {
                    Image(systemName: item.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 11))
                        .foregroundStyle(item.isPinned ? .orange : .white.opacity(0.5))
                }
                .buttonStyle(.plain)

                if isHovering.value {
                    Button(action: { clipboard.deleteItem(item) }) {
                        Image(systemName: "trash")
                            .font(.system(size: 11))
                            .foregroundStyle(.red.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.white.opacity(isHovering.value ? 0.11 : 0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onHover { isHovering.value = $0 }
        .onTapGesture {
            clipboard.copyToPasteboard(item)
            AppState.shared.showHUD(HUDBanner(icon: "checkmark.circle.fill", title: "Copied to Clipboard", tint: .green))
        }
    }
}

struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? .black : .white.opacity(0.75))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(isSelected ? Color.white : Color.white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

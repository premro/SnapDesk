import AppKit
import SwiftUI

struct ClipboardMenuBarView: View {
    @Bindable var store: ClipboardHistoryStore
    let onOpenFullHistory: () -> Void
    let onOpenImageInEditor: (CGImage) -> Void
    let onOpenSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var hoveredItemID: UUID?

    private var filteredPinned: [ClipboardHistoryItem] {
        filter(store.pinnedItems)
    }

    private var filteredRecent: [ClipboardHistoryItem] {
        filter(store.recentItems)
    }

    private var orderedVisibleItems: [ClipboardHistoryItem] {
        filteredPinned + filteredRecent
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            searchBar

            Divider()
                .overlay(Color.white.opacity(0.08))

            contentArea

            Divider()
                .overlay(Color.white.opacity(0.08))

            footerBar
        }
        .frame(width: 368, height: 520)
        .background(Color(red: 0.11, green: 0.12, blue: 0.14))
        .preferredColorScheme(.dark)
        .overlay(shortcutTriggerOverlay)
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Clipboard")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white)
                Text("\(store.recentItems.count)/\(ClipboardHistoryStore.maxRecentCount) recent · \(store.pinnedItems.count)/\(ClipboardHistoryStore.maxPinnedCount) pinned")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Menu {
                Button("Clear Recent") {
                    store.clearRecent()
                }
                .disabled(store.recentItems.isEmpty)

                Button("Delete All History", role: .destructive) {
                    store.clearAll()
                }
                .disabled(store.items.isEmpty)

                Divider()

                Button {
                    dismiss()
                    DispatchQueue.main.async {
                        onOpenFullHistory()
                    }
                } label: {
                    Label("Search & Manage Clipboard…", systemImage: "macwindow")
                }
            } label: {
                Text("Clear all")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.white.opacity(0.10))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8)
                    )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var searchBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("Search text or screenshots…", text: $searchText)
                .textFieldStyle(.plain)
                .font(.callout)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(0.09), lineWidth: 0.8)
        )
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var contentArea: some View {
        if store.items.isEmpty {
            emptyState(
                icon: "clipboard",
                title: "No Clipboard Items Yet",
                subtitle: "Copy text or capture screenshots anywhere on your Mac. SnapDesk stores your last 15 items + 5 pinned items offline."
            )
        } else if filteredPinned.isEmpty && filteredRecent.isEmpty {
            emptyState(
                icon: "magnifyingglass",
                title: "No Matching Clips",
                subtitle: "No items matched “\(searchText)”."
            )
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if !filteredPinned.isEmpty {
                        sectionHeader(
                            "Pinned (\(store.pinnedItems.count)/\(ClipboardHistoryStore.maxPinnedCount))",
                            systemImage: "pin.fill",
                            tint: .orange
                        )
                        ForEach(Array(filteredPinned.enumerated()), id: \.element.id) { index, item in
                            clipboardCard(item, shortcutIndex: index + 1)
                        }
                    }

                    if !filteredRecent.isEmpty {
                        sectionHeader(
                            "Recent (\(store.recentItems.count)/\(ClipboardHistoryStore.maxRecentCount))",
                            systemImage: "clock",
                            tint: .secondary
                        )
                        let offset = filteredPinned.count
                        ForEach(Array(filteredRecent.enumerated()), id: \.element.id) { index, item in
                            clipboardCard(item, shortcutIndex: offset + index + 1)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
        }
    }

    private func emptyState(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
                .foregroundStyle(.white.opacity(0.92))
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 250)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private func sectionHeader(_ title: String, systemImage: String, tint: Color) -> some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 2)
            .padding(.top, 2)
    }

    @ViewBuilder
    private func clipboardCard(_ item: ClipboardHistoryItem, shortcutIndex: Int) -> some View {
        let isHovered = hoveredItemID == item.id

        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                switch item.kind {
                case .image(_, let width, let height):
                    imageCardPreview(item: item, pixelWidth: width, pixelHeight: height)
                case .text(let value):
                    textCardPreview(value)
                }

                HStack(spacing: 6) {
                    if case .image(_, let width, let height) = item.kind {
                        Text("\(width) × \(height) px")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Text("·")
                            .font(.caption2)
                            .foregroundStyle(.secondary.opacity(0.7))
                    }

                    Text(item.createdAt, style: .relative)
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 4)

                    if (1...9).contains(shortcutIndex) {
                        Text("⌘\(shortcutIndex)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                }
            }

            VStack(alignment: .center, spacing: 14) {
                Menu {
                    Button {
                        copyAndDismiss(item)
                    } label: {
                        Label("Copy to Clipboard", systemImage: "doc.on.doc")
                    }

                    if item.isImage {
                        Button {
                            openInEditorAndDismiss(item)
                        } label: {
                            Label("Open in Editor", systemImage: "pencil")
                        }
                    }

                    Button {
                        _ = store.togglePin(id: item.id)
                    } label: {
                        Label(item.isPinned ? "Unpin Item" : "Pin Item", systemImage: item.isPinned ? "pin.slash" : "pin")
                    }

                    Divider()

                    Button(role: .destructive) {
                        store.delete(id: item.id)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.78))
                        .frame(width: 24, height: 22)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Item actions")

                Spacer(minLength: 0)

                Button {
                    _ = store.togglePin(id: item.id)
                } label: {
                    Image(systemName: item.isPinned ? "pin.fill" : "pin")
                        .font(.callout)
                        .foregroundStyle(item.isPinned ? Color.orange : Color.white.opacity(0.70))
                        .frame(width: 24, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(item.isPinned ? "Unpin item" : "Pin item (max 5)")
            }
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isHovered ? Color.white.opacity(0.115) : Color.white.opacity(0.075))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    isHovered
                        ? Color.accentColor.opacity(0.95)
                        : (item.isPinned ? Color.orange.opacity(0.45) : Color.white.opacity(0.10)),
                    lineWidth: isHovered ? 1.5 : 0.9
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onHover { hovering in
            hoveredItemID = hovering ? item.id : (hoveredItemID == item.id ? nil : hoveredItemID)
        }
        .onTapGesture {
            copyAndDismiss(item)
        }
        .help("Click to copy to clipboard")
    }

    @ViewBuilder
    private func imageCardPreview(item: ClipboardHistoryItem, pixelWidth: Int, pixelHeight: Int) -> some View {
        if let nsImage = store.loadThumbnailNSImage(for: item, maxPixelSize: 640) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.black.opacity(0.38))

                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .padding(4)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 116)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.75)
            )
        } else {
            HStack(spacing: 8) {
                Image(systemName: "photo")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Text("Image (\(pixelWidth) × \(pixelHeight) px)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
        }
    }

    private func textCardPreview(_ value: String) -> some View {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return Text(trimmed.isEmpty ? "(Whitespace text)" : trimmed)
            .font(.callout)
            .foregroundStyle(.white.opacity(0.94))
            .lineLimit(3)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 2)
    }

    private var footerBar: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                Toggle(isOn: $store.isMonitoringEnabled) {
                    Text("Monitor")
                        .font(.caption.weight(.medium))
                }
                .toggleStyle(.switch)
                .controlSize(.mini)

                Spacer()

                Button("Preferences…") {
                    dismiss()
                    DispatchQueue.main.async {
                        onOpenSettings()
                    }
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.82))
                .keyboardShortcut(",", modifiers: [.command])

                Text("·")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.82))
                .keyboardShortcut("q", modifiers: [.command])
            }

            HStack {
                Label("Offline · Password managers ignored · Created by Prem", systemImage: "lock.shield")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Color.black.opacity(0.22))
    }

    @ViewBuilder
    private var shortcutTriggerOverlay: some View {
        let topNine = Array(orderedVisibleItems.prefix(9))
        HStack(spacing: 0) {
            ForEach(Array(topNine.enumerated()), id: \.element.id) { index, item in
                if let keyChar = "\(index + 1)".first {
                    Button("") {
                        copyAndDismiss(item)
                    }
                    .keyboardShortcut(KeyEquivalent(keyChar), modifiers: [.command])
                    .opacity(0)
                    .frame(width: 0, height: 0)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func copyAndDismiss(_ item: ClipboardHistoryItem) {
        store.copyToPasteboard(item)
        dismiss()
    }

    private func openInEditorAndDismiss(_ item: ClipboardHistoryItem) {
        guard let cgImage = store.loadCGImage(for: item) else { return }
        dismiss()
        DispatchQueue.main.async {
            onOpenImageInEditor(cgImage)
        }
    }

    private func filter(_ source: [ClipboardHistoryItem]) -> [ClipboardHistoryItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return source }
        return source.filter { item in
            item.previewTitle.localizedCaseInsensitiveContains(query)
        }
    }
}

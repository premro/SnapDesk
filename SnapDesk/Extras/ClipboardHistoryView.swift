import AppKit
import SwiftUI

struct ClipboardHistoryView: View {
    @Bindable var store: ClipboardHistoryStore
    var onInsertImageInEditor: ((CGImage) -> Void)? = nil
    var onOpenImageInEditor: ((CGImage) -> Void)? = nil

    @State private var searchText = ""

    private var filteredPinned: [ClipboardHistoryItem] {
        filter(store.pinnedItems)
    }

    private var filteredRecent: [ClipboardHistoryItem] {
        filter(store.recentItems)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            searchBar
            Divider()

            if store.items.isEmpty {
                emptyState
            } else if filteredPinned.isEmpty && filteredRecent.isEmpty {
                ContentUnavailableView.search(text: searchText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if !filteredPinned.isEmpty {
                            sectionHeader("Pinned (\(store.pinnedItems.count)/\(ClipboardHistoryStore.maxPinnedCount))", icon: "pin.fill", tint: .orange)
                            ForEach(filteredPinned) { item in
                                rowCard(item)
                            }
                        }

                        if !filteredRecent.isEmpty {
                            sectionHeader("Recent (\(store.recentItems.count)/\(ClipboardHistoryStore.maxRecentCount))", icon: "clock", tint: .secondary)
                            ForEach(filteredRecent) { item in
                                rowCard(item)
                            }
                        }
                    }
                    .padding(12)
                }
            }

            Divider()
            footerBar
        }
        .frame(minWidth: 370, minHeight: 420)
    }

    private var headerBar: some View {
        HStack {
            Label("Clipboard History", systemImage: "list.clipboard")
                .font(.headline)
            Spacer()
            Toggle(isOn: $store.isMonitoringEnabled) {
                Text(store.isMonitoringEnabled ? "Active" : "Paused")
                    .font(.caption)
            }
            .toggleStyle(.switch)
            .controlSize(.mini)

            Button("Clear Recent") {
                store.clearRecent()
            }
            .controlSize(.small)
            .disabled(store.recentItems.isEmpty)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search text or images…", text: $searchText)
                .textFieldStyle(.plain)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.quaternary.opacity(0.25))
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "clipboard")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
            Text("No Clipboard Items Yet")
                .font(.headline)
            Text("Copy text or screenshots anywhere on your Mac. SnapDesk keeps your last 15 items and up to 5 pinned items offline.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var footerBar: some View {
        HStack {
            Label("Offline · Sandboxed · Password managers ignored", systemImage: "lock.shield")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Spacer()
            if let status = store.statusMessage {
                Text(status)
                    .font(.caption2)
                    .foregroundStyle(.teal)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }

    private func sectionHeader(_ title: String, icon: String, tint: Color) -> some View {
        Label(title, systemImage: icon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.top, 2)
    }

    @ViewBuilder
    private func rowCard(_ item: ClipboardHistoryItem) -> some View {
        HStack(spacing: 10) {
            if item.isImage, let nsImage = store.loadThumbnailNSImage(for: item, maxPixelSize: 240) {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 46)
                    .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(.white.opacity(0.15), lineWidth: 0.75)
                    )
            } else {
                Image(systemName: item.isImage ? "photo" : "doc.text")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 64, height: 46)
                    .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(item.previewTitle)
                    .font(.callout)
                    .lineLimit(2)

                Text(item.createdAt, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            HStack(spacing: 4) {
                if item.isImage, let cgImage = store.loadCGImage(for: item) {
                    if let onInsertImageInEditor {
                        Button {
                            onInsertImageInEditor(cgImage)
                        } label: {
                            Image(systemName: "plus.rectangle.on.rectangle")
                        }
                        .buttonStyle(.borderless)
                        .help("Overlay onto current screenshot")
                    } else if let onOpenImageInEditor {
                        Button {
                            onOpenImageInEditor(cgImage)
                        } label: {
                            Image(systemName: "pencil")
                        }
                        .buttonStyle(.borderless)
                        .help("Open in SnapDesk Editor")
                    }
                }

                Button {
                    store.copyToPasteboard(item)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.borderless)
                .help("Copy to clipboard")

                Button {
                    _ = store.togglePin(id: item.id)
                } label: {
                    Image(systemName: item.isPinned ? "pin.slash.fill" : "pin")
                        .foregroundStyle(item.isPinned ? .orange : .secondary)
                }
                .buttonStyle(.borderless)
                .help(item.isPinned ? "Unpin item" : "Pin item (max 5)")

                Button(role: .destructive) {
                    store.delete(id: item.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Delete item")
            }
        }
        .padding(8)
        .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            store.copyToPasteboard(item)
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

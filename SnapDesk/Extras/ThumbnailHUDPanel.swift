import AppKit
import SwiftUI

@MainActor
final class ThumbnailHUDPanel {
    private var panel: NSPanel?

    func show(
        capture: CaptureResult,
        preferences: AppPreferences,
        didAutoCopy: Bool = false,
        onEdit: @escaping () -> Void,
        onPin: @escaping () -> Void,
        onOCR: @escaping () -> Void
    ) {
        dismiss()

        let view = ThumbnailPreviewCard(
            capture: capture,
            initialFeedback: didAutoCopy ? "Copied" : nil,
            onEdit: { [weak self] in
                self?.dismiss()
                onEdit()
            },
            onCopy: { [weak self] in
                ExportService.copyImageToClipboard(capture.cgImage, pointSize: capture.pointSize)
                self?.dismiss()
            },
            onSave: { [weak self] in
                let saved = ExportService.saveImage(
                    capture.cgImage,
                    mode: capture.mode,
                    preferences: preferences,
                    forceSavePanel: preferences.defaultFolderBookmark == nil
                ) != nil
                if saved {
                    self?.dismiss()
                }
                return saved
            },
            onPin: { [weak self] in
                self?.dismiss()
                onPin()
            },
            onOCR: { [weak self] in
                onOCR()
                self?.dismiss()
            },
            onDismiss: { [weak self] in
                self?.dismiss()
            }
        )

        let hosting = NSHostingView(rootView: view)
        let size = NSSize(width: 266, height: 204)
        let targetScreen = ScreenCaptureService.targetScreen(forQuartzRect: capture.sourceRect)
        let screenFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let origin = NSPoint(x: screenFrame.maxX - size.width - 22, y: screenFrame.minY + 22)

        let panel = NSPanel(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = hosting
        panel.orderFrontRegardless()
        self.panel = panel
    }

    func dismiss() {
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }
}

private struct ThumbnailPreviewCard: View {
    let capture: CaptureResult
    let initialFeedback: String?
    let onEdit: () -> Void
    let onCopy: () -> Void
    let onSave: () -> Bool
    let onPin: () -> Void
    let onOCR: () -> Void
    let onDismiss: () -> Void

    @State private var feedback: String?

    var body: some View {
        VStack(spacing: 8) {
            // Top bar: Close (left), 6-dot drag grip (center), subtle status pill (right)
            HStack(spacing: 6) {
                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 20, height: 20)
                        .background(.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Dismiss")
                .accessibilityLabel("Dismiss")

                Spacer()

                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.45))

                Spacer()

                if let activeFeedback = feedback ?? initialFeedback {
                    Text(activeFeedback)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.teal)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.teal.opacity(0.16), in: Capsule())
                } else {
                    Color.clear
                        .frame(width: 20, height: 20)
                }
            }

            // Rounded draggable preview image (drag shares PNG; click pencil icon to open Editor)
            Image(nsImage: NSImage(cgImage: capture.cgImage, size: capture.pointSize))
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
                .frame(height: 114)
                .background(Color.black.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(.white.opacity(0.12), lineWidth: 0.75)
                )
                .contentShape(Rectangle())
                .onDrag {
                    if let url = ExportService.writeTemporaryDragFile(for: capture.cgImage) {
                        return NSItemProvider(object: url as NSURL)
                    }
                    return NSItemProvider()
                }
                .help("Drag to drop PNG into another app, or click the pencil icon to edit")

            // Bottom icon bar: Edit, Copy, Save, OCR, Pin (matches compact floating card layout)
            HStack(spacing: 4) {
                cardActionButton(systemImage: "pencil", help: "Open in Editor", accessibilityLabel: "Edit") {
                    onEdit()
                }
                cardActionButton(systemImage: "doc.on.doc", help: "Copy to Clipboard", accessibilityLabel: "Copy") {
                    onCopy()
                    feedback = "Copied"
                }
                cardActionButton(systemImage: "square.and.arrow.down", help: "Save Screenshot", accessibilityLabel: "Save") {
                    if onSave() {
                        feedback = "Saved"
                    }
                }
                cardActionButton(systemImage: "text.viewfinder", help: "Extract Text (OCR)", accessibilityLabel: "OCR") {
                    onOCR()
                    feedback = "OCR Copied"
                }
                cardActionButton(systemImage: "pin", help: "Pin Floating Window", accessibilityLabel: "Pin") {
                    onPin()
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(red: 0.13, green: 0.14, blue: 0.17).opacity(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.16), lineWidth: 1)
        )
    }

    private func cardActionButton(
        systemImage: String,
        help: String,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(accessibilityLabel)
    }
}

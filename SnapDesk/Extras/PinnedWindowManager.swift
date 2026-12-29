import AppKit
import SwiftUI

@MainActor
final class PinnedWindowManager {
    private var panels: [UUID: NSPanel] = [:]

    func pin(_ result: CaptureResult) {
        let id = UUID()
        let maxInitialW: CGFloat = 420
        let aspect = result.pointSize.width / max(1, result.pointSize.height)
        let w = min(maxInitialW, max(180, result.pointSize.width))
        let h = w / max(0.1, aspect)

        let view = PinnedScreenshotView(
            captureResult: result,
            onCopy: {
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.writeObjects([NSImage(cgImage: result.cgImage, size: result.pointSize)])
            },
            onOpacityChange: { [weak self] alpha in
                self?.panels[id]?.alphaValue = alpha
            },
            onClose: { [weak self] in
                self?.closePanel(id: id)
            }
        )

        let hosting = NSHostingView(rootView: view)
        let offset = CGFloat(panels.count % 5) * 24
        let targetScreen = ScreenCaptureService.targetScreen(forQuartzRect: result.sourceRect)
        let screenFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let origin = NSPoint(
            x: screenFrame.maxX - w - 36 - offset,
            y: screenFrame.maxY - h - 48 - offset
        )

        let panel = NSPanel(
            contentRect: NSRect(origin: origin, size: NSSize(width: w, height: h)),
            styleMask: [.nonactivatingPanel, .titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.level = .floating
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.aspectRatio = result.pointSize
        panel.contentView = hosting
        panel.orderFrontRegardless()
        panels[id] = panel
    }

    private func closePanel(id: UUID) {
        panels[id]?.orderOut(nil)
        panels[id]?.close()
        panels.removeValue(forKey: id)
    }
}

private struct PinnedScreenshotView: View {
    let captureResult: CaptureResult
    let onCopy: () -> Void
    let onOpacityChange: (CGFloat) -> Void
    let onClose: () -> Void

    @State private var isHovering = false
    @State private var opacityValue: Double = 1.0

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(nsImage: NSImage(cgImage: captureResult.cgImage, size: captureResult.pointSize))
                .resizable()
                .scaledToFit()
                .onDrag {
                    if let url = ExportService.writeTemporaryDragFile(for: captureResult.cgImage) {
                        return NSItemProvider(object: url as NSURL)
                    }
                    return NSItemProvider()
                }

            if isHovering {
                HStack(spacing: 6) {
                    Slider(value: $opacityValue, in: 0.3...1.0)
                        .frame(width: 72)
                        .onChange(of: opacityValue) { _, newValue in
                            onOpacityChange(CGFloat(newValue))
                        }

                    Button {
                        onCopy()
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Button {
                        onClose()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
                .padding(6)
                .background(.ultraThickMaterial, in: Capsule())
                .padding(8)
            }
        }
        .onHover { hovering in
            isHovering = hovering
        }
    }
}

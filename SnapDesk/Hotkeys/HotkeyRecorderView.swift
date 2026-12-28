import AppKit
import SwiftUI

struct HotkeyRecorderView: View {
    let shortcut: KeyShortcut?
    let conflicts: [HotkeyConflict]
    let onRecord: (KeyShortcut) -> Void
    let onClear: () -> Void

    @State private var isRecording = false

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 6) {
                ShortcutCaptureRepresentable(
                    isRecording: $isRecording,
                    currentDisplay: shortcut?.displayString ?? "None",
                    onCapture: { captured in
                        isRecording = false
                        onRecord(captured)
                    }
                )
                .frame(width: 130, height: 26)

                if shortcut != nil {
                    Button {
                        isRecording = false
                        onClear()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear shortcut")
                }
            }

            if let firstConflict = conflicts.first {
                Label(firstConflict.message, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
            }
        }
    }
}

private struct ShortcutCaptureRepresentable: NSViewRepresentable {
    @Binding var isRecording: Bool
    let currentDisplay: String
    let onCapture: (KeyShortcut) -> Void

    func makeNSView(context: Context) -> ShortcutCaptureField {
        let view = ShortcutCaptureField()
        view.onRecordingChanged = { recording in
            DispatchQueue.main.async {
                isRecording = recording
            }
        }
        view.onShortcutCaptured = onCapture
        return view
    }

    func updateNSView(_ nsView: ShortcutCaptureField, context: Context) {
        nsView.isRecording = isRecording
        nsView.displayTitle = currentDisplay
        nsView.needsDisplay = true
    }
}

private final class ShortcutCaptureField: NSView {
    var isRecording = false {
        didSet { needsDisplay = true }
    }
    var displayTitle = "None" {
        didSet { needsDisplay = true }
    }
    var onRecordingChanged: ((Bool) -> Void)?
    var onShortcutCaptured: ((KeyShortcut) -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        isRecording = true
        onRecordingChanged?(true)
    }

    override func resignFirstResponder() -> Bool {
        if isRecording {
            isRecording = false
            onRecordingChanged?(false)
        }
        return super.resignFirstResponder()
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }
        if event.keyCode == 53 && event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty {
            isRecording = false
            onRecordingChanged?(false)
            return
        }
        if let shortcut = KeyShortcut(event: event) {
            isRecording = false
            onShortcutCaptured?(shortcut)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let bgColor = isRecording ? NSColor.controlAccentColor.withAlphaComponent(0.18) : NSColor.controlBackgroundColor
        let borderColor = isRecording ? NSColor.controlAccentColor : NSColor.separatorColor

        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
        bgColor.setFill()
        path.fill()
        borderColor.setStroke()
        path.lineWidth = isRecording ? 1.5 : 1.0
        path.stroke()

        let text = isRecording ? "Press Shortcut…" : displayTitle
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: isRecording ? NSColor.controlAccentColor : NSColor.labelColor
        ]
        let size = text.size(withAttributes: attrs)
        let point = NSPoint(
            x: (bounds.width - size.width) / 2,
            y: (bounds.height - size.height) / 2
        )
        text.draw(at: point, withAttributes: attrs)
    }
}

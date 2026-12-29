import AppKit
import SwiftUI

@MainActor
final class CountdownHUDPanel {
    private var panel: NSPanel?
    private var cancelled = false

    func runCountdown(seconds: Int) async -> Bool {
        cancelled = false
        let clamped = max(1, seconds)

        let state = CountdownState(remaining: clamped)
        let contentView = CountdownHUDView(state: state) { [weak self] in
            self?.cancelled = true
        }

        let hosting = NSHostingView(rootView: contentView)
        let panelSize = NSSize(width: 240, height: 96)
        let targetScreen = ScreenCaptureService.screenUnderMouse() ?? NSScreen.main ?? NSScreen.screens.first
        let screenFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let origin = NSPoint(
            x: screenFrame.midX - panelSize.width / 2,
            y: screenFrame.maxY - panelSize.height - 40
        )

        let panel = NSPanel(
            contentRect: NSRect(origin: origin, size: panelSize),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = hosting
        panel.orderFrontRegardless()
        self.panel = panel

        for tick in stride(from: clamped, through: 1, by: -1) {
            if cancelled {
                close()
                return false
            }
            state.remaining = tick
            try? await Task.sleep(for: .seconds(1))
        }

        let completed = !cancelled
        close()
        // Allow WindowServer to hide the HUD completely before capturing
        try? await Task.sleep(for: .milliseconds(80))
        return completed
    }

    func close() {
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }
}

@Observable
@MainActor
private final class CountdownState {
    var remaining: Int

    init(remaining: Int) {
        self.remaining = remaining
    }
}

private struct CountdownHUDView: View {
    let state: CountdownState
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(.cyan.opacity(0.2))
                    .frame(width: 52, height: 52)
                Text("\(state.remaining)")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Capturing in \(state.remaining)s")
                    .font(.headline)
                Button("Cancel") {
                    onCancel()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white.opacity(0.18), lineWidth: 1)
        )
    }
}

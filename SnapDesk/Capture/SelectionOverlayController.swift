import AppKit
import CoreGraphics
import ScreenCaptureKit

enum OverlaySelectionResult {
    case area(quartzGlobalRect: CGRect, displayID: CGDirectDisplayID, scaleFactor: CGFloat)
    case window(SCWindow, scaleFactor: CGFloat)
    case cancelled
}

@MainActor
final class SelectionOverlayController {
    enum Mode {
        case area
        case window(candidates: [SCWindow])
    }

    private var overlayWindows: [OverlayWindow] = []
    private var keyMonitor: Any?
    private var continuation: CheckedContinuation<OverlaySelectionResult, Never>?

    func beginSelection(mode: Mode) async -> OverlaySelectionResult {
        cancelCurrent(with: .cancelled)

        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            self.presentOverlays(mode: mode)
        }
    }

    private func presentOverlays(mode: Mode) {
        let primaryHeight = ScreenCaptureService.primaryScreenHeight()
        let windows: [SCWindow]
        switch mode {
        case .area:
            windows = []
        case .window(let candidates):
            windows = candidates
        }

        for screen in NSScreen.screens {
            let displayID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
            let overlay = OverlayWindow(
                screen: screen,
                displayID: displayID,
                primaryScreenHeight: primaryHeight,
                isWindowMode: {
                    if case .window = mode { return true }
                    return false
                }(),
                candidateWindows: windows
            ) { [weak self] result in
                self?.finish(with: result)
            }
            overlay.orderFrontRegardless()
            overlayWindows.append(overlay)
        }

        overlayWindows.first?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Escape
                self?.finish(with: .cancelled)
                return nil
            }
            return event
        }
    }

    private func finish(with result: OverlaySelectionResult) {
        cancelCurrent(with: result)
    }

    private func cancelCurrent(with result: OverlaySelectionResult) {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        for window in overlayWindows {
            window.orderOut(nil)
            window.close()
        }
        overlayWindows.removeAll()

        if let continuation {
            self.continuation = nil
            continuation.resume(returning: result)
        }
    }
}

private final class OverlayWindow: NSWindow {
    private let overlayView: OverlayCanvasView

    init(
        screen: NSScreen,
        displayID: CGDirectDisplayID,
        primaryScreenHeight: CGFloat,
        isWindowMode: Bool,
        candidateWindows: [SCWindow],
        onComplete: @escaping (OverlaySelectionResult) -> Void
    ) {
        self.overlayView = OverlayCanvasView(
            frame: NSRect(origin: .zero, size: screen.frame.size),
            screenFrame: screen.frame,
            displayID: displayID,
            backingScaleFactor: screen.backingScaleFactor,
            primaryScreenHeight: primaryScreenHeight,
            isWindowMode: isWindowMode,
            candidateWindows: candidateWindows,
            onComplete: onComplete
        )

        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        self.level = .screenSaver
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.isReleasedWhenClosed = false
        self.ignoresMouseEvents = false
        self.acceptsMouseMovedEvents = true
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        self.contentView = overlayView
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class OverlayCanvasView: NSView {
    private let screenFrame: CGRect
    private let displayID: CGDirectDisplayID
    private let backingScaleFactor: CGFloat
    private let primaryScreenHeight: CGFloat
    private let isWindowMode: Bool
    private let candidateWindows: [SCWindow]
    private let onComplete: (OverlaySelectionResult) -> Void

    private var dragStart: CGPoint?
    private var dragCurrent: CGPoint?
    private var hoveredWindow: SCWindow?
    private var trackingArea: NSTrackingArea?

    init(
        frame: NSRect,
        screenFrame: CGRect,
        displayID: CGDirectDisplayID,
        backingScaleFactor: CGFloat,
        primaryScreenHeight: CGFloat,
        isWindowMode: Bool,
        candidateWindows: [SCWindow],
        onComplete: @escaping (OverlaySelectionResult) -> Void
    ) {
        self.screenFrame = screenFrame
        self.displayID = displayID
        self.backingScaleFactor = backingScaleFactor
        self.primaryScreenHeight = primaryScreenHeight
        self.isWindowMode = isWindowMode
        self.candidateWindows = candidateWindows
        self.onComplete = onComplete
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) {
        return nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: isWindowMode ? .pointingHand : .crosshair)
    }

    override func mouseMoved(with event: NSEvent) {
        guard isWindowMode else { return }
        let localPoint = convert(event.locationInWindow, from: nil)
        let appKitGlobalPoint = CGPoint(
            x: screenFrame.origin.x + localPoint.x,
            y: screenFrame.origin.y + localPoint.y
        )
        let quartzPoint = CGPoint(
            x: appKitGlobalPoint.x,
            y: primaryScreenHeight - appKitGlobalPoint.y
        )
        hoveredWindow = candidateWindows.first { window in
            window.frame.contains(quartzPoint)
        }
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        if isWindowMode {
            if let hoveredWindow {
                onComplete(.window(hoveredWindow, scaleFactor: backingScaleFactor))
            } else {
                onComplete(.cancelled)
            }
            return
        }

        let point = convert(event.locationInWindow, from: nil)
        dragStart = point
        dragCurrent = point
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard !isWindowMode else { return }
        dragCurrent = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard !isWindowMode, let start = dragStart else { return }
        let end = convert(event.locationInWindow, from: nil)
        let localRect = ScreenCoordinateConverter.normalizedRect(from: start, to: end)
        guard localRect.width >= 4, localRect.height >= 4 else {
            onComplete(.cancelled)
            return
        }

        let appKitGlobalRect = CGRect(
            x: screenFrame.origin.x + localRect.origin.x,
            y: screenFrame.origin.y + localRect.origin.y,
            width: localRect.width,
            height: localRect.height
        )
        let quartzRect = ScreenCoordinateConverter.appKitGlobalToQuartzGlobal(
            appKitGlobalRect,
            primaryScreenHeight: primaryScreenHeight
        )
        onComplete(.area(
            quartzGlobalRect: quartzRect,
            displayID: displayID,
            scaleFactor: backingScaleFactor
        ))
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.28).setFill()
        bounds.fill()

        if isWindowMode {
            drawWindowHighlight()
        } else {
            drawAreaSelection()
        }
    }

    private func drawWindowHighlight() {
        drawInstructionPill("Click a window to capture · Esc to cancel")

        guard let window = hoveredWindow else { return }
        let appKitGlobalRect = ScreenCoordinateConverter.quartzGlobalToAppKitGlobal(
            window.frame,
            primaryScreenHeight: primaryScreenHeight
        )
        let localRect = CGRect(
            x: appKitGlobalRect.origin.x - screenFrame.origin.x,
            y: appKitGlobalRect.origin.y - screenFrame.origin.y,
            width: appKitGlobalRect.width,
            height: appKitGlobalRect.height
        ).intersection(bounds)

        guard !localRect.isNull else { return }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.compositingOperation = .clear
        NSColor.clear.setFill()
        NSBezierPath(roundedRect: localRect, xRadius: 8, yRadius: 8).fill()
        NSGraphicsContext.restoreGraphicsState()

        NSColor.systemCyan.withAlphaComponent(0.14).setFill()
        NSBezierPath(roundedRect: localRect, xRadius: 8, yRadius: 8).fill()

        NSColor.systemCyan.setStroke()
        let border = NSBezierPath(roundedRect: localRect.insetBy(dx: 1.5, dy: 1.5), xRadius: 8, yRadius: 8)
        border.lineWidth = 3
        border.stroke()

        let ownerName = window.owningApplication?.applicationName ?? "Window"
        let titleText = window.title.flatMap { $0.isEmpty ? nil : "\(ownerName) — \($0)" } ?? ownerName
        drawBadge(titleText, near: CGPoint(x: localRect.minX + 12, y: localRect.maxY - 34))
    }

    private func drawAreaSelection() {
        drawInstructionPill("Drag to select area · Esc to cancel")

        guard let start = dragStart, let current = dragCurrent else { return }
        let rect = ScreenCoordinateConverter.normalizedRect(from: start, to: current)
        guard rect.width >= 1, rect.height >= 1 else { return }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.compositingOperation = .clear
        NSColor.clear.setFill()
        rect.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSColor.white.setStroke()
        let border = NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5))
        border.lineWidth = 1.5
        border.stroke()

        let pxW = Int((rect.width * backingScaleFactor).rounded())
        let pxH = Int((rect.height * backingScaleFactor).rounded())
        let label = "\(pxW) × \(pxH) px"
        drawBadge(label, near: CGPoint(x: rect.minX, y: max(12, rect.minY - 28)))
    }

    private func drawInstructionPill(_ text: String) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let size = text.size(withAttributes: attrs)
        let pillRect = CGRect(
            x: (bounds.width - size.width - 28) / 2,
            y: bounds.height - 68,
            width: size.width + 28,
            height: 32
        )
        NSColor.black.withAlphaComponent(0.75).setFill()
        NSBezierPath(roundedRect: pillRect, xRadius: 16, yRadius: 16).fill()
        text.draw(
            at: CGPoint(x: pillRect.minX + 14, y: pillRect.minY + (pillRect.height - size.height) / 2),
            withAttributes: attrs
        )
    }

    private func drawBadge(_ text: String, near origin: CGPoint) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let size = text.size(withAttributes: attrs)
        let maxW = min(size.width + 16, bounds.width - 24)
        let clampedX = min(max(12, origin.x), bounds.width - maxW - 12)
        let clampedY = min(max(12, origin.y), bounds.height - 36)
        let badgeRect = CGRect(x: clampedX, y: clampedY, width: maxW, height: 24)

        NSColor.black.withAlphaComponent(0.82).setFill()
        NSBezierPath(roundedRect: badgeRect, xRadius: 6, yRadius: 6).fill()
        text.draw(
            in: badgeRect.insetBy(dx: 8, dy: 4),
            withAttributes: attrs
        )
    }
}

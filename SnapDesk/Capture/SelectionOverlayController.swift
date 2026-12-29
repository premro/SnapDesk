import AppKit
import Carbon.HIToolbox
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

    private var overlayPanels: [OverlayPanel] = []
    private var localKeyMonitor: Any?
    private var escapeHotKeyRef: EventHotKeyRef?
    private var escapeHandlerRef: EventHandlerRef?
    private var continuation: CheckedContinuation<OverlaySelectionResult, Never>?

    private static let escapeSignature: OSType = 0x534E4553 // "SNES"
    private static let escapeHotKeyID: UInt32 = 901

    func beginSelection(mode: Mode) async -> OverlaySelectionResult {
        cancelCurrent(with: .cancelled)

        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            self.presentOverlays(mode: mode)
        }
    }

    private func presentOverlays(mode: Mode) {
        let primaryHeight = ScreenCaptureService.primaryScreenHeight()
        let mouseLocation = NSEvent.mouseLocation
        let windows: [SCWindow]
        let isWindowMode: Bool
        switch mode {
        case .area:
            windows = []
            isWindowMode = false
        case .window(let candidates):
            windows = candidates
            isWindowMode = true
        }

        for screen in NSScreen.screens {
            let displayID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
            let panel = OverlayPanel(
                screen: screen,
                displayID: displayID,
                primaryScreenHeight: primaryHeight,
                isWindowMode: isWindowMode,
                candidateWindows: windows
            ) { [weak self] result in
                self?.finish(with: result)
            }
            panel.orderFrontRegardless()
            panel.invalidateCursorRects(for: panel.overlayView)
            if isWindowMode, screen.frame.contains(mouseLocation) {
                panel.overlayView.updateHoveredWindow(forAppKitGlobalPoint: mouseLocation)
            }
            overlayPanels.append(panel)
        }

        if let activeScreenPanel = overlayPanels.first(where: { $0.frame.contains(mouseLocation) }) {
            (isWindowMode ? NSCursor.pointingHand : NSCursor.crosshair).set()
            activeScreenPanel.overlayView.window?.invalidateCursorRects(for: activeScreenPanel.overlayView)
        }

        installEscapeMonitors()
    }

    private func installEscapeMonitors() {
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == UInt16(kVK_Escape) {
                self?.finish(with: .cancelled)
                return nil
            }
            return event
        }

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let userData = Unmanaged.passUnretained(self).toOpaque()
        var handlerRef: EventHandlerRef?
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let err = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard err == noErr,
                      hotKeyID.signature == SelectionOverlayController.escapeSignature,
                      hotKeyID.id == SelectionOverlayController.escapeHotKeyID else {
                    return OSStatus(eventNotHandledErr)
                }
                let controller = Unmanaged<SelectionOverlayController>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in
                    controller.finish(with: .cancelled)
                }
                return noErr
            },
            1,
            &eventSpec,
            userData,
            &handlerRef
        )
        if installStatus == noErr, let handlerRef {
            escapeHandlerRef = handlerRef
            var hotKeyRef: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: Self.escapeSignature, id: Self.escapeHotKeyID)
            if RegisterEventHotKey(
                UInt32(kVK_Escape),
                0,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &hotKeyRef
            ) == noErr {
                escapeHotKeyRef = hotKeyRef
            }
        }
    }

    private func removeEscapeMonitors() {
        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
        }
        if let hotKeyRef = escapeHotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            escapeHotKeyRef = nil
        }
        if let handlerRef = escapeHandlerRef {
            RemoveEventHandler(handlerRef)
            escapeHandlerRef = nil
        }
    }

    private func finish(with result: OverlaySelectionResult) {
        cancelCurrent(with: result)
    }

    private func cancelCurrent(with result: OverlaySelectionResult) {
        removeEscapeMonitors()

        for panel in overlayPanels {
            panel.orderOut(nil)
            panel.close()
        }
        overlayPanels.removeAll()
        NSCursor.arrow.set()

        if let continuation {
            self.continuation = nil
            continuation.resume(returning: result)
        }
    }
}

private final class OverlayPanel: NSPanel {
    let overlayView: OverlayCanvasView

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
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        self.level = .screenSaver
        self.isFloatingPanel = true
        self.worksWhenModal = true
        self.hidesOnDeactivate = false
        self.becomesKeyOnlyIfNeeded = false
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.isReleasedWhenClosed = false
        self.ignoresMouseEvents = false
        self.acceptsMouseMovedEvents = true
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        self.contentView = overlayView
        self.setFrame(screen.frame, display: true)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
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

    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .cursorUpdate, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: desiredCursor)
    }

    override func cursorUpdate(with event: NSEvent) {
        desiredCursor.set()
    }

    override func mouseEntered(with event: NSEvent) {
        desiredCursor.set()
        if isWindowMode {
            let localPoint = convert(event.locationInWindow, from: nil)
            updateHoveredWindow(localPoint: localPoint)
        }
    }

    override func mouseExited(with event: NSEvent) {
        if isWindowMode, hoveredWindow != nil {
            hoveredWindow = nil
            needsDisplay = true
        }
    }

    override func mouseMoved(with event: NSEvent) {
        desiredCursor.set()
        guard isWindowMode else { return }
        let localPoint = convert(event.locationInWindow, from: nil)
        updateHoveredWindow(localPoint: localPoint)
    }

    override func mouseDown(with event: NSEvent) {
        desiredCursor.set()
        let point = clampedLocalPoint(convert(event.locationInWindow, from: nil))

        if isWindowMode {
            let target = windowAt(localPoint: point) ?? hoveredWindow
            if let target {
                onComplete(.window(target, scaleFactor: backingScaleFactor))
            } else {
                onComplete(.cancelled)
            }
            return
        }

        dragStart = point
        dragCurrent = point
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard !isWindowMode else { return }
        dragCurrent = clampedLocalPoint(convert(event.locationInWindow, from: nil))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard !isWindowMode, let start = dragStart else { return }
        let end = clampedLocalPoint(convert(event.locationInWindow, from: nil))
        let localRect = ScreenCoordinateConverter.normalizedRect(from: start, to: end)
        guard localRect.width >= 4, localRect.height >= 4 else {
            onComplete(.cancelled)
            return
        }

        let actualFrame = window?.frame ?? screenFrame
        let appKitGlobalRect = CGRect(
            x: actualFrame.origin.x + localRect.origin.x,
            y: actualFrame.origin.y + localRect.origin.y,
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

    func updateHoveredWindow(forAppKitGlobalPoint appKitGlobalPoint: CGPoint) {
        let actualFrame = window?.frame ?? screenFrame
        let localPoint = CGPoint(
            x: appKitGlobalPoint.x - actualFrame.origin.x,
            y: appKitGlobalPoint.y - actualFrame.origin.y
        )
        updateHoveredWindow(localPoint: localPoint)
    }

    private func updateHoveredWindow(localPoint: CGPoint) {
        let next = windowAt(localPoint: localPoint)
        if next?.windowID != hoveredWindow?.windowID {
            hoveredWindow = next
            needsDisplay = true
        }
    }

    private func windowAt(localPoint: CGPoint) -> SCWindow? {
        let actualFrame = window?.frame ?? screenFrame
        let appKitGlobalPoint = CGPoint(
            x: actualFrame.origin.x + localPoint.x,
            y: actualFrame.origin.y + localPoint.y
        )
        let quartzPoint = CGPoint(
            x: appKitGlobalPoint.x,
            y: primaryScreenHeight - appKitGlobalPoint.y
        )
        return candidateWindows.first { window in
            window.frame.contains(quartzPoint)
        }
    }

    private func clampedLocalPoint(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: min(max(0, point.x), bounds.width),
            y: min(max(0, point.y), bounds.height)
        )
    }

    private var desiredCursor: NSCursor {
        isWindowMode ? .pointingHand : .crosshair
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
        let actualFrame = self.window?.frame ?? screenFrame
        let appKitGlobalRect = ScreenCoordinateConverter.quartzGlobalToAppKitGlobal(
            window.frame,
            primaryScreenHeight: primaryScreenHeight
        )
        let localRect = CGRect(
            x: appKitGlobalRect.origin.x - actualFrame.origin.x,
            y: appKitGlobalRect.origin.y - actualFrame.origin.y,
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

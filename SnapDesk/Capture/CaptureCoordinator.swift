import AppKit
import Foundation
import Observation
import ScreenCaptureKit

@Observable
@MainActor
final class CaptureCoordinator {
    let preferences: AppPreferences
    let captureService = ScreenCaptureService()
    private let overlayController = SelectionOverlayController()
    private let countdownHUD = CountdownHUDPanel()
    private let scrollingController = ScrollingCaptureController()

    var isCapturing = false
    var lastErrorMessage: String?
    var showsPermissionPrompt = false
    var latestCapture: CaptureResult?
    var onCaptureCompleted: ((CaptureResult) -> Void)?
    var onPermissionRequired: (() -> Void)?
    var onCaptureError: ((String) -> Void)?

    init(preferences: AppPreferences) {
        self.preferences = preferences
    }

    func performCapture(mode: CaptureMode) {
        guard !isCapturing else { return }
        isCapturing = true

        Task {
            let probeResult = await PermissionService.probeScreenRecordingAccessDetailed()
            switch probeResult {
            case .granted:
                await executeCapture(mode: mode)
            case .denied:
                isCapturing = false
                showsPermissionPrompt = true
                onPermissionRequired?()
            case .transientFailure(let error):
                isCapturing = false
                lastErrorMessage = error.localizedDescription
                onCaptureError?(error.localizedDescription)
            }
        }
    }

    private func executeCapture(mode: CaptureMode) async {
        lastErrorMessage = nil
        defer { isCapturing = false }

        do {
            switch mode {
            case .area:
                let selection = await overlayController.beginSelection(mode: .area)
                try await Task.sleep(for: .milliseconds(60))
                switch selection {
                case .area(let quartzRect, let displayID, let scale):
                    let content = try await captureService.fetchShareableContent()
                    guard let display = content.displays.first(where: { $0.displayID == displayID })
                        ?? content.displays.first else {
                        throw ScreenCaptureError.noDisplayFound
                    }
                    let result = try await captureService.captureArea(
                        quartzGlobalRect: quartzRect,
                        display: display,
                        scaleFactor: scale,
                        showCursor: preferences.showCursorInCaptures,
                        mode: .area
                    )
                    preferences.recordLastArea(CapturedAreaRecord(rect: quartzRect, displayID: display.displayID))
                    deliverCapture(result)
                case .window, .cancelled:
                    return
                }

            case .window:
                let content = try await captureService.fetchShareableContent()
                let ownBundleID = Bundle.main.bundleIdentifier
                let candidates = content.windows.filter { window in
                    guard window.isOnScreen,
                          window.windowLayer == 0,
                          window.frame.width >= 20,
                          window.frame.height >= 20 else {
                        return false
                    }
                    if let ownBundleID, window.owningApplication?.bundleIdentifier == ownBundleID {
                        return false
                    }
                    return true
                }
                let selection = await overlayController.beginSelection(mode: .window(candidates: candidates))
                try await Task.sleep(for: .milliseconds(60))
                switch selection {
                case .window(let scWindow, let scale):
                    let result = try await captureService.captureWindow(
                        scWindow,
                        scaleFactor: scale,
                        includeShadow: preferences.includeWindowShadow,
                        showCursor: preferences.showCursorInCaptures
                    )
                    deliverCapture(result)
                case .area, .cancelled:
                    return
                }

            case .fullScreen:
                let result = try await captureActiveDisplay()
                deliverCapture(result)

            case .repeatLastArea:
                guard let record = preferences.lastCapturedArea else {
                    throw ScreenCaptureError.noPreviousArea
                }
                let result = try await captureService.captureRepeatingArea(
                    record: record,
                    showCursor: preferences.showCursorInCaptures
                )
                deliverCapture(result)

            case .delayed(let seconds):
                let completed = await countdownHUD.runCountdown(seconds: seconds)
                guard completed else { return }
                let result = try await captureActiveDisplay(overrideMode: .delayed(seconds: seconds))
                deliverCapture(result)

            case .scrolling:
                let selection = await overlayController.beginSelection(mode: .area)
                try await Task.sleep(for: .milliseconds(60))
                switch selection {
                case .area(let quartzRect, let displayID, let scale):
                    let content = try await captureService.fetchShareableContent()
                    guard let display = content.displays.first(where: { $0.displayID == displayID })
                        ?? content.displays.first else {
                        throw ScreenCaptureError.noDisplayFound
                    }
                    if let result = await scrollingController.startGuidedCapture(
                        quartzGlobalRect: quartzRect,
                        display: display,
                        scaleFactor: scale,
                        showCursor: preferences.showCursorInCaptures
                    ) {
                        deliverCapture(result)
                    }
                case .window, .cancelled:
                    return
                }
            }
        } catch is CancellationError {
            return
        } catch ScreenCaptureError.captureCancelled {
            return
        } catch {
            if PermissionService.isPermissionDeniedError(error) {
                showsPermissionPrompt = true
                onPermissionRequired?()
            } else {
                lastErrorMessage = error.localizedDescription
                onCaptureError?(error.localizedDescription)
            }
        }
    }

    private func captureActiveDisplay(overrideMode: CaptureMode? = nil) async throws -> CaptureResult {
        let content = try await captureService.fetchShareableContent()
        let activeScreen = screenContainingMouse() ?? NSScreen.main ?? NSScreen.screens.first
        let activeDisplayID = (activeScreen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        guard let display = content.displays.first(where: { $0.displayID == activeDisplayID })
            ?? content.displays.first else {
            throw ScreenCaptureError.noDisplayFound
        }
        let scale = ScreenCaptureService.backingScaleFactor(for: display.displayID)
        let captured = try await captureService.captureFullDisplay(
            display,
            scaleFactor: scale,
            showCursor: preferences.showCursorInCaptures
        )
        if let overrideMode {
            return CaptureResult(
                cgImage: captured.cgImage,
                backingScaleFactor: captured.backingScaleFactor,
                mode: overrideMode,
                capturedAt: captured.capturedAt,
                sourceRect: captured.sourceRect
            )
        }
        return captured
    }

    private func screenContainingMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) }
    }

    private func deliverCapture(_ result: CaptureResult) {
        latestCapture = result
        onCaptureCompleted?(result)
    }
}

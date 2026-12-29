import AppKit
import CoreGraphics
import Foundation
import ScreenCaptureKit

enum ScreenCaptureError: LocalizedError {
    case permissionDenied
    case noDisplayFound
    case noWindowSelected
    case invalidArea
    case captureCancelled
    case noPreviousArea

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Screen Recording permission is required to capture your screen."
        case .noDisplayFound:
            return "No active display could be found for capture."
        case .noWindowSelected:
            return "No window was selected."
        case .invalidArea:
            return "Selected area is too small to capture."
        case .captureCancelled:
            return "Capture was cancelled."
        case .noPreviousArea:
            return "No previous capture area is saved yet. Capture an area first."
        }
    }
}

final class ScreenCaptureService {
    func fetchShareableContent() async throws -> SCShareableContent {
        try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    }

    func captureFullDisplay(
        _ display: SCDisplay,
        scaleFactor: CGFloat,
        showCursor: Bool
    ) async throws -> CaptureResult {
        let content = try await fetchShareableContent()
        let excludedApps = currentAppExcluded(from: content.applications)
        let filter = SCContentFilter(
            display: display,
            excludingApplications: excludedApps,
            exceptingWindows: []
        )

        let config = SCStreamConfiguration()
        config.width = max(1, Int(CGFloat(display.width) * scaleFactor))
        config.height = max(1, Int(CGFloat(display.height) * scaleFactor))
        config.showsCursor = showCursor
        config.scalesToFit = true

        let image = try await SCScreenshotManager.captureImage(
            contentFilter: filter,
            configuration: config
        )
        return CaptureResult(
            cgImage: image,
            backingScaleFactor: scaleFactor,
            mode: .fullScreen,
            sourceRect: display.frame
        )
    }

    func captureArea(
        quartzGlobalRect: CGRect,
        display: SCDisplay,
        scaleFactor: CGFloat,
        showCursor: Bool,
        mode: CaptureMode = .area
    ) async throws -> CaptureResult {
        guard let localRect = ScreenCoordinateConverter.displayLocalSourceRect(
            quartzGlobalRect: quartzGlobalRect,
            displayQuartzFrame: display.frame
        ), localRect.width >= 2, localRect.height >= 2 else {
            throw ScreenCaptureError.invalidArea
        }

        let content = try await fetchShareableContent()
        let excludedApps = currentAppExcluded(from: content.applications)
        let filter = SCContentFilter(
            display: display,
            excludingApplications: excludedApps,
            exceptingWindows: []
        )

        let config = SCStreamConfiguration()
        config.sourceRect = localRect
        config.width = max(1, Int((localRect.width * scaleFactor).rounded()))
        config.height = max(1, Int((localRect.height * scaleFactor).rounded()))
        config.showsCursor = showCursor
        config.scalesToFit = true

        let image = try await SCScreenshotManager.captureImage(
            contentFilter: filter,
            configuration: config
        )
        return CaptureResult(
            cgImage: image,
            backingScaleFactor: scaleFactor,
            mode: mode,
            sourceRect: quartzGlobalRect
        )
    }

    func captureWindow(
        _ window: SCWindow,
        scaleFactor: CGFloat,
        includeShadow: Bool,
        showCursor: Bool
    ) async throws -> CaptureResult {
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        config.width = max(1, Int((window.frame.width * scaleFactor).rounded()))
        config.height = max(1, Int((window.frame.height * scaleFactor).rounded()))
        config.ignoreShadowsSingleWindow = !includeShadow
        config.showsCursor = showCursor
        config.scalesToFit = true

        let image = try await SCScreenshotManager.captureImage(
            contentFilter: filter,
            configuration: config
        )
        return CaptureResult(
            cgImage: image,
            backingScaleFactor: scaleFactor,
            mode: .window,
            sourceRect: window.frame
        )
    }

    func captureRepeatingArea(
        record: CapturedAreaRecord,
        showCursor: Bool
    ) async throws -> CaptureResult {
        let content = try await fetchShareableContent()
        guard let display = content.displays.first(where: { $0.displayID == record.displayID })
            ?? content.displays.first else {
            throw ScreenCaptureError.noDisplayFound
        }
        let scale = Self.backingScaleFactor(for: display.displayID)
        return try await captureArea(
            quartzGlobalRect: record.rect,
            display: display,
            scaleFactor: scale,
            showCursor: showCursor,
            mode: .repeatLastArea
        )
    }

    static func backingScaleFactor(for displayID: CGDirectDisplayID) -> CGFloat {
        for screen in NSScreen.screens {
            if let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
               num.uint32Value == displayID {
                return screen.backingScaleFactor
            }
        }
        return NSScreen.main?.backingScaleFactor ?? 2.0
    }

    static func primaryScreenHeight() -> CGFloat {
        let mainID = CGMainDisplayID()
        if let primary = NSScreen.screens.first(where: {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == mainID
        }) {
            return primary.frame.height
        }
        if let zeroOrigin = NSScreen.screens.first(where: { $0.frame.origin == .zero }) {
            return zeroOrigin.frame.height
        }
        return NSScreen.screens.first?.frame.height ?? 1080
    }

    static func screenUnderMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) }
    }

    static func targetScreen(forQuartzRect quartzRect: CGRect?) -> NSScreen? {
        if let quartzRect, !quartzRect.isNull, !quartzRect.isEmpty {
            let appKitRect = ScreenCoordinateConverter.quartzGlobalToAppKitGlobal(
                quartzRect,
                primaryScreenHeight: primaryScreenHeight()
            )
            let center = CGPoint(x: appKitRect.midX, y: appKitRect.midY)
            if let containing = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
                return containing
            }
            if let intersecting = NSScreen.screens
                .map({ screen in (screen, screen.frame.intersection(appKitRect)) })
                .filter({ !$0.1.isNull && !$0.1.isEmpty })
                .max(by: { ($0.1.width * $0.1.height) < ($1.1.width * $1.1.height) })?
                .0 {
                return intersecting
            }
        }
        return screenUnderMouse() ?? NSScreen.main ?? NSScreen.screens.first
    }

    private func currentAppExcluded(from apps: [SCRunningApplication]) -> [SCRunningApplication] {
        guard let bundleID = Bundle.main.bundleIdentifier else { return [] }
        return apps.filter { $0.bundleIdentifier == bundleID }
    }
}

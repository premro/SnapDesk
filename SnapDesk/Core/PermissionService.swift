import AppKit
import CoreGraphics
import Foundation
import ScreenCaptureKit

enum SnapDeskPermission: String, CaseIterable, Identifiable, Sendable {
    case screenRecording
    case folderAccess
    case loginItem

    var id: String { rawValue }

    var title: String {
        switch self {
        case .screenRecording:
            return "Screen Recording"
        case .folderAccess:
            return "User-Selected Folder Access"
        case .loginItem:
            return "Login Item (Optional)"
        }
    }

    var explanation: String {
        switch self {
        case .screenRecording:
            return "Required to capture screen areas, windows, full displays, and guided scrolling captures via ScreenCaptureKit. Images never leave your Mac."
        case .folderAccess:
            return "Requested only when you choose a Default Save Folder or save/import an image via macOS Open/Save dialogs."
        case .loginItem:
            return "Requested only if you enable Launch at Login in Settings so SnapDesk opens automatically in your menu bar."
        }
    }

    var systemIconName: String {
        switch self {
        case .screenRecording:
            return "rectangle.dashed.badge.record"
        case .folderAccess:
            return "folder.badge.gearshape"
        case .loginItem:
            return "power.circle"
        }
    }
}

enum ScreenRecordingProbeResult {
    case granted
    case denied
    case transientFailure(Error)
}

enum PermissionService {
    static func hasScreenRecordingPermission() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    static func probeScreenRecordingAccessDetailed() async -> ScreenRecordingProbeResult {
        if CGPreflightScreenCaptureAccess() {
            return .granted
        }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first else {
                return .denied
            }
            let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
            let config = SCStreamConfiguration()
            config.width = 2
            config.height = 2
            config.scalesToFit = true
            _ = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            return .granted
        } catch {
            if isPermissionDeniedError(error) || !CGPreflightScreenCaptureAccess() {
                return .denied
            }
            return .transientFailure(error)
        }
    }

    static func probeScreenRecordingAccess() async -> Bool {
        switch await probeScreenRecordingAccessDetailed() {
        case .granted:
            return true
        case .denied, .transientFailure:
            return false
        }
    }

    static func isPermissionDeniedError(_ error: Error) -> Bool {
        let nsError = error as NSError
        return nsError.domain == SCStreamErrorDomain && nsError.code == SCStreamError.userDeclined.rawValue
    }

    @discardableResult
    static func requestScreenRecordingPermission() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    static func openScreenRecordingSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    @MainActor
    static func relaunchApplication() {
        let bundleURL = Bundle.main.bundleURL
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: bundleURL, configuration: config) { _, _ in
            Task { @MainActor in
                NSApp.terminate(nil)
            }
        }
    }
}

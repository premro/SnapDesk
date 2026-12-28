import AppKit
import CoreGraphics
import SwiftUI

@MainActor
@Observable
final class SnapDeskAppController {
    let preferences: AppPreferences
    let hotkeyManager: HotkeyManager
    let captureCoordinator: CaptureCoordinator
    let windowManager: AppWindowManager
    let clipboardHistoryStore: ClipboardHistoryStore
    let colorPickerState = ColorPickerState()
    let pinnedWindowManager = PinnedWindowManager()
    let thumbnailHUD = ThumbnailHUDPanel()

    init() {
        let prefs = AppPreferences()
        let hotkeys = HotkeyManager()
        let coordinator = CaptureCoordinator(preferences: prefs)
        let windows = AppWindowManager()
        let clipboardStore = ClipboardHistoryStore(isMonitoringEnabled: prefs.clipboardHistoryEnabled)

        self.preferences = prefs
        self.hotkeyManager = hotkeys
        self.captureCoordinator = coordinator
        self.windowManager = windows
        self.clipboardHistoryStore = clipboardStore

        hotkeys.registerAll(bindings: prefs.hotkeys)
        hotkeys.onActionTriggered = { [weak self] action in
            self?.handleHotkey(action)
        }

        coordinator.onPermissionRequired = { [weak self] in
            self?.windowManager.showPermissions()
        }

        coordinator.onCaptureError = { [weak self] message in
            self?.windowManager.showCaptureErrorAlert(message)
        }

        coordinator.onCaptureCompleted = { [weak self] result in
            guard let self else { return }
            if self.preferences.autoCopyAfterCapture {
                ExportService.copyImageToClipboard(result.cgImage, pointSize: result.pointSize)
                if self.preferences.clipboardHistoryEnabled {
                    self.clipboardHistoryStore.recordImage(result.cgImage)
                }
            }

            if self.preferences.openEditorAfterCapture {
                self.thumbnailHUD.dismiss()
                self.openEditor(for: result, initialStatusMessage: self.preferences.autoCopyAfterCapture ? "Copied to clipboard" : nil)
            } else if self.preferences.showFloatingThumbnail {
                self.thumbnailHUD.show(
                    capture: result,
                    preferences: self.preferences,
                    didAutoCopy: self.preferences.autoCopyAfterCapture,
                    onEdit: {
                        self.openEditor(
                            for: result,
                            initialStatusMessage: self.preferences.autoCopyAfterCapture ? "Copied to clipboard" : nil
                        )
                    },
                    onPin: {
                        self.pinnedWindowManager.pin(result)
                    },
                    onOCR: {
                        Task {
                            if let text = try? await VisionAnalyzer.recognizeText(in: result.cgImage) {
                                VisionAnalyzer.copyToClipboard(text)
                            }
                        }
                    }
                )
            }
        }

        handleLaunchArguments()
        _ = LaunchAtLoginService.syncOnAppLaunch(preferences: prefs)
    }

    func openEditor(for result: CaptureResult, initialStatusMessage: String? = nil) {
        windowManager.showEditor(
            for: result,
            preferences: preferences,
            clipboardHistoryStore: clipboardHistoryStore,
            initialStatusMessage: initialStatusMessage,
            onPin: { [weak self] pinnedResult in
                self?.pinnedWindowManager.pin(pinnedResult)
            }
        )
    }

    func openClipboardHistoryWindow() {
        windowManager.showClipboardHistory(
            store: clipboardHistoryStore,
            onOpenImageInEditor: { [weak self] cgImage in
                guard let self else { return }
                let scale = NSScreen.main?.backingScaleFactor ?? 2.0
                let result = CaptureResult(cgImage: cgImage, backingScaleFactor: scale, mode: .area)
                self.openEditor(for: result)
            }
        )
    }

    func handleHotkey(_ action: HotkeyAction) {
        switch action {
        case .captureArea:
            captureCoordinator.performCapture(mode: .area)
        case .captureWindow:
            captureCoordinator.performCapture(mode: .window)
        case .captureFullScreen:
            captureCoordinator.performCapture(mode: .fullScreen)
        case .repeatLastArea:
            captureCoordinator.performCapture(mode: .repeatLastArea)
        case .delayedCapture:
            captureCoordinator.performCapture(mode: .delayed(seconds: preferences.delayedCaptureSeconds))
        case .scrollingCapture:
            captureCoordinator.performCapture(mode: .scrolling)
        case .colorPicker:
            windowManager.showColorTools(state: colorPickerState)
            colorPickerState.pickFromScreen()
        }
    }

    private func handleLaunchArguments() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--uitest-about") {
            DispatchQueue.main.async { self.windowManager.showAbout() }
        } else if args.contains("--uitest-settings") {
            DispatchQueue.main.async {
                self.windowManager.showSettings(
                    preferences: self.preferences,
                    hotkeyManager: self.hotkeyManager,
                    clipboardHistoryStore: self.clipboardHistoryStore
                )
            }
        } else if args.contains("--uitest-permissions") {
            DispatchQueue.main.async { self.windowManager.showPermissions() }
        } else if args.contains("--uitest-editor") {
            DispatchQueue.main.async {
                if let sample = Self.makeSampleCaptureResult() {
                    self.captureCoordinator.latestCapture = sample
                    self.openEditor(for: sample)
                }
            }
        } else if args.contains("--uitest-pixeltools") {
            DispatchQueue.main.async {
                self.windowManager.showColorTools(state: self.colorPickerState)
            }
        } else if args.contains("--uitest-clipboard") {
            DispatchQueue.main.async {
                self.openClipboardHistoryWindow()
            }
        }
    }

    private static func makeSampleCaptureResult() -> CaptureResult? {
        let width = 640
        let height = 400
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.setFillColor(CGColor(red: 0.16, green: 0.24, blue: 0.42, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(CGColor(red: 0.94, green: 0.96, blue: 0.99, alpha: 1.0))
        ctx.fill(CGRect(x: 40, y: 40, width: width - 80, height: height - 80))
        guard let img = ctx.makeImage() else { return nil }
        return CaptureResult(cgImage: img, backingScaleFactor: 2.0, mode: .area)
    }
}

@main
struct SnapDeskApp: App {
    @State private var controller = SnapDeskAppController()

    var body: some Scene {
        MenuBarExtra {
            MenuBarMenuView(
                preferences: controller.preferences,
                captureCoordinator: controller.captureCoordinator,
                clipboardHistoryStore: controller.clipboardHistoryStore,
                onOpenPreview: {
                    if let latest = controller.captureCoordinator.latestCapture {
                        controller.openEditor(for: latest)
                    }
                },
                onOpenClipboardHistory: {
                    controller.openClipboardHistoryWindow()
                },
                onOpenColorTools: {
                    controller.windowManager.showColorTools(state: controller.colorPickerState)
                },
                onOpenSettings: {
                    controller.windowManager.showSettings(
                        preferences: controller.preferences,
                        hotkeyManager: controller.hotkeyManager,
                        clipboardHistoryStore: controller.clipboardHistoryStore
                    )
                },
                onOpenPermissions: {
                    controller.windowManager.showPermissions()
                },
                onOpenAbout: {
                    controller.windowManager.showAbout()
                }
            )
            .onChange(of: controller.captureCoordinator.showsPermissionPrompt) { _, shouldShow in
                if shouldShow {
                    controller.captureCoordinator.showsPermissionPrompt = false
                    controller.windowManager.showPermissions()
                }
            }
        } label: {
            Image(systemName: "viewfinder")
                .accessibilityLabel("SnapDesk")
        }

        MenuBarExtra(
            isInserted: Binding(
                get: { controller.preferences.clipboardHistoryEnabled },
                set: { controller.preferences.clipboardHistoryEnabled = $0 }
            )
        ) {
            ClipboardMenuBarView(
                store: controller.clipboardHistoryStore,
                onOpenFullHistory: {
                    controller.openClipboardHistoryWindow()
                },
                onOpenImageInEditor: { cgImage in
                    let scale = NSScreen.main?.backingScaleFactor ?? 2.0
                    let result = CaptureResult(cgImage: cgImage, backingScaleFactor: scale, mode: .area)
                    controller.openEditor(for: result)
                },
                onOpenSettings: {
                    controller.windowManager.showSettings(
                        preferences: controller.preferences,
                        hotkeyManager: controller.hotkeyManager,
                        clipboardHistoryStore: controller.clipboardHistoryStore
                    )
                }
            )
        } label: {
            Image(systemName: "paperclip")
                .accessibilityLabel("SnapDesk Clipboard")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(
                preferences: controller.preferences,
                hotkeyManager: controller.hotkeyManager,
                clipboardHistoryStore: controller.clipboardHistoryStore
            )
        }
    }
}

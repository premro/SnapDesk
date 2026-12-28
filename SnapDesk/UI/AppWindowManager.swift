import AppKit
import CoreGraphics
import SwiftUI

@MainActor
final class AppWindowManager: NSObject, NSWindowDelegate {
    private var aboutWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var permissionsWindow: NSWindow?
    private var editorWindow: NSWindow?
    private var colorToolsWindow: NSWindow?
    private var clipboardHistoryWindow: NSWindow?

    private var isUITesting: Bool {
        ProcessInfo.processInfo.arguments.contains { $0.hasPrefix("--uitest-") }
    }

    func showAbout() {
        if let aboutWindow {
            activateAndShow(aboutWindow)
            return
        }
        let window = makeWindow(
            title: "About SnapDesk",
            identifier: "about-window",
            styleMask: [.titled, .closable],
            rootView: AboutView()
        )
        aboutWindow = window
        activateAndShow(window)
    }

    func showSettings(
        preferences: AppPreferences,
        hotkeyManager: HotkeyManager,
        clipboardHistoryStore: ClipboardHistoryStore? = nil
    ) {
        if let settingsWindow {
            settingsWindow.contentViewController = NSHostingController(
                rootView: SettingsView(
                    preferences: preferences,
                    hotkeyManager: hotkeyManager,
                    clipboardHistoryStore: clipboardHistoryStore
                )
            )
            activateAndShow(settingsWindow)
            return
        }
        let window = makeWindow(
            title: "SnapDesk Settings",
            identifier: "settings-window",
            styleMask: [.titled, .closable],
            rootView: SettingsView(
                preferences: preferences,
                hotkeyManager: hotkeyManager,
                clipboardHistoryStore: clipboardHistoryStore
            )
        )
        settingsWindow = window
        activateAndShow(window)
    }

    func showPermissions() {
        if let permissionsWindow {
            activateAndShow(permissionsWindow)
            return
        }
        let window = makeWindow(
            title: "SnapDesk Permissions",
            identifier: "permissions-window",
            styleMask: [.titled, .closable],
            rootView: PermissionsGuideView()
        )
        permissionsWindow = window
        activateAndShow(window)
    }

    func showClipboardHistory(
        store: ClipboardHistoryStore,
        onOpenImageInEditor: ((CGImage) -> Void)? = nil
    ) {
        let rootView = ClipboardHistoryView(
            store: store,
            onOpenImageInEditor: onOpenImageInEditor
        )
        if let clipboardHistoryWindow {
            clipboardHistoryWindow.contentViewController = NSHostingController(rootView: rootView)
            activateAndShow(clipboardHistoryWindow)
            return
        }
        let window = makeWindow(
            title: "SnapDesk Clipboard History",
            identifier: "clipboard-history-window",
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            rootView: rootView
        )
        window.setContentSize(NSSize(width: 420, height: 520))
        window.center()
        clipboardHistoryWindow = window
        activateAndShow(window)
    }

    func showEditor(
        for captureResult: CaptureResult,
        preferences: AppPreferences,
        clipboardHistoryStore: ClipboardHistoryStore? = nil,
        initialStatusMessage: String? = nil,
        onPin: ((CaptureResult) -> Void)? = nil
    ) {
        let viewModel = EditorViewModel(
            captureResult: captureResult,
            clipboardHistoryStore: clipboardHistoryStore,
            initialStatusMessage: initialStatusMessage
        )
        if let editorWindow {
            let editorView = EditorWindowView(
                viewModel: viewModel,
                preferences: preferences,
                onPin: onPin,
                onClose: { [weak editorWindow] in
                    editorWindow?.close()
                }
            )
            editorWindow.contentViewController = NSHostingController(rootView: editorView)
            if editorWindow.frame.width < 1040 || editorWindow.frame.height < 620 {
                editorWindow.setContentSize(NSSize(width: 1140, height: 720))
                editorWindow.center()
            }
            activateAndShow(editorWindow)
            return
        }
        let window = makeWindow(
            title: "SnapDesk Editor",
            identifier: "editor-window",
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            rootView: EmptyView()
        )
        let editorView = EditorWindowView(
            viewModel: viewModel,
            preferences: preferences,
            onPin: onPin,
            onClose: { [weak window] in
                window?.close()
            }
        )
        window.contentViewController = NSHostingController(rootView: editorView)
        window.setContentSize(NSSize(width: 1140, height: 720))
        window.center()
        editorWindow = window
        activateAndShow(window)
    }

    func showColorTools(state: ColorPickerState) {
        if let colorToolsWindow {
            activateAndShow(colorToolsWindow)
            return
        }
        let view = ColorAndContrastView(state: state)
            .padding(18)
            .frame(width: 320)
        let window = makeWindow(
            title: "SnapDesk Color & Contrast",
            identifier: "color-tools-window",
            styleMask: [.titled, .closable],
            rootView: view
        )
        colorToolsWindow = window
        activateAndShow(window)
    }

    func showCaptureErrorAlert(_ message: String) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "SnapDesk Capture Failed"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
        updateActivationPolicyIfNeeded()
    }

    private func makeWindow<Content: View>(
        title: String,
        identifier: String,
        styleMask: NSWindow.StyleMask,
        rootView: Content
    ) -> NSWindow {
        let hosting = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hosting)
        window.title = title
        window.setFrameAutosaveName(identifier)
        window.styleMask = styleMask
        window.isReleasedWhenClosed = false
        window.identifier = NSUserInterfaceItemIdentifier(identifier)
        window.delegate = self
        window.center()
        return window
    }

    private func activateAndShow(_ window: NSWindow) {
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        window.deminiaturize(nil)
        NSRunningApplication.current.activate(options: [.activateAllWindows])
        NSApp.activate(ignoringOtherApps: true)
        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.updateActivationPolicyIfNeeded()
        }
    }

    private func updateActivationPolicyIfNeeded() {
        guard !isUITesting else { return }
        let anyVisible = [
            aboutWindow,
            settingsWindow,
            permissionsWindow,
            editorWindow,
            colorToolsWindow,
            clipboardHistoryWindow
        ]
        .compactMap { $0 }
        .contains { $0.isVisible }
        if !anyVisible && NSApp.activationPolicy() == .regular {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}

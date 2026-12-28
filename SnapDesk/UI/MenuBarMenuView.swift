import AppKit
import SwiftUI

struct MenuBarMenuView: View {
    let preferences: AppPreferences
    let captureCoordinator: CaptureCoordinator
    let clipboardHistoryStore: ClipboardHistoryStore
    let onOpenPreview: () -> Void
    let onOpenClipboardHistory: () -> Void
    let onOpenColorTools: () -> Void
    let onOpenSettings: () -> Void
    let onOpenPermissions: () -> Void
    let onOpenAbout: () -> Void

    private func labelText(_ title: String, action: HotkeyAction) -> String {
        if let shortcut = preferences.hotkeys[action] {
            return "\(title) (\(shortcut.displayString))"
        }
        return title
    }

    var body: some View {
        Group {
            Button {
                captureCoordinator.performCapture(mode: .area)
            } label: {
                Label(labelText("Capture Area", action: .captureArea), systemImage: "crop")
            }
            .disabled(captureCoordinator.isCapturing)

            Button {
                captureCoordinator.performCapture(mode: .window)
            } label: {
                Label(labelText("Capture Window", action: .captureWindow), systemImage: "macwindow")
            }
            .disabled(captureCoordinator.isCapturing)

            Button {
                captureCoordinator.performCapture(mode: .fullScreen)
            } label: {
                Label(labelText("Capture Full Screen", action: .captureFullScreen), systemImage: "rectangle.inset.filled")
            }
            .disabled(captureCoordinator.isCapturing)

            Button {
                captureCoordinator.performCapture(mode: .repeatLastArea)
            } label: {
                Label(labelText("Repeat Last Area", action: .repeatLastArea), systemImage: "arrow.clockwise")
            }
            .disabled(captureCoordinator.isCapturing || preferences.lastCapturedArea == nil)

            Menu(labelText("Delayed Capture", action: .delayedCapture)) {
                ForEach([3, 5, 10], id: \.self) { seconds in
                    Button("Capture in \(seconds) seconds") {
                        captureCoordinator.performCapture(mode: .delayed(seconds: seconds))
                    }
                }
            }
            .disabled(captureCoordinator.isCapturing)

            Button {
                captureCoordinator.performCapture(mode: .scrolling)
            } label: {
                Label(labelText("Scrolling Capture (Guided)", action: .scrollingCapture), systemImage: "scroll")
            }
            .disabled(captureCoordinator.isCapturing)

            Divider()

            if captureCoordinator.latestCapture != nil {
                Button {
                    onOpenPreview()
                } label: {
                    Label("Open Latest Capture…", systemImage: "photo")
                }
            }

            Button {
                onOpenClipboardHistory()
            } label: {
                Label(
                    "Clipboard History… (\(clipboardHistoryStore.items.count))",
                    systemImage: "list.clipboard"
                )
            }

            Divider()

            if let error = captureCoordinator.lastErrorMessage {
                Text("Error: \(error)")
                    .font(.caption)
                Divider()
            }

            Button("Color & Contrast Checker…") {
                onOpenColorTools()
            }

            Button("Settings & Hotkeys…") {
                onOpenSettings()
            }

            Button("Permissions…") {
                onOpenPermissions()
            }

            Button("About SnapDesk") {
                onOpenAbout()
            }

            Divider()

            Text("Created by Prem")
                .font(.caption)

            Button("Quit SnapDesk") {
                NSApp.terminate(nil)
            }
        }
    }
}

import AppKit
import SwiftUI

struct SettingsView: View {
    @Bindable var preferences: AppPreferences
    let hotkeyManager: HotkeyManager
    var clipboardHistoryStore: ClipboardHistoryStore? = nil

    @State private var launchAtLogin = LaunchAtLoginService.isEnabled
    @State private var loginStatusMessage = LaunchAtLoginService.statusDescription

    var body: some View {
        TabView {
            generalTab
                .tabItem {
                    Label("General", systemImage: "gearshape")
                }

            exportTab
                .tabItem {
                    Label("Export", systemImage: "square.and.arrow.down")
                }

            hotkeysTab
                .tabItem {
                    Label("Hotkeys", systemImage: "keyboard")
                }

            PermissionsGuideView()
                .tabItem {
                    Label("Permissions", systemImage: "hand.raised")
                }

            securityTab
                .tabItem {
                    Label("Security", systemImage: "lock.shield")
                }
        }
        .frame(width: 560, height: 450)
    }

    private var generalTab: some View {
        Form {
            Section("Capture") {
                Picker("Delayed Capture Countdown", selection: $preferences.delayedCaptureSeconds) {
                    Text("3 seconds").tag(3)
                    Text("5 seconds").tag(5)
                    Text("10 seconds").tag(10)
                }
                Toggle("Show cursor in screenshots", isOn: $preferences.showCursorInCaptures)
                Toggle("Include drop shadow on window captures", isOn: $preferences.includeWindowShadow)
                Toggle("Copy screenshot automatically to clipboard", isOn: $preferences.autoCopyAfterCapture)
                Toggle("Open full editor immediately after capture", isOn: $preferences.openEditorAfterCapture)
                Toggle("Show floating thumbnail card after capture", isOn: $preferences.showFloatingThumbnail)
                Toggle("Keep offline Clipboard History (15 recent, 5 pinned)", isOn: $preferences.clipboardHistoryEnabled)
                    .onChange(of: preferences.clipboardHistoryEnabled) { _, enabled in
                        clipboardHistoryStore?.isMonitoringEnabled = enabled
                    }
            }

            Section("Startup") {
                Toggle("Launch SnapDesk at Login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        preferences.launchAtLoginPreferred = enabled
                        if let error = LaunchAtLoginService.setEnabled(enabled) {
                            loginStatusMessage = error.localizedDescription
                            launchAtLogin = LaunchAtLoginService.isEnabled
                        } else {
                            loginStatusMessage = LaunchAtLoginService.statusDescription
                        }
                    }

                HStack {
                    Text(loginStatusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Open Login Items…") {
                        LaunchAtLoginService.openSystemLoginItemsSettings()
                    }
                    .controlSize(.small)
                }
            }

            Section("Last Captured Area") {
                if let area = preferences.lastCapturedArea {
                    Text("Saved region: \(Int(area.rect.width)) × \(Int(area.rect.height)) pt on display \(area.displayID)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("No area captured yet.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .padding()
        .onAppear {
            launchAtLogin = LaunchAtLoginService.isEnabled
            loginStatusMessage = LaunchAtLoginService.statusDescription
        }
    }

    private var exportTab: some View {
        Form {
            Section("File Format") {
                Picker("Default Export Format", selection: $preferences.exportFormat) {
                    ForEach(ExportImageFormat.allCases) { format in
                        Text(format.rawValue).tag(format)
                    }
                }
                .pickerStyle(.segmented)

                if preferences.exportFormat == .jpeg {
                    HStack {
                        Text("JPEG Quality")
                        Slider(value: $preferences.jpegQuality, in: 0.3...1.0)
                        Text("\(Int((preferences.jpegQuality * 100).rounded()))%")
                            .font(.caption.monospacedDigit())
                            .frame(width: 40)
                    }
                }
            }

            Section("Filename Template") {
                TextField("SnapDesk {date} {time}", text: $preferences.filenameTemplate)
                    .textFieldStyle(.roundedBorder)
                Text("Tokens: {date}, {time}, {datetime}, {mode}, {width}, {height}, {n}")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                let preview = FilenameTemplateEngine.render(
                    template: preferences.filenameTemplate,
                    mode: .area,
                    pixelSize: CGSize(width: 1280, height: 800)
                )
                Text("Preview: \(preview).\(preferences.exportFormat.fileExtension)")
                    .font(.caption.monospaced())
                    .foregroundStyle(.teal)
            }

            Section("Default Save Folder") {
                Text(preferences.defaultFolderDisplayName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                HStack {
                    Button("Choose Folder…") {
                        ExportService.chooseDefaultFolder(preferences: preferences)
                    }
                    if preferences.defaultFolderBookmark != nil {
                        Button("Clear") {
                            ExportService.clearDefaultFolder(preferences: preferences)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private var hotkeysTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Global shortcuts work from any app inside the App Sandbox without requiring Accessibility permission.")
                .font(.caption)
                .foregroundStyle(.secondary)

            List {
                ForEach(HotkeyAction.allCases) { action in
                    let shortcut = preferences.hotkeys[action]
                    let conflicts = shortcut.map {
                        HotkeyConflictDetector.conflicts(
                            for: $0,
                            action: action,
                            allBindings: preferences.hotkeys,
                            registrationStatus: hotkeyManager.registrationStatuses[action]
                        )
                    } ?? []

                    HStack(alignment: .center) {
                        Text(action.title)
                            .font(.body)
                        Spacer()
                        HotkeyRecorderView(
                            shortcut: shortcut,
                            conflicts: conflicts,
                            onRecord: { newShortcut in
                                preferences.hotkeys[action] = newShortcut
                                hotkeyManager.registerAll(bindings: preferences.hotkeys)
                            },
                            onClear: {
                                preferences.hotkeys.removeValue(forKey: action)
                                hotkeyManager.registerAll(bindings: preferences.hotkeys)
                            }
                        )
                    }
                    .padding(.vertical, 2)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))

            HStack {
                Text("Want ⌘⇧4 like macOS/Shottr? Disable macOS's built-in Screenshots shortcuts in Keyboard Shortcuts first, then record ⌘⇧4 above.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Keyboard Shortcuts…") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension?Shortcuts") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .controlSize(.small)
                Button("Reset to Defaults") {
                    preferences.resetHotkeysToDefaults()
                    hotkeyManager.registerAll(bindings: preferences.hotkeys)
                }
            }
        }
        .padding(20)
    }

    private var securityTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("100% Offline & Sandboxed", systemImage: "checkmark.shield.fill")
                .font(.headline)
                .foregroundStyle(.teal)

            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    securityRow("App Sandbox", "Enabled — isolated container with user-selected file access only.")
                    securityRow("Hardened Runtime", "Enabled — library validation and runtime protections active.")
                    securityRow("Network Entitlements", "None — zero uploads, telemetry, analytics, or update checks.")
                    securityRow("Export Privacy", "Blur & pixelate are rasterized irreversibly; image metadata is stripped.")
                    securityRow("Clipboard History", "Offline & sandboxed (15 recent, 5 pinned); password-manager concealed items are ignored.")
                }
                .padding(6)
            }

            Spacer()
            Text("Created by Prem")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
    }

    private func securityRow(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

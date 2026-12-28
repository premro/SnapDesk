import Foundation
import Observation

@Observable
@MainActor
final class AppPreferences {
    private let defaults: UserDefaults
    private let lastAreaStore: LastAreaStore

    var delayedCaptureSeconds: Int {
        didSet { defaults.set(delayedCaptureSeconds, forKey: Keys.delayedCaptureSeconds) }
    }

    var showCursorInCaptures: Bool {
        didSet { defaults.set(showCursorInCaptures, forKey: Keys.showCursorInCaptures) }
    }

    var includeWindowShadow: Bool {
        didSet { defaults.set(includeWindowShadow, forKey: Keys.includeWindowShadow) }
    }

    var showFloatingThumbnail: Bool {
        didSet { defaults.set(showFloatingThumbnail, forKey: Keys.showFloatingThumbnail) }
    }

    var openEditorAfterCapture: Bool {
        didSet { defaults.set(openEditorAfterCapture, forKey: Keys.openEditorAfterCapture) }
    }

    var autoCopyAfterCapture: Bool {
        didSet { defaults.set(autoCopyAfterCapture, forKey: Keys.autoCopyAfterCapture) }
    }

    var clipboardHistoryEnabled: Bool {
        didSet { defaults.set(clipboardHistoryEnabled, forKey: Keys.clipboardHistoryEnabled) }
    }

    var launchAtLoginPreferred: Bool {
        didSet { defaults.set(launchAtLoginPreferred, forKey: Keys.launchAtLoginPreferred) }
    }

    var exportFormat: ExportImageFormat {
        didSet { defaults.set(exportFormat.rawValue, forKey: Keys.exportFormat) }
    }

    var jpegQuality: Double {
        didSet { defaults.set(jpegQuality, forKey: Keys.jpegQuality) }
    }

    var filenameTemplate: String {
        didSet { defaults.set(filenameTemplate, forKey: Keys.filenameTemplate) }
    }

    var defaultFolderBookmark: Data? {
        didSet { defaults.set(defaultFolderBookmark, forKey: Keys.defaultFolderBookmark) }
    }

    var defaultFolderDisplayName: String {
        didSet { defaults.set(defaultFolderDisplayName, forKey: Keys.defaultFolderDisplayName) }
    }

    var hotkeys: [HotkeyAction: KeyShortcut] {
        didSet { persistHotkeys() }
    }

    var lastCapturedArea: CapturedAreaRecord?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.lastAreaStore = LastAreaStore(defaults: defaults)

        let savedDelay = defaults.integer(forKey: Keys.delayedCaptureSeconds)
        self.delayedCaptureSeconds = savedDelay > 0 ? savedDelay : 5

        self.showCursorInCaptures = defaults.object(forKey: Keys.showCursorInCaptures) as? Bool ?? false
        self.includeWindowShadow = defaults.object(forKey: Keys.includeWindowShadow) as? Bool ?? true
        self.showFloatingThumbnail = defaults.object(forKey: Keys.showFloatingThumbnail) as? Bool ?? true
        self.openEditorAfterCapture = defaults.object(forKey: Keys.openEditorAfterCapture) as? Bool ?? false
        self.autoCopyAfterCapture = defaults.object(forKey: Keys.autoCopyAfterCapture) as? Bool ?? true
        self.clipboardHistoryEnabled = defaults.object(forKey: Keys.clipboardHistoryEnabled) as? Bool ?? true
        self.launchAtLoginPreferred = defaults.object(forKey: Keys.launchAtLoginPreferred) as? Bool ?? true

        if let formatRaw = defaults.string(forKey: Keys.exportFormat),
           let format = ExportImageFormat(rawValue: formatRaw) {
            self.exportFormat = format
        } else {
            self.exportFormat = .png
        }

        let savedQuality = defaults.object(forKey: Keys.jpegQuality) as? Double ?? 0.90
        self.jpegQuality = min(1.0, max(0.1, savedQuality))

        self.filenameTemplate = defaults.string(forKey: Keys.filenameTemplate) ?? "SnapDesk {date} {time}"
        self.defaultFolderBookmark = defaults.data(forKey: Keys.defaultFolderBookmark)
        self.defaultFolderDisplayName = defaults.string(forKey: Keys.defaultFolderDisplayName) ?? "Not configured (asks on save)"
        self.lastCapturedArea = lastAreaStore.load()
        self.hotkeys = Self.loadHotkeys(from: defaults)
    }

    func recordLastArea(_ record: CapturedAreaRecord) {
        lastCapturedArea = record
        lastAreaStore.save(record)
    }

    func resetHotkeysToDefaults() {
        hotkeys = HotkeyAction.defaultShortcuts
    }

    private func persistHotkeys() {
        var encodedMap: [String: KeyShortcut] = [:]
        for (action, shortcut) in hotkeys {
            encodedMap[action.rawValue] = shortcut
        }
        if let data = try? JSONEncoder().encode(encodedMap) {
            defaults.set(data, forKey: Keys.hotkeys)
        }
    }

    private static func loadHotkeys(from defaults: UserDefaults) -> [HotkeyAction: KeyShortcut] {
        var result = HotkeyAction.defaultShortcuts
        guard let data = defaults.data(forKey: Keys.hotkeys),
              let decoded = try? JSONDecoder().decode([String: KeyShortcut].self, from: data) else {
            return result
        }
        for (rawKey, shortcut) in decoded {
            if let action = HotkeyAction(rawValue: rawKey) {
                result[action] = shortcut
            }
        }
        return result
    }

    private enum Keys {
        static let delayedCaptureSeconds = "snapdesk.delayedCaptureSeconds"
        static let showCursorInCaptures = "snapdesk.showCursorInCaptures"
        static let includeWindowShadow = "snapdesk.includeWindowShadow"
        static let showFloatingThumbnail = "snapdesk.showFloatingThumbnail"
        static let openEditorAfterCapture = "snapdesk.openEditorAfterCapture"
        static let autoCopyAfterCapture = "snapdesk.autoCopyAfterCapture"
        static let clipboardHistoryEnabled = "snapdesk.clipboardHistoryEnabled"
        static let launchAtLoginPreferred = "snapdesk.launchAtLoginPreferred"
        static let exportFormat = "snapdesk.exportFormat"
        static let jpegQuality = "snapdesk.jpegQuality"
        static let filenameTemplate = "snapdesk.filenameTemplate"
        static let defaultFolderBookmark = "snapdesk.defaultFolderBookmark"
        static let defaultFolderDisplayName = "snapdesk.defaultFolderDisplayName"
        static let hotkeys = "snapdesk.hotkeys"
    }
}

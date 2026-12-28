import Carbon.HIToolbox
import Foundation

enum HotkeyConflict: Equatable, Identifiable, Sendable {
    case duplicateAction(HotkeyAction)
    case systemReserved(String)
    case registrationFailed(OSStatus)

    var id: String {
        switch self {
        case .duplicateAction(let action):
            return "dup-\(action.rawValue)"
        case .systemReserved(let label):
            return "sys-\(label)"
        case .registrationFailed(let status):
            return "err-\(status)"
        }
    }

    var message: String {
        switch self {
        case .duplicateAction(let action):
            return "Conflicts with SnapDesk's \"\(action.title)\" shortcut."
        case .systemReserved(let description):
            return "Conflicts with macOS shortcut (\(description))."
        case .registrationFailed(let status):
            return "macOS could not register this global shortcut (OSStatus \(status))."
        }
    }
}

enum HotkeyConflictDetector {
    static let reservedSystemShortcuts: [KeyShortcut: String] = [
        KeyShortcut(keyCode: UInt32(kVK_ANSI_3), modifiers: [.command, .shift]): "Save picture of screen as file",
        KeyShortcut(keyCode: UInt32(kVK_ANSI_3), modifiers: [.command, .control, .shift]): "Copy picture of screen to clipboard",
        KeyShortcut(keyCode: UInt32(kVK_ANSI_4), modifiers: [.command, .shift]): "Save picture of selected area as file",
        KeyShortcut(keyCode: UInt32(kVK_ANSI_4), modifiers: [.command, .control, .shift]): "Copy picture of selected area to clipboard",
        KeyShortcut(keyCode: UInt32(kVK_ANSI_5), modifiers: [.command, .shift]): "macOS Screenshot & Recording toolbar",
        KeyShortcut(keyCode: UInt32(kVK_Space), modifiers: [.command]): "Spotlight Search",
        KeyShortcut(keyCode: UInt32(kVK_Space), modifiers: [.command, .option]): "Finder Search window",
        KeyShortcut(keyCode: UInt32(kVK_Tab), modifiers: [.command]): "App Switcher",
        KeyShortcut(keyCode: UInt32(kVK_ANSI_Q), modifiers: [.command]): "Quit Frontmost App",
        KeyShortcut(keyCode: UInt32(kVK_ANSI_W), modifiers: [.command]): "Close Frontmost Window",
        KeyShortcut(keyCode: UInt32(kVK_ANSI_H), modifiers: [.command]): "Hide Frontmost App",
        KeyShortcut(keyCode: UInt32(kVK_ANSI_M), modifiers: [.command]): "Minimize Window",
        KeyShortcut(keyCode: UInt32(kVK_ANSI_C), modifiers: [.command]): "System Copy",
        KeyShortcut(keyCode: UInt32(kVK_ANSI_V), modifiers: [.command]): "System Paste",
        KeyShortcut(keyCode: UInt32(kVK_ANSI_X), modifiers: [.command]): "System Cut",
        KeyShortcut(keyCode: UInt32(kVK_ANSI_Z), modifiers: [.command]): "System Undo",
        KeyShortcut(keyCode: UInt32(kVK_ANSI_Z), modifiers: [.command, .shift]): "System Redo",
        KeyShortcut(keyCode: UInt32(kVK_UpArrow), modifiers: [.control]): "Mission Control",
        KeyShortcut(keyCode: UInt32(kVK_DownArrow), modifiers: [.control]): "Application Windows",
        KeyShortcut(keyCode: UInt32(kVK_LeftArrow), modifiers: [.control]): "Move Left a Space",
        KeyShortcut(keyCode: UInt32(kVK_RightArrow), modifiers: [.control]): "Move Right a Space"
    ]

    static func conflicts(
        for shortcut: KeyShortcut,
        action: HotkeyAction,
        allBindings: [HotkeyAction: KeyShortcut],
        registrationStatus: OSStatus? = nil
    ) -> [HotkeyConflict] {
        var found: [HotkeyConflict] = []

        for otherAction in HotkeyAction.allCases where otherAction != action {
            if allBindings[otherAction] == shortcut {
                found.append(.duplicateAction(otherAction))
            }
        }

        if let systemDescription = reservedSystemShortcuts[shortcut] {
            found.append(.systemReserved(systemDescription))
        }

        if let status = registrationStatus, status != noErr {
            found.append(.registrationFailed(status))
        }

        return found
    }
}

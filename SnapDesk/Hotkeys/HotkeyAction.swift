import Carbon.HIToolbox
import Foundation

enum HotkeyAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case captureArea
    case captureWindow
    case captureFullScreen
    case repeatLastArea
    case delayedCapture
    case scrollingCapture
    case colorPicker

    var id: String { rawValue }

    var title: String {
        switch self {
        case .captureArea:
            return "Capture Area"
        case .captureWindow:
            return "Capture Window"
        case .captureFullScreen:
            return "Capture Full Screen"
        case .repeatLastArea:
            return "Repeat Last Area"
        case .delayedCapture:
            return "Delayed Capture"
        case .scrollingCapture:
            return "Scrolling Capture"
        case .colorPicker:
            return "Screen Color Picker"
        }
    }

    var hotKeyID: UInt32 {
        switch self {
        case .captureArea: return 101
        case .captureWindow: return 102
        case .captureFullScreen: return 103
        case .repeatLastArea: return 104
        case .delayedCapture: return 105
        case .scrollingCapture: return 106
        case .colorPicker: return 107
        }
    }

    static var defaultShortcuts: [HotkeyAction: KeyShortcut] {
        [
            .captureArea: KeyShortcut(keyCode: UInt32(kVK_ANSI_4), modifiers: [.option, .shift]),
            .captureWindow: KeyShortcut(keyCode: UInt32(kVK_ANSI_W), modifiers: [.option, .shift]),
            .captureFullScreen: KeyShortcut(keyCode: UInt32(kVK_ANSI_3), modifiers: [.option, .shift]),
            .repeatLastArea: KeyShortcut(keyCode: UInt32(kVK_ANSI_R), modifiers: [.option, .shift]),
            .delayedCapture: KeyShortcut(keyCode: UInt32(kVK_ANSI_D), modifiers: [.option, .shift]),
            .scrollingCapture: KeyShortcut(keyCode: UInt32(kVK_ANSI_S), modifiers: [.option, .shift]),
            .colorPicker: KeyShortcut(keyCode: UInt32(kVK_ANSI_C), modifiers: [.option, .shift])
        ]
    }
}

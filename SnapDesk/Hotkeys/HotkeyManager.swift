import Carbon.HIToolbox
import Foundation
import Observation

@Observable
@MainActor
final class HotkeyManager {
    private var hotKeyRefs: [HotkeyAction: EventHotKeyRef] = [:]
    private var eventHandlerRef: EventHandlerRef?
    private(set) var registrationStatuses: [HotkeyAction: OSStatus] = [:]

    var onActionTriggered: ((HotkeyAction) -> Void)?

    private static let signature: OSType = 0x534E444B // "SNDK"

    init() {
        installEventHandler()
    }

    func registerAll(bindings: [HotkeyAction: KeyShortcut]) {
        unregisterAll()
        for action in HotkeyAction.allCases {
            guard let shortcut = bindings[action] else { continue }
            register(action: action, shortcut: shortcut)
        }
    }

    func unregisterAll() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        registrationStatuses.removeAll()
    }

    private func register(action: HotkeyAction, shortcut: KeyShortcut) {
        var hotKeyRef: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: action.hotKeyID)
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.modifiers.carbonFlags,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        registrationStatuses[action] = status
        if status == noErr, let ref = hotKeyRef {
            hotKeyRefs[action] = ref
        }
    }

    private func installEventHandler() {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let userData = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else { return noErr }
                var hotKeyID = EventHotKeyID()
                let err = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard err == noErr else { return err }

                let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                if let action = HotkeyAction.allCases.first(where: { $0.hotKeyID == hotKeyID.id }) {
                    Task { @MainActor in
                        manager.onActionTriggered?(action)
                    }
                }
                return noErr
            },
            1,
            &eventSpec,
            userData,
            &eventHandlerRef
        )
    }
}

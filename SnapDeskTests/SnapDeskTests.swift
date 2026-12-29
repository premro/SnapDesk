import Carbon.HIToolbox
import CoreGraphics
import Foundation
import ScreenCaptureKit
import Testing
@testable import SnapDesk

struct SnapDeskPhase1Tests {

    @Test func coordinateConverterSingleDisplayRoundTrip() {
        let primaryHeight: CGFloat = 900
        let appKitRect = CGRect(x: 100, y: 200, width: 320, height: 180)
        let quartzRect = ScreenCoordinateConverter.appKitGlobalToQuartzGlobal(
            appKitRect,
            primaryScreenHeight: primaryHeight
        )

        #expect(quartzRect.origin.x == 100)
        #expect(quartzRect.origin.y == 520) // 900 - (200 + 180)
        #expect(quartzRect.size == CGSize(width: 320, height: 180))

        let roundTrip = ScreenCoordinateConverter.quartzGlobalToAppKitGlobal(
            quartzRect,
            primaryScreenHeight: primaryHeight
        )
        #expect(roundTrip == appKitRect)
    }

    @Test func coordinateConverterMultiMonitorLocalRect() {
        // Secondary display positioned to the right of a 1920x1080 primary display
        let secondaryDisplayFrame = CGRect(x: 1920, y: 0, width: 2560, height: 1440)
        let selectionOnSecondary = CGRect(x: 2020, y: 120, width: 400, height: 300)

        let local = ScreenCoordinateConverter.displayLocalSourceRect(
            quartzGlobalRect: selectionOnSecondary,
            displayQuartzFrame: secondaryDisplayFrame
        )
        #expect(local == CGRect(x: 100, y: 120, width: 400, height: 300))

        // Selection partially outside display gets clamped
        let overhanging = CGRect(x: 4400, y: 1300, width: 200, height: 200)
        let clamped = ScreenCoordinateConverter.displayLocalSourceRect(
            quartzGlobalRect: overhanging,
            displayQuartzFrame: secondaryDisplayFrame
        )
        #expect(clamped == CGRect(x: 2480, y: 1300, width: 80, height: 140))

        // Secondary display positioned to the left (negative X) and above primary (982pt tall)
        let primaryHeight: CGFloat = 982
        let leftQuartzFrame = CGRect(x: -1920, y: -98, width: 1920, height: 1080)
        let leftAppKitGlobalSelection = CGRect(x: -1820, y: 100, width: 200, height: 300)
        let leftQuartzSelection = ScreenCoordinateConverter.appKitGlobalToQuartzGlobal(
            leftAppKitGlobalSelection,
            primaryScreenHeight: primaryHeight
        )
        #expect(leftQuartzSelection == CGRect(x: -1820, y: 582, width: 200, height: 300))

        let leftLocal = ScreenCoordinateConverter.displayLocalSourceRect(
            quartzGlobalRect: leftQuartzSelection,
            displayQuartzFrame: leftQuartzFrame
        )
        #expect(leftLocal == CGRect(x: 100, y: 680, width: 200, height: 300))
    }

    @Test func normalizedRectHandlesNegativeDrag() {
        let rect = ScreenCoordinateConverter.normalizedRect(
            from: CGPoint(x: 300, y: 400),
            to: CGPoint(x: 120, y: 250)
        )
        #expect(rect == CGRect(x: 120, y: 250, width: 180, height: 150))
    }

    @Test func lastAreaStorePersistsAndClears() {
        let suiteName = "com.prem.SnapDesk.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = LastAreaStore(defaults: defaults)
        #expect(store.load() == nil)

        // Ignores tiny 1x1 selection
        store.save(CapturedAreaRecord(rect: CGRect(x: 10, y: 10, width: 1, height: 1), displayID: 1))
        #expect(store.load() == nil)

        let expected = CapturedAreaRecord(rect: CGRect(x: 50, y: 80, width: 640, height: 480), displayID: 42)
        store.save(expected)
        let loaded = store.load()
        #expect(loaded?.rect == expected.rect)
        #expect(loaded?.displayID == 42)

        store.clear()
        #expect(store.load() == nil)
    }

    @Test func keyShortcutFormattingAndModifiers() {
        let shortcut = KeyShortcut(keyCode: UInt32(kVK_ANSI_4), modifiers: [.command, .shift])
        #expect(shortcut.displayString == "⇧⌘4")
        #expect((shortcut.modifiers.carbonFlags & UInt32(cmdKey)) != 0)
        #expect((shortcut.modifiers.carbonFlags & UInt32(shiftKey)) != 0)
    }

    @Test func hotkeyConflictDetectorFindsInternalAndSystemConflicts() {
        var bindings = HotkeyAction.defaultShortcuts
        // Default bindings should have zero conflicts
        for action in HotkeyAction.allCases {
            if let shortcut = bindings[action] {
                let conflicts = HotkeyConflictDetector.conflicts(
                    for: shortcut,
                    action: action,
                    allBindings: bindings
                )
                #expect(conflicts.isEmpty)
            }
        }

        // System reserved Cmd+Shift+4 triggers system conflict
        let macOSAreaShortcut = KeyShortcut(keyCode: UInt32(kVK_ANSI_4), modifiers: [.command, .shift])
        let sysConflicts = HotkeyConflictDetector.conflicts(
            for: macOSAreaShortcut,
            action: .captureArea,
            allBindings: bindings
        )
        #expect(sysConflicts.contains {
            if case .systemReserved = $0 { return true }
            return false
        })

        // Duplicate binding across two SnapDesk actions triggers internal conflict
        bindings[.captureWindow] = bindings[.captureArea]
        let dupConflicts = HotkeyConflictDetector.conflicts(
            for: bindings[.captureWindow]!,
            action: .captureWindow,
            allBindings: bindings
        )
        #expect(dupConflicts.contains(.duplicateAction(.captureArea)))

        // Non-zero OSStatus triggers registrationFailed
        let osConflicts = HotkeyConflictDetector.conflicts(
            for: bindings[.captureArea]!,
            action: .captureArea,
            allBindings: HotkeyAction.defaultShortcuts,
            registrationStatus: -9878
        )
        #expect(osConflicts.contains(.registrationFailed(-9878)))
    }

    @Test func permissionExplanationsArePopulated() {
        for permission in SnapDeskPermission.allCases {
            #expect(!permission.title.isEmpty)
            #expect(!permission.explanation.isEmpty)
        }
    }

    @Test func permissionDeniedErrorDetectionMatchesSCStreamUserDeclined() {
        let denied = NSError(
            domain: SCStreamErrorDomain,
            code: SCStreamError.userDeclined.rawValue,
            userInfo: nil
        )
        let other = NSError(domain: NSPOSIXErrorDomain, code: 1, userInfo: nil)
        #expect(PermissionService.isPermissionDeniedError(denied))
        #expect(!PermissionService.isPermissionDeniedError(other))
    }
}

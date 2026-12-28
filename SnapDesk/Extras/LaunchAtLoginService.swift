import Foundation
import ServiceManagement

@MainActor
enum LaunchAtLoginService {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static var statusDescription: String {
        switch SMAppService.mainApp.status {
        case .enabled:
            return "Enabled (launches automatically at login)"
        case .requiresApproval:
            return "Pending approval in System Settings > Login Items"
        case .notRegistered, .notFound:
            return "Disabled"
        @unknown default:
            return "Unknown"
        }
    }

    static func setEnabled(_ enabled: Bool) -> Error? {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return error
        }
    }

    static func openSystemLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

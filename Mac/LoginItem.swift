import Foundation
import os
import ServiceManagement

/// Whether the app opens at login, through the system's Login Items. The state lives in System
/// Settings, where the user can also change it, so it is read back rather than stored here.
@MainActor
final class LoginItem: ObservableObject {
    @Published private(set) var status = SMAppService.mainApp.status

    /// On, or asked for and waiting for the user to allow it in System Settings.
    var isOn: Bool { status == .enabled || status == .requiresApproval }
    var needsApproval: Bool { status == .requiresApproval }

    func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            // Already in the asked state, or refused by the system: the status read below says which.
            Logger(subsystem: "com.alphapengwang.worldtime", category: "login")
                .notice("Login item change failed: \(String(describing: error), privacy: .public)")
        }
        refresh()
    }

    /// The user may have changed it in System Settings since it was last read.
    func refresh() {
        status = SMAppService.mainApp.status
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

import Foundation
import ServiceManagement

// login item through SMAppService, the app itself. no helper bundle needed on 13+
enum AutoStart {
    static var enabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            Log.write("start at login \(on ? "on" : "off")")
        } catch {
            Log.error("start at login", error)
        }
    }
}

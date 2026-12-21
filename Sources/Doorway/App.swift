import SwiftUI

@main
struct DoorwayApp: App {
    @StateObject private var store = CalendarStore()

    init() {
        Prefs.registerDefaults()
        Notifier.shared.setup()
        _ = UpdateController.shared   // starts Sparkle's background update checks
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContent().environmentObject(store)
        } label: {
            MenuBarLabel().environmentObject(store)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView().environmentObject(store)
        }
    }
}

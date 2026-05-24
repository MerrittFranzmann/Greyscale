import SwiftUI

@main
struct GreyscaleApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(appDelegate.ruleStore)
                .environmentObject(appDelegate.filterController)
        } label: {
            Image(systemName: appDelegate.filterController.modeled
                  ? "circle.fill" : "circle")
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
                .environmentObject(appDelegate.ruleStore)
                .environmentObject(appDelegate.filterController)
                .environmentObject(appDelegate.permissions)
                .environmentObject(appDelegate.poster)
                .environmentObject(appDelegate.wifi)
        }
    }
}

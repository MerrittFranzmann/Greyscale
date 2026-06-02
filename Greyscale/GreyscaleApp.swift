import SwiftUI

@main
struct GreyscaleApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(appDelegate.ruleStore)
                .environmentObject(appDelegate.filterController)
                .environmentObject(appDelegate.reader)
                .environmentObject(appDelegate.settings)
        } label: {
            Image(systemName: appDelegate.reader.isOn ? "circle.fill" : "circle")
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
                .environmentObject(appDelegate.ruleStore)
                .environmentObject(appDelegate.filterController)
                .environmentObject(appDelegate.permissions)
                .environmentObject(appDelegate.settings)
                .environmentObject(appDelegate.runner)
                .environmentObject(appDelegate.reader)
                .environmentObject(appDelegate.wifi)
        }
    }
}

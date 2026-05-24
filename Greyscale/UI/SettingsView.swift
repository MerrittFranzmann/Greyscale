import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            RulesTab()
                .tabItem { Label("Rules", systemImage: "list.bullet") }
            GeneralTab()
                .tabItem { Label("General", systemImage: "gear") }
        }
        .frame(width: 680, height: 480)
        .padding(20)
    }
}

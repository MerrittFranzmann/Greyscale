import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            RulesTab()
                .tabItem { Label("Rules", systemImage: "list.bullet") }
            GeneralTab()
                .tabItem { Label("General", systemImage: "gearshape") }
        }
        .frame(
            minWidth: 640, idealWidth: 760, maxWidth: .infinity,
            minHeight: 460, idealHeight: 540, maxHeight: .infinity
        )
        .padding(20)
    }
}

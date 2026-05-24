import SwiftUI
import ServiceManagement

struct LaunchAtLoginToggle: View {
    @State private var isOn: Bool = SMAppService.mainApp.status == .enabled

    var body: some View {
        Toggle("Launch Greyscale at login", isOn: $isOn)
            .onChange(of: isOn) { _, newValue in
                do {
                    if newValue {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                } catch {
                    isOn = (SMAppService.mainApp.status == .enabled)
                }
            }
            .onAppear { isOn = (SMAppService.mainApp.status == .enabled) }
    }
}

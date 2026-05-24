import SwiftUI
import GreyscaleCore

struct MenuBarView: View {
    @EnvironmentObject var ruleStore: RuleStore
    @EnvironmentObject var filterController: FilterController
    @EnvironmentObject var reader: GrayscaleStateReader
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Text(statusText()).disabled(true)

        Divider()

        Button(reader.isOn ? "Turn Filter Off" : "Turn Filter On") {
            filterController.userToggledManually()
        }

        Divider()

        if ruleStore.rules.isEmpty {
            Text("No rules yet").disabled(true)
        } else {
            Section("Rules") {
                ForEach(ruleStore.rules) { rule in
                    Button {
                        ruleStore.toggle(rule.id)
                    } label: {
                        HStack {
                            if rule.isEnabled {
                                Image(systemName: "checkmark")
                            }
                            Text(rule.name)
                        }
                    }
                }
            }
        }

        Divider()

        Button("Open Settings…") { openSettings() }
            .keyboardShortcut(",")

        Button("Quit Greyscale") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func statusText() -> String {
        let state = reader.isOn ? "On" : "Off"
        if filterController.manualOverrideActive {
            return "Greyscale — \(state) (manual override)"
        }
        if let rule = filterController.lastMatchingRuleName {
            return "Greyscale — \(state) (rule: \(rule))"
        }
        return "Greyscale — \(state) (no rule matching)"
    }
}

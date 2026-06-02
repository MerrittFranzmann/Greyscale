import SwiftUI
import GreyscaleCore

struct MenuBarView: View {
    @EnvironmentObject var ruleStore: RuleStore
    @EnvironmentObject var filterController: FilterController
    @EnvironmentObject var reader: GrayscaleStateReader
    @EnvironmentObject var settings: AppSettings
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Text(primaryStatus)
            .disabled(true)
        Text(secondaryStatus)
            .disabled(true)

        Divider()

        Button(reader.isOn ? "Turn Filter Off" : "Turn Filter On") {
            filterController.userToggledManually()
        }

        if reader.isOn {
            Button("Snooze (\(settings.snoozeDurationMinutes) min)") {
                filterController.snooze()
            }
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
                        if rule.isEnabled {
                            Label(rule.name, systemImage: "checkmark")
                        } else {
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

    private var primaryStatus: String {
        "Greyscale \u{2014} Filter \(reader.isOn ? "On" : "Off")"
    }

    private var secondaryStatus: String {
        if filterController.isDisabledUntilTomorrow {
            return "Disabled until tomorrow"
        }
        if filterController.isSnoozed, let until = filterController.snoozeUntil {
            let mins = max(0, Int(ceil(until.timeIntervalSinceNow / 60)))
            return "Snoozed \u{2014} \(mins) min left"
        }
        if let rule = filterController.lastMatchingRuleName {
            return "Matching rule: \(rule)"
        }
        return "No rule matching"
    }
}

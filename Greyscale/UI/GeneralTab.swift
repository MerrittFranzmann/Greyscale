import SwiftUI
import AppKit
import GreyscaleCore

struct GeneralTab: View {
    @EnvironmentObject var permissions: PermissionsHelper
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var runner: ShortcutRunner
    @EnvironmentObject var reader: GrayscaleStateReader
    @EnvironmentObject var filterController: FilterController

    var body: some View {
        Form {
            Section("Permissions") {
                statusRow(
                    title: "Location (needed to read Wi-Fi name)",
                    isOk: permissions.locationGranted,
                    actionLabel: "Request",
                    action: { permissions.requestLocation() }
                )
            }

            Section("Apple Shortcuts") {
                Text("Create two Shortcuts in the Shortcuts app that turn the Color Filter on and off, then pick them here.")
                    .font(.caption).foregroundStyle(.secondary)

                LabeledContent("Turn on shortcut") {
                    shortcutPicker(selection: $settings.shortcutOnName)
                }
                LabeledContent("Turn off shortcut") {
                    shortcutPicker(selection: $settings.shortcutOffName)
                }
                HStack {
                    Button("Refresh list") {
                        Task { await runner.refreshList() }
                    }
                    Button("Open Shortcuts app") {
                        NSWorkspace.shared.open(URL(string: "shortcuts://")!)
                    }
                    Spacer()
                    Button("Test on") { _ = runner.run(settings.shortcutOnName) }
                    Button("Test off") { _ = runner.run(settings.shortcutOffName) }
                }

                shortcutAvailabilityRow(name: settings.shortcutOnName, label: "On")
                shortcutAvailabilityRow(name: settings.shortcutOffName, label: "Off")
            }

            Section("State") {
                HStack {
                    Image(systemName: reader.isOn ? "circle.fill" : "circle")
                    Text("Filter is currently \(reader.isOn ? "ON" : "OFF")")
                    Spacer()
                    Button("Re-read") { reader.refresh() }
                }
            }

            Section("Behavior") {
                Toggle("Auto-disable filter when no rule matches",
                       isOn: $settings.autoDisableEnabled)
                Button("Reset manual override") {
                    filterController.resetState()
                }
            }

            Section("Launch at login") {
                LaunchAtLoginToggle()
            }
        }
        .padding(.trailing, 8)
    }

    @ViewBuilder
    private func shortcutPicker(selection: Binding<String>) -> some View {
        if runner.availableShortcuts.isEmpty {
            TextField("Shortcut name", text: selection)
        } else {
            Picker("", selection: selection) {
                if !runner.availableShortcuts.contains(selection.wrappedValue) {
                    Text("\(selection.wrappedValue) (not found)").tag(selection.wrappedValue)
                }
                ForEach(runner.availableShortcuts, id: \.self) { name in
                    Text(name).tag(name)
                }
            }
            .labelsHidden()
        }
    }

    @ViewBuilder
    private func shortcutAvailabilityRow(name: String, label: String) -> some View {
        let exists = runner.availableShortcuts.contains(name)
        HStack {
            Image(systemName: exists ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(exists ? Color.green : Color.orange)
            Text("\(label): \"\(name)\" \(exists ? "found" : "not found in Shortcuts")")
                .font(.caption)
        }
    }

    @ViewBuilder
    private func statusRow(title: String, isOk: Bool, actionLabel: String, action: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: isOk ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(isOk ? Color.green : Color.red)
            Text(title)
            Spacer()
            if !isOk { Button(actionLabel, action: action) }
        }
    }
}

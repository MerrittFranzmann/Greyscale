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
                LabeledContent {
                    HStack(spacing: 8) {
                        StatusIcon(state: permissions.locationGranted ? .ok : .error)
                        Text(permissions.locationGranted ? "Granted" : "Not granted")
                            .foregroundStyle(.secondary)
                        if !permissions.locationGranted {
                            Button("Request…") { permissions.requestLocation() }
                                .controlSize(.small)
                        }
                    }
                } label: {
                    Text("Location")
                    Text("Required to read your current Wi-Fi network name.")
                }
            }

            Section {
                LabeledContent("Turn on") {
                    HStack(spacing: 8) {
                        shortcutPicker(selection: $settings.shortcutOnName)
                        availabilityBadge(for: settings.shortcutOnName)
                        Button("Test") { _ = runner.run(settings.shortcutOnName) }
                            .controlSize(.small)
                            .disabled(!runner.availableShortcuts.contains(settings.shortcutOnName))
                            .help("Run the \u{201C}on\u{201D} shortcut now")
                    }
                }

                LabeledContent("Turn off") {
                    HStack(spacing: 8) {
                        shortcutPicker(selection: $settings.shortcutOffName)
                        availabilityBadge(for: settings.shortcutOffName)
                        Button("Test") { _ = runner.run(settings.shortcutOffName) }
                            .controlSize(.small)
                            .disabled(!runner.availableShortcuts.contains(settings.shortcutOffName))
                            .help("Run the \u{201C}off\u{201D} shortcut now")
                    }
                }

                HStack {
                    if BuiltInShortcuts.areBundled {
                        Button {
                            BuiltInShortcuts.install()
                            Task { await runner.refreshList() }
                        } label: {
                            Label("Install built-in shortcuts", systemImage: "square.and.arrow.down")
                        }
                        .controlSize(.small)
                        .help("Add the bundled \u{201C}Greyscale On\u{201D} and \u{201C}Greyscale Off\u{201D} shortcuts to your library")
                    }

                    Button {
                        Task { await runner.refreshList() }
                    } label: {
                        Label("Refresh list", systemImage: "arrow.clockwise")
                    }
                    .controlSize(.small)

                    Button {
                        if let url = URL(string: "shortcuts://") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Label("Open Shortcuts", systemImage: "arrow.up.right.square")
                    }
                    .controlSize(.small)

                    Spacer()
                }
            } header: {
                Text("Apple Shortcuts")
            } footer: {
                Text(footerText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Filter state") {
                LabeledContent {
                    HStack(spacing: 8) {
                        StatusIcon(state: reader.isOn ? .ok : .neutral)
                        Text(reader.isOn ? "On" : "Off")
                            .foregroundStyle(.secondary)
                        Button {
                            reader.refresh()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                        .help("Re-read the current Color Filter state")
                        .accessibilityLabel("Re-read filter state")
                    }
                } label: {
                    Text("Color Filter")
                }
            }

            Section("Behavior") {
                Toggle("Auto-disable filter when no rule matches",
                       isOn: $settings.autoDisableEnabled)

                LabeledContent {
                    Stepper(value: $settings.snoozeDurationMinutes, in: 1...240) {
                        Text("\(settings.snoozeDurationMinutes) min")
                            .monospacedDigit()
                    }
                    .frame(maxWidth: 160)
                } label: {
                    Text("Re-enable after")
                    Text("If you turn grayscale off while a rule wants it on, it comes back after this long.")
                }

                LabeledContent("Disable until tomorrow") {
                    if filterController.isDisabledUntilTomorrow {
                        HStack(spacing: 8) {
                            Text("Disabled until 12:00 AM")
                                .foregroundStyle(.secondary)
                            Button("Resume now") { filterController.resumeNow() }
                                .controlSize(.small)
                        }
                    } else {
                        Button("Disable until tomorrow") {
                            filterController.disableUntilTomorrow()
                        }
                        .controlSize(.small)
                        .help("Turn grayscale off and keep it off until tomorrow (local midnight)")
                    }
                }
            }

            Section {
                LaunchAtLoginToggle()
            }
        }
        .formStyle(.grouped)
    }

    private var footerText: String {
        if BuiltInShortcuts.areBundled {
            return "Click Install to add the bundled shortcuts (one Add prompt each), then pick them above."
        }
        return "Create two Shortcuts that toggle the macOS Color Filter on and off, then pick them above."
    }

    @ViewBuilder
    private func shortcutPicker(selection: Binding<String>) -> some View {
        if runner.availableShortcuts.isEmpty {
            TextField("Shortcut name", text: selection)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 200)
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
            .pickerStyle(.menu)
            .frame(minWidth: 200)
        }
    }

    @ViewBuilder
    private func availabilityBadge(for name: String) -> some View {
        let exists = runner.availableShortcuts.contains(name)
        StatusIcon(state: exists ? .ok : .warning)
            .help(exists ? "Found in Shortcuts" : "Not found in Shortcuts")
            .accessibilityLabel(exists ? "Available" : "Not found in Shortcuts")
    }
}

enum StatusState {
    case ok, warning, error, neutral

    var symbol: String {
        switch self {
        case .ok: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.circle.fill"
        case .neutral: return "circle"
        }
    }

    var color: Color {
        switch self {
        case .ok: return .green
        case .warning: return .orange
        case .error: return .red
        case .neutral: return .secondary
        }
    }
}

struct StatusIcon: View {
    let state: StatusState
    var body: some View {
        Image(systemName: state.symbol)
            .foregroundStyle(state.color)
            .imageScale(.medium)
            .accessibilityHidden(true)
    }
}

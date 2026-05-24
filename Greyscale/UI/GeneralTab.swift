import SwiftUI
import GreyscaleCore

struct GeneralTab: View {
    @EnvironmentObject var permissions: PermissionsHelper
    @EnvironmentObject var poster: ShortcutPoster
    @EnvironmentObject var filterController: FilterController

    var body: some View {
        Form {
            Section("Permissions") {
                statusRow(
                    title: "Accessibility",
                    isOk: permissions.accessibilityGranted,
                    actionLabel: "Open System Settings",
                    action: { permissions.openAccessibilitySettings() }
                )
                statusRow(
                    title: "Location (needed to read Wi-Fi name)",
                    isOk: permissions.locationGranted,
                    actionLabel: "Request",
                    action: { permissions.requestLocation() }
                )
            }

            Section("Color Filters shortcut") {
                if poster.shortcut != nil {
                    Label("Detected", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    HStack {
                        Label("Not configured", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Spacer()
                        Button("Open Keyboard Shortcuts") {
                            permissions.openKeyboardShortcutSettings()
                        }
                    }
                    Text("Set a shortcut for Toggle Color Filters under Accessibility, then return here.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Re-check") { poster.reload() }
                }
            }

            Section("Behavior") {
                Toggle("Auto-disable filter when no rule matches",
                       isOn: $filterController.autoDisableEnabled)
                Button("Reset state (clear manual override)") {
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

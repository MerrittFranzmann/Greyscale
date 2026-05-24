import SwiftUI
import GreyscaleCore

struct RuleEditor: View {
    @Binding var rule: Rule
    @EnvironmentObject var wifi: WiFiWatcher
    @State private var hasTimeWindow: Bool = false

    private let allDays: [Weekday] = [.sun, .mon, .tue, .wed, .thu, .fri, .sat]

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $rule.name)
                Toggle("Enabled", isOn: $rule.isEnabled)
            }

            Section {
                SSIDSelector(selectedSSIDs: $rule.ssids)
            } header: {
                HStack {
                    Text("Wi-Fi networks")
                    Spacer()
                    Text(ssidSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Days") {
                HStack(spacing: 6) {
                    ForEach(allDays, id: \.self) { day in
                        Toggle(isOn: dayBinding(day)) {
                            Text(day.shortLabel)
                                .frame(minWidth: 18)
                        }
                        .toggleStyle(.button)
                        .controlSize(.regular)
                        .accessibilityLabel(accessibilityName(for: day))
                    }
                    Spacer()
                }
                Text("Leave all off to match any day.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Time window") {
                Toggle("Restrict to a time range", isOn: $hasTimeWindow)
                    .onChange(of: hasTimeWindow) { _, newValue in
                        if newValue && rule.timeWindow == nil {
                            rule.timeWindow = TimeWindow(
                                start: TimeOfDay(hour: 9, minute: 0),
                                end: TimeOfDay(hour: 17, minute: 0))
                        } else if !newValue {
                            rule.timeWindow = nil
                        }
                    }

                if hasTimeWindow, rule.timeWindow != nil {
                    LabeledContent("Start") {
                        DatePicker("", selection: timeBinding(\.start, default: TimeOfDay(hour: 9, minute: 0)),
                                   displayedComponents: .hourAndMinute)
                            .labelsHidden()
                    }
                    LabeledContent("End") {
                        DatePicker("", selection: timeBinding(\.end, default: TimeOfDay(hour: 17, minute: 0)),
                                   displayedComponents: .hourAndMinute)
                            .labelsHidden()
                    }
                    Text("If end is earlier than start, the window wraps past midnight.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { hasTimeWindow = (rule.timeWindow != nil) }
        .onChange(of: rule.id) { _, _ in
            hasTimeWindow = (rule.timeWindow != nil)
        }
    }

    private var ssidSubtitle: String {
        switch rule.ssids.count {
        case 0: return "Any network"
        case 1: return "1 selected"
        default: return "\(rule.ssids.count) selected"
        }
    }

    private func dayBinding(_ day: Weekday) -> Binding<Bool> {
        Binding(
            get: { rule.daysOfWeek.contains(day) },
            set: { isOn in
                if isOn { rule.daysOfWeek.insert(day) } else { rule.daysOfWeek.remove(day) }
            }
        )
    }

    private func accessibilityName(for day: Weekday) -> String {
        switch day {
        case .sun: return "Sunday"
        case .mon: return "Monday"
        case .tue: return "Tuesday"
        case .wed: return "Wednesday"
        case .thu: return "Thursday"
        case .fri: return "Friday"
        case .sat: return "Saturday"
        }
    }

    private func timeBinding(_ keyPath: WritableKeyPath<TimeWindow, TimeOfDay>,
                             default fallback: TimeOfDay) -> Binding<Date> {
        Binding(
            get: {
                let t = rule.timeWindow?[keyPath: keyPath] ?? fallback
                var c = DateComponents()
                c.hour = t.hour; c.minute = t.minute
                return Calendar.current.date(from: c) ?? Date()
            },
            set: { newDate in
                let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                let newTime = TimeOfDay(hour: c.hour ?? 0, minute: c.minute ?? 0)
                if rule.timeWindow == nil {
                    rule.timeWindow = TimeWindow(start: fallback, end: fallback)
                }
                rule.timeWindow?[keyPath: keyPath] = newTime
            }
        )
    }
}

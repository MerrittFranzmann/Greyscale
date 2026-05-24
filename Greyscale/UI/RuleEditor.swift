import SwiftUI
import GreyscaleCore

struct RuleEditor: View {
    @Binding var rule: Rule
    @EnvironmentObject var wifi: WiFiWatcher
    @State private var newSSID: String = ""
    @State private var hasTimeWindow: Bool = false

    private let allDays: [Weekday] = [.sun, .mon, .tue, .wed, .thu, .fri, .sat]

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $rule.name)
                Toggle("Enabled", isOn: $rule.isEnabled)
            }

            Section("Wi-Fi networks") {
                ForEach(combinedNetworks(), id: \.self) { ssid in
                    Toggle(ssid, isOn: ssidBinding(ssid))
                }
                HStack {
                    TextField("Add SSID…", text: $newSSID)
                    Button("Add") {
                        let trimmed = newSSID.trimmingCharacters(in: .whitespaces)
                        guard !trimmed.isEmpty else { return }
                        if !rule.ssids.contains(trimmed) {
                            rule.ssids.append(trimmed)
                        }
                        newSSID = ""
                    }
                }
                HStack {
                    Button("Scan for nearby networks") {
                        Task { await wifi.scanForNearbyNetworks() }
                    }
                    .disabled(wifi.isScanning)
                    if wifi.isScanning {
                        ProgressView().controlSize(.small)
                        Text("Scanning…").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .font(.callout)
                Text("Leave all unchecked = any Wi-Fi (or no Wi-Fi).")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Days") {
                HStack(spacing: 8) {
                    ForEach(allDays, id: \.self) { day in
                        Toggle(day.shortLabel, isOn: dayBinding(day))
                            .toggleStyle(.button)
                    }
                }
                Text("Leave all off = any day.")
                    .font(.caption).foregroundStyle(.secondary)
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
                    HStack {
                        TimePickerCell(label: "Start", time: Binding(
                            get: { rule.timeWindow?.start ?? TimeOfDay(hour: 9, minute: 0) },
                            set: { rule.timeWindow?.start = $0 }))
                        TimePickerCell(label: "End", time: Binding(
                            get: { rule.timeWindow?.end ?? TimeOfDay(hour: 17, minute: 0) },
                            set: { rule.timeWindow?.end = $0 }))
                    }
                    Text("If end is before start, the window wraps midnight.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .onAppear { hasTimeWindow = (rule.timeWindow != nil) }
        .padding(.trailing, 8)
    }

    private func combinedNetworks() -> [String] {
        var all = wifi.knownNetworks
        for s in rule.ssids where !all.contains(s) { all.append(s) }
        return all.sorted()
    }

    private func ssidBinding(_ ssid: String) -> Binding<Bool> {
        Binding(
            get: { rule.ssids.contains(ssid) },
            set: { isOn in
                if isOn { if !rule.ssids.contains(ssid) { rule.ssids.append(ssid) } }
                else { rule.ssids.removeAll { $0 == ssid } }
            }
        )
    }

    private func dayBinding(_ day: Weekday) -> Binding<Bool> {
        Binding(
            get: { rule.daysOfWeek.contains(day) },
            set: { isOn in
                if isOn { rule.daysOfWeek.insert(day) } else { rule.daysOfWeek.remove(day) }
            }
        )
    }
}

private struct TimePickerCell: View {
    let label: String
    @Binding var time: TimeOfDay
    var body: some View {
        VStack(alignment: .leading) {
            Text(label).font(.caption)
            DatePicker("", selection: dateBinding(), displayedComponents: .hourAndMinute)
                .labelsHidden()
        }
    }
    private func dateBinding() -> Binding<Date> {
        Binding(
            get: {
                var c = DateComponents()
                c.hour = time.hour; c.minute = time.minute
                return Calendar.current.date(from: c) ?? Date()
            },
            set: { newDate in
                let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                time = TimeOfDay(hour: c.hour ?? 0, minute: c.minute ?? 0)
            }
        )
    }
}

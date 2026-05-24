import SwiftUI
import GreyscaleCore

struct SSIDSelector: View {
    @Binding var selectedSSIDs: [String]
    @EnvironmentObject var wifi: WiFiWatcher

    @State private var query: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search Wi-Fi networks", text: $query)
                    .textFieldStyle(.roundedBorder)
                Button {
                    Task { await wifi.scanForNearbyNetworks() }
                } label: {
                    if wifi.isScanning {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .buttonStyle(.borderless)
                .disabled(wifi.isScanning)
                .help("Scan for nearby networks")
                .accessibilityLabel("Scan for nearby networks")
            }

            List {
                let rows = displayRows()

                if rows.isEmpty && trimmedQuery.isEmpty {
                    Text("No known networks yet. Try scanning for nearby networks.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .listRowSeparator(.hidden)
                }

                ForEach(rows, id: \.self) { ssid in
                    ssidRow(ssid)
                }

                if let custom = customAddCandidate {
                    Button {
                        addSSID(custom)
                        query = ""
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus.circle")
                                .foregroundStyle(Color.accentColor)
                            Text("Add custom SSID: ")
                                .foregroundStyle(.secondary)
                            + Text("\u{201C}\(custom)\u{201D}")
                                .fontWeight(.medium)
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))
            .frame(minHeight: 140, maxHeight: 220)

            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .foregroundStyle(.secondary)
                Text("Leave empty to match any Wi-Fi (or none).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if !selectedSSIDs.isEmpty {
                    Button("Clear") {
                        selectedSSIDs.removeAll()
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .help("Remove all selected Wi-Fi networks")
                }
            }
        }
    }

    @ViewBuilder
    private func ssidRow(_ ssid: String) -> some View {
        let isSelected = selectedSSIDs.contains(ssid)
        let isCurrent = (wifi.currentSSID == ssid)
        Button {
            toggle(ssid)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .imageScale(.medium)
                Image(systemName: "wifi")
                    .foregroundStyle(.secondary)
                Text(ssid)
                if isCurrent {
                    Text("Current")
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.18), in: Capsule())
                        .foregroundStyle(Color.accentColor)
                }
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(ssid)\(isCurrent ? ", current network" : "")"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Data

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var allKnown: [String] {
        var set = Set(wifi.knownNetworks)
        if let cur = wifi.currentSSID { set.insert(cur) }
        for s in selectedSSIDs { set.insert(s) }
        return Array(set)
    }

    private func displayRows() -> [String] {
        let q = trimmedQuery.lowercased()
        let filtered = allKnown.filter { q.isEmpty || $0.lowercased().contains(q) }
        let selected = filtered.filter { selectedSSIDs.contains($0) }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        let unselected = filtered.filter { !selectedSSIDs.contains($0) }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        return selected + unselected
    }

    private var customAddCandidate: String? {
        let q = trimmedQuery
        guard !q.isEmpty else { return nil }
        let exact = allKnown.first { $0.caseInsensitiveCompare(q) == .orderedSame }
        return exact == nil ? q : nil
    }

    // MARK: - Mutations

    private func toggle(_ ssid: String) {
        if let idx = selectedSSIDs.firstIndex(of: ssid) {
            selectedSSIDs.remove(at: idx)
        } else {
            selectedSSIDs.append(ssid)
        }
    }

    private func addSSID(_ ssid: String) {
        let trimmed = ssid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !selectedSSIDs.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            selectedSSIDs.append(trimmed)
        }
    }
}

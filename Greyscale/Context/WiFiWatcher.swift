import Foundation
import CoreWLAN
import Combine

@MainActor
final class WiFiWatcher: NSObject, ObservableObject, CWEventDelegate {
    @Published private(set) var currentSSID: String? = nil
    @Published private(set) var knownNetworks: [String] = []

    private let client = CWWiFiClient.shared()
    private var pollTimer: Timer?

    override init() {
        super.init()
        client.delegate = self
        try? client.startMonitoringEvent(with: .ssidDidChange)
        refresh()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    deinit { pollTimer?.invalidate() }

    func refresh() {
        currentSSID = client.interface()?.ssid()
        if let s = currentSSID, !knownNetworks.contains(s) {
            knownNetworks.append(s)
        }
    }

    nonisolated func ssidDidChangeForWiFiInterface(withName interfaceName: String) {
        Task { @MainActor in self.refresh() }
    }

    /// Triggers a scan to populate `knownNetworks` with nearby SSIDs (used by the rule editor).
    func scanForNearbyNetworks() async {
        guard let iface = client.interface() else { return }
        do {
            let networks = try iface.scanForNetworks(withSSID: nil)
            let ssids = networks.compactMap { $0.ssid }
            for s in ssids where !knownNetworks.contains(s) {
                knownNetworks.append(s)
            }
        } catch {
            // Scanning can fail (no Wi-Fi, off, etc.) — non-fatal.
        }
    }
}

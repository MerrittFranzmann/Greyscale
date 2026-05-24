import Foundation
import Combine
import GreyscaleCore

@MainActor
final class ContextMonitor: ObservableObject {
    @Published private(set) var context: EvaluationContext

    private let wifi: WiFiWatcher
    private let timer: TimeTicker
    private var cancellables: Set<AnyCancellable> = []

    init(wifi: WiFiWatcher, timer: TimeTicker) {
        self.wifi = wifi
        self.timer = timer
        self.context = EvaluationContext(now: Date(), ssid: wifi.currentSSID)

        wifi.$currentSSID
            .sink { [weak self] ssid in
                Task { @MainActor in self?.refresh(ssid: ssid) }
            }
            .store(in: &cancellables)

        timer.tick
            .sink { [weak self] date in
                Task { @MainActor in self?.refresh(date: date) }
            }
            .store(in: &cancellables)
    }

    private func refresh(ssid: String? = nil, date: Date? = nil) {
        let newSsid = ssid ?? wifi.currentSSID
        let newDate = date ?? Date()
        context = EvaluationContext(now: newDate, ssid: newSsid)
    }
}

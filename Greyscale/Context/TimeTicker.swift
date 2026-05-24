import Foundation
import AppKit
import Combine

@MainActor
final class TimeTicker: ObservableObject {
    /// Fires once per tick (every 30s, plus wake events).
    let tick = PassthroughSubject<Date, Never>()

    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?

    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick.send(Date()) }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.tick.send(Date()) }
        }
    }

    deinit {
        timer?.invalidate()
        if let obs = wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
    }

    /// Fire immediately (e.g. on launch).
    func fireNow() { tick.send(Date()) }
}

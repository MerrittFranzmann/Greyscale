import Foundation
import Combine

@MainActor
final class GrayscaleStateReader: ObservableObject {
    @Published private(set) var isOn: Bool = false
    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    deinit { timer?.invalidate() }

    func refresh() {
        // Read directly from the protected domain via UserDefaults (read works even though write doesn't).
        let value = UserDefaults(suiteName: "com.apple.universalaccess")?.bool(forKey: "grayscale") ?? false
        if value != isOn { isOn = value }
    }
}

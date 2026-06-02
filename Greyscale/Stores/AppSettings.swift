import Foundation
import Combine

@MainActor
final class AppSettings: ObservableObject {
    @Published var shortcutOnName: String {
        didSet { UserDefaults.standard.set(shortcutOnName, forKey: Keys.shortcutOn) }
    }
    @Published var shortcutOffName: String {
        didSet { UserDefaults.standard.set(shortcutOffName, forKey: Keys.shortcutOff) }
    }
    @Published var autoDisableEnabled: Bool {
        didSet { UserDefaults.standard.set(autoDisableEnabled, forKey: Keys.autoDisable) }
    }
    @Published var snoozeDurationMinutes: Int {
        didSet { UserDefaults.standard.set(snoozeDurationMinutes, forKey: Keys.snoozeDuration) }
    }

    private enum Keys {
        static let shortcutOn = "shortcutOnName"
        static let shortcutOff = "shortcutOffName"
        static let autoDisable = "autoDisableEnabled"
        static let snoozeDuration = "snoozeDurationMinutes"
    }

    init() {
        let d = UserDefaults.standard
        self.shortcutOnName = d.string(forKey: Keys.shortcutOn) ?? "Greyscale On"
        self.shortcutOffName = d.string(forKey: Keys.shortcutOff) ?? "Greyscale Off"
        self.autoDisableEnabled = d.object(forKey: Keys.autoDisable) as? Bool ?? true
        self.snoozeDurationMinutes = d.object(forKey: Keys.snoozeDuration) as? Int ?? 20
    }
}

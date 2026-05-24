import Foundation
import AppKit
import Combine
import GreyscaleCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    let stateStore = StateStore()
    let ruleStore = RuleStore()
    let permissions = PermissionsHelper()
    let wifi = WiFiWatcher()
    let timeTicker = TimeTicker()
    let poster = ShortcutPoster()
    lazy var observer = ShortcutObserver(poster: poster)
    lazy var context = ContextMonitor(wifi: wifi, timer: timeTicker)
    lazy var filterController = FilterController(store: stateStore, poster: poster, ruleStore: ruleStore)

    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Watch the user-defaults symbolic hotkeys for changes.
        DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.symbolichotkeys.changed"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.poster.reload() }
        }

        observer.start()

        observer.manualPressDetected
            .sink { [weak self] in
                Task { @MainActor in self?.filterController.detectedManualShortcutPress() }
            }
            .store(in: &cancellables)

        context.$context
            .sink { [weak self] ctx in
                Task { @MainActor in self?.filterController.evaluate(context: ctx) }
            }
            .store(in: &cancellables)

        ruleStore.$rules
            .sink { [weak self] _ in
                guard let self = self else { return }
                Task { @MainActor in self.filterController.evaluate(context: self.context.context) }
            }
            .store(in: &cancellables)

        timeTicker.fireNow()
    }
}

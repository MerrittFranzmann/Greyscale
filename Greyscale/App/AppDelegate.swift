import Foundation
import AppKit
import Combine
import GreyscaleCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    let stateStore = StateStore()
    let ruleStore = RuleStore()
    let settings = AppSettings()
    let permissions = PermissionsHelper()
    let wifi = WiFiWatcher()
    let timeTicker = TimeTicker()
    let runner = ShortcutRunner()
    let reader = GrayscaleStateReader()
    lazy var context = ContextMonitor(wifi: wifi, timer: timeTicker)
    lazy var filterController = FilterController(
        store: stateStore,
        settings: settings,
        runner: runner,
        reader: reader,
        ruleStore: ruleStore,
        requestReevaluation: { [weak self] in self?.timeTicker.fireNow() }
    )

    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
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

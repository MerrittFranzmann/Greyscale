import Foundation
import Combine
import GreyscaleCore

@MainActor
final class FilterController: ObservableObject {
    @Published private(set) var manualOverrideActive: Bool
    @Published private(set) var lastMatchingRuleName: String? = nil

    /// Real grayscale state, mirrored from `reader`.
    var isFilterOn: Bool { reader.isOn }

    private let store: StateStore
    private let settings: AppSettings
    private let runner: ShortcutRunner
    private let reader: GrayscaleStateReader
    private let ruleStore: RuleStore

    private var lastDesired: Bool
    private var debounceWorkItem: DispatchWorkItem?
    private var cancellables: Set<AnyCancellable> = []

    init(store: StateStore,
         settings: AppSettings,
         runner: ShortcutRunner,
         reader: GrayscaleStateReader,
         ruleStore: RuleStore) {
        self.store = store
        self.settings = settings
        self.runner = runner
        self.reader = reader
        self.ruleStore = ruleStore
        self.manualOverrideActive = store.state.manualOverrideActive
        self.lastDesired = store.state.lastDesiredState

        // Detect external (user) toggles by watching the reader.
        reader.$isOn
            .removeDuplicates()
            .sink { [weak self] _ in
                Task { @MainActor in self?.onReaderChanged() }
            }
            .store(in: &cancellables)
    }

    /// Re-evaluate against a new context. Debounced 250ms.
    func evaluate(context: EvaluationContext) {
        debounceWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.evaluateNow(context: context) }
        }
        debounceWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    private func evaluateNow(context: EvaluationContext) {
        let rules = ruleStore.rules
        let matching = RuleEvaluator.firstMatching(rules: rules, context: context)
        let desired = matching != nil
        lastMatchingRuleName = matching?.name

        let input = FilterDecisionInput(
            desired: desired,
            modeled: reader.isOn,
            lastDesired: lastDesired,
            manualOverride: manualOverrideActive,
            autoDisableEnabled: settings.autoDisableEnabled
        )
        let out = FilterDecision.decide(input)

        if out.shouldToggle {
            applyState(out.newModeled)
        }
        lastDesired = out.newLastDesired
        manualOverrideActive = out.newManualOverride
        persist()
    }

    /// User pressed the menu bar toggle.
    func userToggledManually() {
        let newState = !reader.isOn
        applyState(newState)
        manualOverrideActive = true
        persist()
    }

    /// User clicked "Reset state" in General tab.
    func resetState() {
        manualOverrideActive = false
        persist()
    }

    /// Drive the real state by running the appropriate shortcut.
    private func applyState(_ on: Bool) {
        let name = on ? settings.shortcutOnName : settings.shortcutOffName
        _ = runner.run(name)
        // Give the system a moment to apply, then refresh.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            Task { @MainActor in self?.reader.refresh() }
        }
    }

    /// State changed externally (user) — detect by checking that we didn't just run a shortcut.
    private func onReaderChanged() {
        if let last = runner.lastRunAt, Date().timeIntervalSince(last) < 2.0 {
            // Likely caused by our own run; ignore.
            return
        }
        manualOverrideActive = true
        persist()
    }

    private func persist() {
        store.update { s in
            s.modeledFilterState = reader.isOn
            s.lastDesiredState = lastDesired
            s.manualOverrideActive = manualOverrideActive
        }
    }
}

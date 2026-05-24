import Foundation
import Combine
import GreyscaleCore

@MainActor
final class FilterController: ObservableObject {
    @Published private(set) var modeled: Bool
    @Published private(set) var manualOverrideActive: Bool
    @Published var autoDisableEnabled: Bool = true
    @Published private(set) var lastMatchingRuleName: String? = nil

    private let store: StateStore
    private let poster: ShortcutPoster
    private let ruleStore: RuleStore
    private var lastDesired: Bool
    private var debounceWorkItem: DispatchWorkItem?

    init(store: StateStore, poster: ShortcutPoster, ruleStore: RuleStore) {
        self.store = store
        self.poster = poster
        self.ruleStore = ruleStore
        self.modeled = store.state.modeledFilterState
        self.manualOverrideActive = store.state.manualOverrideActive
        self.lastDesired = store.state.lastDesiredState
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
            modeled: modeled,
            lastDesired: lastDesired,
            manualOverride: manualOverrideActive,
            autoDisableEnabled: autoDisableEnabled
        )
        let out = FilterDecision.decide(input)

        if out.shouldToggle {
            _ = poster.postToggle()
        }
        modeled = out.newModeled
        lastDesired = out.newLastDesired
        manualOverrideActive = out.newManualOverride
        persist()
    }

    /// User pressed the menu bar toggle.
    func userToggledManually() {
        _ = poster.postToggle()
        modeled.toggle()
        manualOverrideActive = true
        persist()
    }

    /// Detected by ShortcutObserver — system shortcut pressed directly.
    func detectedManualShortcutPress() {
        modeled.toggle()
        manualOverrideActive = true
        persist()
    }

    /// User clicked "Reset state" in General tab.
    func resetState() {
        manualOverrideActive = false
        persist()
    }

    private func persist() {
        store.update { s in
            s.modeledFilterState = modeled
            s.lastDesiredState = lastDesired
            s.manualOverrideActive = manualOverrideActive
        }
    }
}

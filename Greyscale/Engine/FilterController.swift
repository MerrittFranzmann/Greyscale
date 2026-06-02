import Foundation
import Combine
import GreyscaleCore

@MainActor
final class FilterController: ObservableObject {
    @Published private(set) var snoozeUntil: Date? = nil
    @Published private(set) var disabledUntil: Date? = nil
    @Published private(set) var lastMatchingRuleName: String? = nil

    /// Real grayscale state, mirrored from `reader`.
    var isFilterOn: Bool { reader.isOn }

    var isSnoozed: Bool { (snoozeUntil.map { $0 > Date() }) ?? false }
    var isDisabledUntilTomorrow: Bool { (disabledUntil.map { $0 > Date() }) ?? false }

    private let store: StateStore
    private let settings: AppSettings
    private let runner: ShortcutRunner
    private let reader: GrayscaleStateReader
    private let ruleStore: RuleStore
    private let requestReevaluation: () -> Void

    private var lastDesired: Bool
    private var debounceWorkItem: DispatchWorkItem?
    private var wakeWorkItem: DispatchWorkItem?
    private var cancellables: Set<AnyCancellable> = []

    init(store: StateStore,
         settings: AppSettings,
         runner: ShortcutRunner,
         reader: GrayscaleStateReader,
         ruleStore: RuleStore,
         requestReevaluation: @escaping () -> Void = {}) {
        self.store = store
        self.settings = settings
        self.runner = runner
        self.reader = reader
        self.ruleStore = ruleStore
        self.requestReevaluation = requestReevaluation
        self.snoozeUntil = store.state.snoozeUntil
        self.disabledUntil = store.state.disabledUntil
        self.lastDesired = store.state.lastDesiredState

        // Detect external (user) toggles by watching the reader.
        reader.$isOn
            .removeDuplicates()
            .sink { [weak self] _ in
                Task { @MainActor in self?.onReaderChanged() }
            }
            .store(in: &cancellables)

        scheduleWake()
    }

    private var snoozeInterval: TimeInterval {
        TimeInterval(max(1, settings.snoozeDurationMinutes) * 60)
    }

    // MARK: - Evaluation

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
            actualOn: reader.isOn,
            lastDesired: lastDesired,
            now: Date(),
            snoozeUntil: snoozeUntil,
            disabledUntil: disabledUntil,
            autoDisableEnabled: settings.autoDisableEnabled
        )
        let out = FilterDecision.decide(input)

        switch out.action {
        case .turnOn: applyState(true)
        case .turnOff: applyState(false)
        case .none: break
        }
        lastDesired = out.newLastDesired
        snoozeUntil = out.newSnoozeUntil
        disabledUntil = out.newDisabledUntil
        persist()
        scheduleWake()
    }

    // MARK: - User actions

    /// User pressed the menu bar Turn Filter On/Off item.
    ///
    /// Note: turning the filter on here does NOT clear an active "disabled until
    /// tomorrow" hard override — by design it only stops auto-enabling, so the
    /// filter stays on without the app fighting it, and the override remains armed
    /// until midnight or an explicit `resumeNow()`.
    func userToggledManually() {
        let newState = !reader.isOn
        applyState(newState)
        if newState == false {
            if lastDesired { snoozeUntil = Date().addingTimeInterval(snoozeInterval) }
        } else {
            if isSnoozed { snoozeUntil = nil }
        }
        persist()
        scheduleWake()
    }

    /// Menu bar Snooze: turn grayscale off and arm a fresh snooze.
    ///
    /// Unlike the inferred snooze in `userToggledManually()`, this is a deliberate
    /// user gesture, so it arms unconditionally (it does not require a rule to
    /// currently want grayscale on).
    func snooze() {
        applyState(false)
        snoozeUntil = Date().addingTimeInterval(snoozeInterval)
        persist()
        scheduleWake()
    }

    /// Settings: disable grayscale until next local midnight.
    func disableUntilTomorrow() {
        disabledUntil = nextMidnight(after: Date(), calendar: .current)
        snoozeUntil = nil
        applyState(false)
        persist()
        scheduleWake()
    }

    /// Settings: clear all overrides and re-evaluate immediately.
    func resumeNow() {
        snoozeUntil = nil
        disabledUntil = nil
        persist()
        scheduleWake()
        requestReevaluation()
    }

    // MARK: - External toggle detection

    private func onReaderChanged() {
        if let last = runner.lastRunAt, Date().timeIntervalSince(last) < 2.0 {
            return  // Likely our own run; ignore.
        }
        let on = reader.isOn
        if OverrideArming.shouldArmSnooze(toggledTo: on, ruleWantsOn: lastDesired, hardOverrideActive: isDisabledUntilTomorrow) {
            snoozeUntil = Date().addingTimeInterval(snoozeInterval)
            persist()
            scheduleWake()
        } else if OverrideArming.shouldClearSnooze(toggledTo: on, snoozeActive: isSnoozed) {
            snoozeUntil = nil
            persist()
            scheduleWake()
        }
    }

    // MARK: - Helpers

    /// Drive the real state by running the appropriate shortcut.
    private func applyState(_ on: Bool) {
        let name = on ? settings.shortcutOnName : settings.shortcutOffName
        _ = runner.run(name)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            Task { @MainActor in self?.reader.refresh() }
        }
    }

    /// Schedule a one-shot re-evaluation at the earliest future override deadline.
    private func scheduleWake() {
        wakeWorkItem?.cancel()
        let now = Date()
        let deadlines = [snoozeUntil, disabledUntil].compactMap { $0 }.filter { $0 > now }
        guard let next = deadlines.min() else { return }
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.requestReevaluation() }
        }
        wakeWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + next.timeIntervalSince(now), execute: work)
    }

    private func persist() {
        store.update { s in
            s.modeledFilterState = reader.isOn
            s.lastDesiredState = lastDesired
            s.snoozeUntil = snoozeUntil
            s.disabledUntil = disabledUntil
        }
    }
}

import Foundation

public enum FilterAction: Hashable, Sendable {
    case none
    case turnOn
    case turnOff
}

public struct FilterDecisionInput: Hashable, Sendable {
    public var desired: Bool
    public var actualOn: Bool
    public var lastDesired: Bool
    public var now: Date
    public var snoozeUntil: Date?
    public var disabledUntil: Date?
    public var autoDisableEnabled: Bool

    public init(
        desired: Bool,
        actualOn: Bool,
        lastDesired: Bool,
        now: Date,
        snoozeUntil: Date?,
        disabledUntil: Date?,
        autoDisableEnabled: Bool
    ) {
        self.desired = desired
        self.actualOn = actualOn
        self.lastDesired = lastDesired
        self.now = now
        self.snoozeUntil = snoozeUntil
        self.disabledUntil = disabledUntil
        self.autoDisableEnabled = autoDisableEnabled
    }
}

public struct FilterDecisionOutput: Hashable, Sendable {
    public var action: FilterAction
    public var newLastDesired: Bool
    public var newSnoozeUntil: Date?
    public var newDisabledUntil: Date?
}

public enum FilterDecision {
    /// Precedence: disabled-until-tomorrow > snooze > normal rules.
    public static func decide(_ input: FilterDecisionInput) -> FilterDecisionOutput {
        // 1. Expire passed deadlines.
        var snoozeUntil = input.snoozeUntil
        if let s = snoozeUntil, input.now >= s { snoozeUntil = nil }
        var disabledUntil = input.disabledUntil
        if let d = disabledUntil, input.now >= d { disabledUntil = nil }

        // 2. A fresh off->on rule transition clears an active snooze (genuine new arrival).
        let isFreshOnTransition = input.desired && !input.lastDesired
        if isFreshOnTransition { snoozeUntil = nil }

        let newLastDesired = input.desired

        // 3. Hard override: never auto-enable, never force-off.
        if disabledUntil != nil {
            return FilterDecisionOutput(
                action: .none,
                newLastDesired: newLastDesired,
                newSnoozeUntil: nil,
                newDisabledUntil: disabledUntil
            )
        }

        // 4. Snooze active: leave the filter as-is (suppress both re-enable and turn-off).
        if snoozeUntil != nil {
            return FilterDecisionOutput(
                action: .none,
                newLastDesired: newLastDesired,
                newSnoozeUntil: snoozeUntil,
                newDisabledUntil: nil
            )
        }

        // 5. Normal evaluation.
        var effectiveDesired = input.desired
        if !input.autoDisableEnabled && input.desired == false {
            effectiveDesired = input.actualOn
        }

        let action: FilterAction
        if effectiveDesired == input.actualOn {
            action = .none
        } else {
            action = effectiveDesired ? .turnOn : .turnOff
        }

        return FilterDecisionOutput(
            action: action,
            newLastDesired: newLastDesired,
            newSnoozeUntil: nil,
            newDisabledUntil: nil
        )
    }
}

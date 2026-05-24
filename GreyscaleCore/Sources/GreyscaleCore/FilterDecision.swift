import Foundation

public struct FilterDecisionInput: Hashable, Sendable {
    public var desired: Bool
    public var modeled: Bool
    public var lastDesired: Bool
    public var manualOverride: Bool
    public var autoDisableEnabled: Bool

    public init(desired: Bool, modeled: Bool, lastDesired: Bool, manualOverride: Bool, autoDisableEnabled: Bool) {
        self.desired = desired
        self.modeled = modeled
        self.lastDesired = lastDesired
        self.manualOverride = manualOverride
        self.autoDisableEnabled = autoDisableEnabled
    }
}

public struct FilterDecisionOutput: Hashable, Sendable {
    public var shouldToggle: Bool
    public var newModeled: Bool
    public var newLastDesired: Bool
    public var newManualOverride: Bool
}

public enum FilterDecision {
    public static func decide(_ input: FilterDecisionInput) -> FilterDecisionOutput {
        var manualOverride = input.manualOverride
        let isTransition = input.desired != input.lastDesired
        if isTransition { manualOverride = false }

        // If auto-disable is off, only ever toggle on (never off via rules).
        var effectiveDesired = input.desired
        if !input.autoDisableEnabled && input.desired == false {
            effectiveDesired = input.modeled
        }

        if manualOverride {
            return FilterDecisionOutput(
                shouldToggle: false,
                newModeled: input.modeled,
                newLastDesired: input.desired,
                newManualOverride: true
            )
        }

        if effectiveDesired == input.modeled {
            return FilterDecisionOutput(
                shouldToggle: false,
                newModeled: input.modeled,
                newLastDesired: input.desired,
                newManualOverride: false
            )
        }

        return FilterDecisionOutput(
            shouldToggle: true,
            newModeled: effectiveDesired,
            newLastDesired: input.desired,
            newManualOverride: false
        )
    }
}

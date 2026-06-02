import Foundation

/// Pure decisions for when an external/manual grayscale toggle should arm or clear a snooze.
public enum OverrideArming {
    /// Arm a fresh snooze when grayscale was turned OFF while a rule wants it on and no hard override holds.
    public static func shouldArmSnooze(toggledTo isOn: Bool, ruleWantsOn: Bool, hardOverrideActive: Bool) -> Bool {
        isOn == false && ruleWantsOn && !hardOverrideActive
    }

    /// Clear an active snooze when grayscale was turned ON (the break ended early).
    public static func shouldClearSnooze(toggledTo isOn: Bool, snoozeActive: Bool) -> Bool {
        isOn == true && snoozeActive
    }
}

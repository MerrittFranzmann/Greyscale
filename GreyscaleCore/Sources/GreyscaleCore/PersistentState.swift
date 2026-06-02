import Foundation

public struct PersistentState: Codable, Hashable, Sendable {
    public var modeledFilterState: Bool
    public var lastDesiredState: Bool
    /// When set and in the future, suppress re-enabling grayscale (timed snooze).
    public var snoozeUntil: Date?
    /// When set and in the future, the "disabled until tomorrow" hard override is active.
    public var disabledUntil: Date?

    public init(
        modeledFilterState: Bool,
        lastDesiredState: Bool,
        snoozeUntil: Date? = nil,
        disabledUntil: Date? = nil
    ) {
        self.modeledFilterState = modeledFilterState
        self.lastDesiredState = lastDesiredState
        self.snoozeUntil = snoozeUntil
        self.disabledUntil = disabledUntil
    }

    public static let initial = PersistentState(
        modeledFilterState: false,
        lastDesiredState: false
    )
}

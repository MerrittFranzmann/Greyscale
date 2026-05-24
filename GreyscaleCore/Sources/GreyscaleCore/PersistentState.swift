import Foundation

public struct PersistentState: Codable, Hashable, Sendable {
    public var modeledFilterState: Bool
    public var lastDesiredState: Bool
    public var manualOverrideActive: Bool

    public init(modeledFilterState: Bool, lastDesiredState: Bool, manualOverrideActive: Bool) {
        self.modeledFilterState = modeledFilterState
        self.lastDesiredState = lastDesiredState
        self.manualOverrideActive = manualOverrideActive
    }

    public static let initial = PersistentState(
        modeledFilterState: false,
        lastDesiredState: false,
        manualOverrideActive: false
    )
}

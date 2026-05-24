import Foundation

public struct Rule: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var isEnabled: Bool
    public var ssids: [String]
    public var daysOfWeek: Set<Weekday>
    public var timeWindow: TimeWindow?

    public init(
        id: UUID = UUID(),
        name: String,
        isEnabled: Bool = true,
        ssids: [String] = [],
        daysOfWeek: Set<Weekday> = [],
        timeWindow: TimeWindow? = nil
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.ssids = ssids
        self.daysOfWeek = daysOfWeek
        self.timeWindow = timeWindow
    }
}

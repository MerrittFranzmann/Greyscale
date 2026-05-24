import Foundation

public struct TimeOfDay: Codable, Hashable, Comparable, Sendable {
    public var hour: Int    // 0..23
    public var minute: Int  // 0..59

    public init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    public init(date: Date, calendar: Calendar = .current) {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        self.hour = components.hour ?? 0
        self.minute = components.minute ?? 0
    }

    public static func < (lhs: TimeOfDay, rhs: TimeOfDay) -> Bool {
        (lhs.hour, lhs.minute) < (rhs.hour, rhs.minute)
    }

    public var minutesSinceMidnight: Int { hour * 60 + minute }
}

public struct TimeWindow: Codable, Hashable, Sendable {
    public var start: TimeOfDay
    public var end: TimeOfDay

    public init(start: TimeOfDay, end: TimeOfDay) {
        self.start = start
        self.end = end
    }

    /// Returns true if `time` falls inside [start, end). When end <= start the window wraps midnight.
    public func contains(_ time: TimeOfDay) -> Bool {
        let s = start.minutesSinceMidnight
        let e = end.minutesSinceMidnight
        let t = time.minutesSinceMidnight
        if s == e { return false }
        if s < e { return t >= s && t < e }
        return t >= s || t < e
    }
}

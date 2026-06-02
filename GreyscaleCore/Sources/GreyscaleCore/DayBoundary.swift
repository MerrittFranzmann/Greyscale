import Foundation

/// The start of the next calendar day (local midnight) strictly after `now`.
public func nextMidnight(after now: Date, calendar: Calendar = .current) -> Date {
    let startOfToday = calendar.startOfDay(for: now)
    return calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? now.addingTimeInterval(24 * 3600)
}

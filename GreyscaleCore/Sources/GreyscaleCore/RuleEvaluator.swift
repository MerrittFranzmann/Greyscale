import Foundation

public struct EvaluationContext: Hashable, Sendable {
    public var ssid: String?
    public var weekday: Weekday
    public var timeOfDay: TimeOfDay

    public init(ssid: String?, weekday: Weekday, timeOfDay: TimeOfDay) {
        self.ssid = ssid
        self.weekday = weekday
        self.timeOfDay = timeOfDay
    }

    public init(now: Date, ssid: String?, calendar: Calendar = .current) {
        self.ssid = ssid
        self.weekday = Weekday(date: now, calendar: calendar) ?? .mon
        self.timeOfDay = TimeOfDay(date: now, calendar: calendar)
    }
}

public enum RuleEvaluator {
    public static func matches(_ rule: Rule, context: EvaluationContext) -> Bool {
        guard rule.isEnabled else { return false }
        if !rule.ssids.isEmpty {
            guard let s = context.ssid, rule.ssids.contains(s) else { return false }
        }
        if !rule.daysOfWeek.isEmpty {
            guard rule.daysOfWeek.contains(context.weekday) else { return false }
        }
        if let window = rule.timeWindow {
            guard window.contains(context.timeOfDay) else { return false }
        }
        return true
    }

    public static func evaluate(rules: [Rule], context: EvaluationContext) -> Bool {
        rules.contains(where: { matches($0, context: context) })
    }

    public static func firstMatching(rules: [Rule], context: EvaluationContext) -> Rule? {
        rules.first(where: { matches($0, context: context) })
    }
}

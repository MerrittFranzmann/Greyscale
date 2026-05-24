import Foundation

public enum Weekday: Int, Codable, CaseIterable, Sendable {
    case sun = 1, mon, tue, wed, thu, fri, sat

    public init?(date: Date, calendar: Calendar = .current) {
        let raw = calendar.component(.weekday, from: date)
        self.init(rawValue: raw)
    }

    public var shortLabel: String {
        switch self {
        case .sun: return "S"
        case .mon: return "M"
        case .tue: return "T"
        case .wed: return "W"
        case .thu: return "T"
        case .fri: return "F"
        case .sat: return "S"
        }
    }
}

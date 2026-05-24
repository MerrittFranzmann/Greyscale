import XCTest
@testable import GreyscaleCore

final class RuleCodableTests: XCTestCase {
    func test_roundTripFullyPopulatedRule() throws {
        let rule = Rule(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            name: "Work",
            isEnabled: true,
            ssids: ["OneHope-Office", "OneHope-Guest"],
            daysOfWeek: [.mon, .tue, .wed, .thu, .fri],
            timeWindow: TimeWindow(
                start: TimeOfDay(hour: 9, minute: 0),
                end: TimeOfDay(hour: 17, minute: 0)
            )
        )
        let data = try JSONEncoder().encode(rule)
        let decoded = try JSONDecoder().decode(Rule.self, from: data)
        XCTAssertEqual(decoded, rule)
    }

    func test_roundTripMinimalRule() throws {
        let rule = Rule(
            id: UUID(),
            name: "Always",
            isEnabled: true,
            ssids: [],
            daysOfWeek: [],
            timeWindow: nil
        )
        let data = try JSONEncoder().encode(rule)
        let decoded = try JSONDecoder().decode(Rule.self, from: data)
        XCTAssertEqual(decoded, rule)
    }

    func test_timeOfDayComparable() {
        XCTAssertLessThan(TimeOfDay(hour: 9, minute: 0), TimeOfDay(hour: 10, minute: 0))
        XCTAssertLessThan(TimeOfDay(hour: 9, minute: 0), TimeOfDay(hour: 9, minute: 30))
        XCTAssertEqual(TimeOfDay(hour: 9, minute: 0), TimeOfDay(hour: 9, minute: 0))
    }

    func test_weekdayFromDate() {
        // 2026-05-24 is a Sunday.
        var components = DateComponents(); components.year = 2026; components.month = 5; components.day = 24
        let date = Calendar(identifier: .gregorian).date(from: components)!
        XCTAssertEqual(Weekday(date: date, calendar: Calendar(identifier: .gregorian)), .sun)
    }
}

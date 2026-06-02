import XCTest
@testable import GreyscaleCore

final class DayBoundaryTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()

    func test_nextMidnight_isStartOfFollowingDay() {
        let comps = DateComponents(year: 2026, month: 6, day: 2, hour: 14, minute: 30)
        let now = cal.date(from: comps)!
        let midnight = nextMidnight(after: now, calendar: cal)
        let expected = cal.date(from: DateComponents(year: 2026, month: 6, day: 3, hour: 0, minute: 0))!
        XCTAssertEqual(midnight, expected)
    }

    func test_nextMidnight_lateNight_isNextCalendarDay() {
        let now = cal.date(from: DateComponents(year: 2026, month: 6, day: 2, hour: 23, minute: 59))!
        let midnight = nextMidnight(after: now, calendar: cal)
        let expected = cal.date(from: DateComponents(year: 2026, month: 6, day: 3, hour: 0, minute: 0))!
        XCTAssertEqual(midnight, expected)
    }

    func test_nextMidnight_isStrictlyInFuture() {
        let now = Date()
        XCTAssertGreaterThan(nextMidnight(after: now, calendar: cal), now)
    }
}

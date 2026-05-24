import XCTest
@testable import GreyscaleCore

final class RuleEvaluatorTests: XCTestCase {
    private func ctx(
        ssid: String? = nil,
        weekday: Weekday = .mon,
        time: TimeOfDay = TimeOfDay(hour: 12, minute: 0)
    ) -> EvaluationContext {
        EvaluationContext(ssid: ssid, weekday: weekday, timeOfDay: time)
    }

    func test_noRules_returnsFalse() {
        XCTAssertFalse(RuleEvaluator.evaluate(rules: [], context: ctx()))
    }

    func test_disabledRule_isIgnored() {
        var r = Rule(name: "x"); r.isEnabled = false
        XCTAssertFalse(RuleEvaluator.evaluate(rules: [r], context: ctx()))
    }

    func test_emptyConditions_alwaysMatches() {
        let r = Rule(name: "always")
        XCTAssertTrue(RuleEvaluator.evaluate(rules: [r], context: ctx()))
    }

    func test_ssidMatch() {
        let r = Rule(name: "work", ssids: ["A", "B"])
        XCTAssertTrue(RuleEvaluator.evaluate(rules: [r], context: ctx(ssid: "A")))
        XCTAssertFalse(RuleEvaluator.evaluate(rules: [r], context: ctx(ssid: "C")))
        XCTAssertFalse(RuleEvaluator.evaluate(rules: [r], context: ctx(ssid: nil)))
    }

    func test_emptySsids_matchesAnyIncludingNil() {
        let r = Rule(name: "anywifi", ssids: [])
        XCTAssertTrue(RuleEvaluator.evaluate(rules: [r], context: ctx(ssid: nil)))
        XCTAssertTrue(RuleEvaluator.evaluate(rules: [r], context: ctx(ssid: "X")))
    }

    func test_daysOfWeekMatch() {
        let r = Rule(name: "weekdays", daysOfWeek: [.mon, .tue, .wed, .thu, .fri])
        XCTAssertTrue(RuleEvaluator.evaluate(rules: [r], context: ctx(weekday: .mon)))
        XCTAssertFalse(RuleEvaluator.evaluate(rules: [r], context: ctx(weekday: .sat)))
    }

    func test_timeWindow_normal() {
        let r = Rule(name: "work", timeWindow: TimeWindow(
            start: TimeOfDay(hour: 9, minute: 0),
            end: TimeOfDay(hour: 17, minute: 0)))
        XCTAssertTrue(RuleEvaluator.evaluate(rules: [r], context: ctx(time: TimeOfDay(hour: 9, minute: 0))))
        XCTAssertTrue(RuleEvaluator.evaluate(rules: [r], context: ctx(time: TimeOfDay(hour: 12, minute: 30))))
        XCTAssertFalse(RuleEvaluator.evaluate(rules: [r], context: ctx(time: TimeOfDay(hour: 17, minute: 0))))
        XCTAssertFalse(RuleEvaluator.evaluate(rules: [r], context: ctx(time: TimeOfDay(hour: 8, minute: 59))))
    }

    func test_timeWindow_wrapsMidnight() {
        let r = Rule(name: "evenings", timeWindow: TimeWindow(
            start: TimeOfDay(hour: 22, minute: 0),
            end: TimeOfDay(hour: 6, minute: 0)))
        XCTAssertTrue(RuleEvaluator.evaluate(rules: [r], context: ctx(time: TimeOfDay(hour: 23, minute: 30))))
        XCTAssertTrue(RuleEvaluator.evaluate(rules: [r], context: ctx(time: TimeOfDay(hour: 1, minute: 0))))
        XCTAssertFalse(RuleEvaluator.evaluate(rules: [r], context: ctx(time: TimeOfDay(hour: 12, minute: 0))))
        XCTAssertFalse(RuleEvaluator.evaluate(rules: [r], context: ctx(time: TimeOfDay(hour: 6, minute: 0))))
    }

    func test_allConditionsMustHold() {
        let r = Rule(
            name: "work",
            ssids: ["Office"],
            daysOfWeek: [.mon],
            timeWindow: TimeWindow(start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 17, minute: 0))
        )
        XCTAssertTrue(RuleEvaluator.evaluate(rules: [r], context: ctx(ssid: "Office", weekday: .mon, time: TimeOfDay(hour: 10, minute: 0))))
        XCTAssertFalse(RuleEvaluator.evaluate(rules: [r], context: ctx(ssid: "Other", weekday: .mon, time: TimeOfDay(hour: 10, minute: 0))))
        XCTAssertFalse(RuleEvaluator.evaluate(rules: [r], context: ctx(ssid: "Office", weekday: .sat, time: TimeOfDay(hour: 10, minute: 0))))
        XCTAssertFalse(RuleEvaluator.evaluate(rules: [r], context: ctx(ssid: "Office", weekday: .mon, time: TimeOfDay(hour: 18, minute: 0))))
    }

    func test_anyRuleMatching_yieldsTrue() {
        let r1 = Rule(name: "weekdays", daysOfWeek: [.mon])
        let r2 = Rule(name: "weekend", daysOfWeek: [.sat, .sun])
        XCTAssertTrue(RuleEvaluator.evaluate(rules: [r1, r2], context: ctx(weekday: .sat)))
    }
}

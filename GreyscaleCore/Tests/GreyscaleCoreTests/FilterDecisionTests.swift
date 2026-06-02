import XCTest
@testable import GreyscaleCore

final class FilterDecisionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private func future(_ s: TimeInterval) -> Date { now.addingTimeInterval(s) }
    private func past(_ s: TimeInterval) -> Date { now.addingTimeInterval(-s) }

    private func input(
        desired: Bool, actualOn: Bool, lastDesired: Bool,
        snoozeUntil: Date? = nil, disabledUntil: Date? = nil,
        autoDisableEnabled: Bool = true
    ) -> FilterDecisionInput {
        FilterDecisionInput(
            desired: desired, actualOn: actualOn, lastDesired: lastDesired,
            now: now, snoozeUntil: snoozeUntil, disabledUntil: disabledUntil,
            autoDisableEnabled: autoDisableEnabled
        )
    }

    // MARK: Normal

    func test_normal_rulesMatch_filterOff_turnsOn() {
        let out = FilterDecision.decide(input(desired: true, actualOn: false, lastDesired: false))
        XCTAssertEqual(out.action, .turnOn)
        XCTAssertEqual(out.newLastDesired, true)
        XCTAssertNil(out.newSnoozeUntil)
        XCTAssertNil(out.newDisabledUntil)
    }

    func test_normal_noRule_filterOn_turnsOff() {
        let out = FilterDecision.decide(input(desired: false, actualOn: true, lastDesired: true))
        XCTAssertEqual(out.action, .turnOff)
    }

    func test_normal_noChange_whenDesiredMatchesActual() {
        let out = FilterDecision.decide(input(desired: true, actualOn: true, lastDesired: true))
        XCTAssertEqual(out.action, .none)
    }

    func test_autoDisableOff_doesNotTurnOff() {
        let out = FilterDecision.decide(input(desired: false, actualOn: true, lastDesired: true, autoDisableEnabled: false))
        XCTAssertEqual(out.action, .none)
    }

    func test_autoDisableOff_stillTurnsOn() {
        let out = FilterDecision.decide(input(desired: true, actualOn: false, lastDesired: false, autoDisableEnabled: false))
        XCTAssertEqual(out.action, .turnOn)
    }

    // MARK: Snooze

    func test_snoozeActive_suppressesReEnable() {
        let s = future(600)
        let out = FilterDecision.decide(input(desired: true, actualOn: false, lastDesired: true, snoozeUntil: s))
        XCTAssertEqual(out.action, .none)
        XCTAssertEqual(out.newSnoozeUntil, s)
    }

    func test_snoozeExpired_reEnables() {
        let out = FilterDecision.decide(input(desired: true, actualOn: false, lastDesired: true, snoozeUntil: past(1)))
        XCTAssertEqual(out.action, .turnOn)
        XCTAssertNil(out.newSnoozeUntil)
    }

    func test_freshOnTransition_clearsSnooze_andTurnsOn() {
        let out = FilterDecision.decide(input(desired: true, actualOn: false, lastDesired: false, snoozeUntil: future(600)))
        XCTAssertEqual(out.action, .turnOn)
        XCTAssertNil(out.newSnoozeUntil)
    }

    func test_snooze_suppressesTurnOff_leavingFilterOn() {
        let s = future(600)
        let out = FilterDecision.decide(input(desired: false, actualOn: true, lastDesired: false, snoozeUntil: s))
        XCTAssertEqual(out.action, .none)
        XCTAssertEqual(out.newSnoozeUntil, s)
    }

    // MARK: Hard override

    func test_hardOverrideActive_suppressesEnable() {
        let d = future(3600)
        let out = FilterDecision.decide(input(desired: true, actualOn: false, lastDesired: true, disabledUntil: d))
        XCTAssertEqual(out.action, .none)
        XCTAssertEqual(out.newDisabledUntil, d)
        XCTAssertNil(out.newSnoozeUntil)
    }

    func test_hardOverride_leavesManualOnAlone() {
        let out = FilterDecision.decide(input(desired: true, actualOn: true, lastDesired: true, disabledUntil: future(3600)))
        XCTAssertEqual(out.action, .none)
    }

    func test_hardOverrideExpired_resumesNormal() {
        let out = FilterDecision.decide(input(desired: true, actualOn: false, lastDesired: true, disabledUntil: past(1)))
        XCTAssertEqual(out.action, .turnOn)
        XCTAssertNil(out.newDisabledUntil)
    }

    func test_hardOverride_takesPrecedenceOverSnooze_andClearsSnooze() {
        let d = future(3600)
        let out = FilterDecision.decide(input(desired: true, actualOn: false, lastDesired: true, snoozeUntil: future(600), disabledUntil: d))
        XCTAssertEqual(out.action, .none)
        XCTAssertNil(out.newSnoozeUntil)
        XCTAssertEqual(out.newDisabledUntil, d)
    }

    func test_hardOverride_doesNotForceOff_whenRulesWantOff() {
        let d = future(3600)
        let out = FilterDecision.decide(input(desired: false, actualOn: true, lastDesired: true, disabledUntil: d))
        XCTAssertEqual(out.action, .none)
        XCTAssertEqual(out.newDisabledUntil, d)
        XCTAssertNil(out.newSnoozeUntil)
    }

    func test_newLastDesired_alwaysTracksDesired() {
        let out = FilterDecision.decide(input(desired: false, actualOn: false, lastDesired: true))
        XCTAssertEqual(out.newLastDesired, false)
    }
}

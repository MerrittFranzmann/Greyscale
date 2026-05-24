import XCTest
@testable import GreyscaleCore

final class FilterDecisionTests: XCTestCase {
    func test_noChange_whenDesiredMatchesModeled_andNoTransition() {
        let input = FilterDecisionInput(
            desired: true, modeled: true,
            lastDesired: true, manualOverride: false,
            autoDisableEnabled: true
        )
        let out = FilterDecision.decide(input)
        XCTAssertFalse(out.shouldToggle)
        XCTAssertFalse(out.newManualOverride)
        XCTAssertEqual(out.newLastDesired, true)
    }

    func test_transition_clearsManualOverride() {
        let input = FilterDecisionInput(
            desired: false, modeled: true,
            lastDesired: true, manualOverride: true,
            autoDisableEnabled: true
        )
        let out = FilterDecision.decide(input)
        XCTAssertTrue(out.shouldToggle)
        XCTAssertFalse(out.newManualOverride)
        XCTAssertEqual(out.newLastDesired, false)
    }

    func test_manualOverride_blocksToggleWithoutTransition() {
        let input = FilterDecisionInput(
            desired: true, modeled: false,
            lastDesired: true, manualOverride: true,
            autoDisableEnabled: true
        )
        let out = FilterDecision.decide(input)
        XCTAssertFalse(out.shouldToggle)
        XCTAssertTrue(out.newManualOverride)
    }

    func test_autoDisableOff_noToggleToFalse() {
        let input = FilterDecisionInput(
            desired: false, modeled: true,
            lastDesired: true, manualOverride: false,
            autoDisableEnabled: false
        )
        let out = FilterDecision.decide(input)
        XCTAssertFalse(out.shouldToggle)
    }

    func test_autoDisableOff_stillTogglesOn() {
        let input = FilterDecisionInput(
            desired: true, modeled: false,
            lastDesired: false, manualOverride: false,
            autoDisableEnabled: false
        )
        let out = FilterDecision.decide(input)
        XCTAssertTrue(out.shouldToggle)
    }

    func test_rulesMatch_andFilterOff_togglesOn() {
        let input = FilterDecisionInput(
            desired: true, modeled: false,
            lastDesired: false, manualOverride: false,
            autoDisableEnabled: true
        )
        let out = FilterDecision.decide(input)
        XCTAssertTrue(out.shouldToggle)
    }
}

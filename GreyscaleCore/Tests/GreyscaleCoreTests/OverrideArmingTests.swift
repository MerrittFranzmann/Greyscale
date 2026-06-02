import XCTest
@testable import GreyscaleCore

final class OverrideArmingTests: XCTestCase {
    func test_armSnooze_whenTurnedOff_ruleWantsOn_noHardOverride() {
        XCTAssertTrue(OverrideArming.shouldArmSnooze(toggledTo: false, ruleWantsOn: true, hardOverrideActive: false))
    }

    func test_doNotArm_whenTurnedOn() {
        XCTAssertFalse(OverrideArming.shouldArmSnooze(toggledTo: true, ruleWantsOn: true, hardOverrideActive: false))
    }

    func test_doNotArm_whenNoRuleWantsOn() {
        XCTAssertFalse(OverrideArming.shouldArmSnooze(toggledTo: false, ruleWantsOn: false, hardOverrideActive: false))
    }

    func test_doNotArm_duringHardOverride() {
        XCTAssertFalse(OverrideArming.shouldArmSnooze(toggledTo: false, ruleWantsOn: true, hardOverrideActive: true))
    }

    func test_clearSnooze_whenTurnedOn_andSnoozeActive() {
        XCTAssertTrue(OverrideArming.shouldClearSnooze(toggledTo: true, snoozeActive: true))
    }

    func test_doNotClear_whenTurnedOff() {
        XCTAssertFalse(OverrideArming.shouldClearSnooze(toggledTo: false, snoozeActive: true))
    }

    func test_doNotClear_whenNoSnoozeActive() {
        XCTAssertFalse(OverrideArming.shouldClearSnooze(toggledTo: true, snoozeActive: false))
    }
}

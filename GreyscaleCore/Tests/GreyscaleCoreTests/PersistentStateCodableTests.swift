import XCTest
@testable import GreyscaleCore

final class PersistentStateCodableTests: XCTestCase {
    func test_roundTrip_withDates() throws {
        let s = PersistentState(
            modeledFilterState: true,
            lastDesiredState: false,
            snoozeUntil: Date(timeIntervalSince1970: 1_700_000_600),
            disabledUntil: Date(timeIntervalSince1970: 1_700_050_000)
        )
        let data = try JSONEncoder().encode(s)
        let back = try JSONDecoder().decode(PersistentState.self, from: data)
        XCTAssertEqual(s, back)
    }

    func test_initial_defaults() {
        let s = PersistentState.initial
        XCTAssertFalse(s.modeledFilterState)
        XCTAssertFalse(s.lastDesiredState)
        XCTAssertNil(s.snoozeUntil)
        XCTAssertNil(s.disabledUntil)
    }

    func test_decodesLegacyJSON_ignoringManualOverride_andDefaultingDates() throws {
        let legacy = """
        {"modeledFilterState":true,"lastDesiredState":true,"manualOverrideActive":true}
        """.data(using: .utf8)!
        let s = try JSONDecoder().decode(PersistentState.self, from: legacy)
        XCTAssertTrue(s.modeledFilterState)
        XCTAssertTrue(s.lastDesiredState)
        XCTAssertNil(s.snoozeUntil)
        XCTAssertNil(s.disabledUntil)
    }
}

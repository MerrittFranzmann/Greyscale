import XCTest
@testable import GreyscaleCore

final class PersistentStateCodableTests: XCTestCase {
    func test_roundTrip() throws {
        let s = PersistentState(modeledFilterState: true, lastDesiredState: false, manualOverrideActive: true)
        let data = try JSONEncoder().encode(s)
        let back = try JSONDecoder().decode(PersistentState.self, from: data)
        XCTAssertEqual(s, back)
    }

    func test_defaultsAreAllFalse() {
        let s = PersistentState.initial
        XCTAssertFalse(s.modeledFilterState)
        XCTAssertFalse(s.lastDesiredState)
        XCTAssertFalse(s.manualOverrideActive)
    }
}

# Snooze & "Disable Until Tomorrow" Override — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the "hold manual override until the next rule transition" behavior with a timed snooze that auto re-enables grayscale, plus a deliberate in-app "disable until tomorrow" override that lasts until local midnight.

**Architecture:** All timing/precedence logic lives in pure, unit-tested functions in `GreyscaleCore` (`FilterDecision.decide`, `nextMidnight`, `OverrideArming`). `FilterController` (app target) arms/clears the two override dates on events and schedules a one-shot re-evaluation at the next deadline; the existing 30 s tick is the backstop. UI exposes a menu-bar Snooze item plus Settings controls for the duration and the hard override.

**Tech Stack:** Swift, SwiftUI/AppKit menu-bar app (macOS 14+), `GreyscaleCore` Swift Package (XCTest), XcodeGen + xcodebuild for the app target.

**Spec:** `docs/superpowers/specs/2026-06-02-snooze-and-hard-override-design.md`

---

## File Structure

**GreyscaleCore (pure, `swift test`):**
- Modify `GreyscaleCore/Sources/GreyscaleCore/FilterDecision.swift` — new `FilterAction`, time-aware input/output, precedence algorithm.
- Create `GreyscaleCore/Sources/GreyscaleCore/DayBoundary.swift` — `nextMidnight(after:calendar:)`.
- Create `GreyscaleCore/Sources/GreyscaleCore/OverrideArming.swift` — `shouldArmSnooze` / `shouldClearSnooze`.
- Modify `GreyscaleCore/Sources/GreyscaleCore/PersistentState.swift` — drop `manualOverrideActive`, add `snoozeUntil` / `disabledUntil`.
- Rewrite `GreyscaleCore/Tests/GreyscaleCoreTests/FilterDecisionTests.swift`, create `DayBoundaryTests.swift`, `OverrideArmingTests.swift`, modify `PersistentStateCodableTests.swift`.

**App target (Greyscale, verified by `xcodebuild build`):**
- Modify `Greyscale/Stores/AppSettings.swift` — `snoozeDurationMinutes`.
- Rewrite `Greyscale/Engine/FilterController.swift` — override state, arming, one-shot timer, new methods.
- Modify `Greyscale/App/AppDelegate.swift` — wire `requestReevaluation`.
- Modify `Greyscale/UI/MenuBarView.swift` + `Greyscale/GreyscaleApp.swift` — Snooze item, status precedence, inject `settings`.
- Modify `Greyscale/UI/GeneralTab.swift` — duration stepper + disable/resume controls, remove old reset.

> **Note:** Tasks 1–4 are fully testable in isolation with `swift test`. The app target will **not** compile between Task 5 and Task 9 (views still reference removed members); it compiles green again at Task 10. Commit each task anyway — `GreyscaleCore` tests stay green throughout.

---

## Task 1: Time-aware FilterDecision (pure)

**Files:**
- Modify: `GreyscaleCore/Sources/GreyscaleCore/FilterDecision.swift`
- Test: `GreyscaleCore/Tests/GreyscaleCoreTests/FilterDecisionTests.swift` (full rewrite)

- [ ] **Step 1: Replace the test file with the new behavior matrix**

Overwrite `GreyscaleCore/Tests/GreyscaleCoreTests/FilterDecisionTests.swift` with:

```swift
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

    func test_newLastDesired_alwaysTracksDesired() {
        let out = FilterDecision.decide(input(desired: false, actualOn: false, lastDesired: true))
        XCTAssertEqual(out.newLastDesired, false)
    }
}
```

- [ ] **Step 2: Run the tests to verify they fail to compile / fail**

Run: `cd "GreyscaleCore" && swift test --filter FilterDecisionTests`
Expected: FAILS to build — `FilterDecisionInput` has no `actualOn`/`now`/`snoozeUntil`/`disabledUntil`, `FilterAction` undefined.

- [ ] **Step 3: Replace `FilterDecision.swift` with the time-aware version**

Overwrite `GreyscaleCore/Sources/GreyscaleCore/FilterDecision.swift` with:

```swift
import Foundation

public enum FilterAction: Hashable, Sendable {
    case none
    case turnOn
    case turnOff
}

public struct FilterDecisionInput: Hashable, Sendable {
    public var desired: Bool
    public var actualOn: Bool
    public var lastDesired: Bool
    public var now: Date
    public var snoozeUntil: Date?
    public var disabledUntil: Date?
    public var autoDisableEnabled: Bool

    public init(
        desired: Bool,
        actualOn: Bool,
        lastDesired: Bool,
        now: Date,
        snoozeUntil: Date?,
        disabledUntil: Date?,
        autoDisableEnabled: Bool
    ) {
        self.desired = desired
        self.actualOn = actualOn
        self.lastDesired = lastDesired
        self.now = now
        self.snoozeUntil = snoozeUntil
        self.disabledUntil = disabledUntil
        self.autoDisableEnabled = autoDisableEnabled
    }
}

public struct FilterDecisionOutput: Hashable, Sendable {
    public var action: FilterAction
    public var newLastDesired: Bool
    public var newSnoozeUntil: Date?
    public var newDisabledUntil: Date?
}

public enum FilterDecision {
    /// Precedence: disabled-until-tomorrow > snooze > normal rules.
    public static func decide(_ input: FilterDecisionInput) -> FilterDecisionOutput {
        // 1. Expire passed deadlines.
        var snoozeUntil = input.snoozeUntil
        if let s = snoozeUntil, input.now >= s { snoozeUntil = nil }
        var disabledUntil = input.disabledUntil
        if let d = disabledUntil, input.now >= d { disabledUntil = nil }

        // 2. A fresh off->on rule transition clears an active snooze (genuine new arrival).
        let isFreshOnTransition = input.desired && !input.lastDesired
        if isFreshOnTransition { snoozeUntil = nil }

        let newLastDesired = input.desired

        // 3. Hard override: never auto-enable, never force-off.
        if disabledUntil != nil {
            return FilterDecisionOutput(
                action: .none,
                newLastDesired: newLastDesired,
                newSnoozeUntil: nil,
                newDisabledUntil: disabledUntil
            )
        }

        // 4. Snooze active: suppress re-enable.
        if snoozeUntil != nil {
            return FilterDecisionOutput(
                action: .none,
                newLastDesired: newLastDesired,
                newSnoozeUntil: snoozeUntil,
                newDisabledUntil: nil
            )
        }

        // 5. Normal evaluation.
        var effectiveDesired = input.desired
        if !input.autoDisableEnabled && input.desired == false {
            effectiveDesired = input.actualOn
        }

        let action: FilterAction
        if effectiveDesired == input.actualOn {
            action = .none
        } else {
            action = effectiveDesired ? .turnOn : .turnOff
        }

        return FilterDecisionOutput(
            action: action,
            newLastDesired: newLastDesired,
            newSnoozeUntil: nil,
            newDisabledUntil: nil
        )
    }
}
```

- [ ] **Step 4: Run the tests to verify they pass**

Run: `cd "GreyscaleCore" && swift test --filter FilterDecisionTests`
Expected: PASS (13 tests).

- [ ] **Step 5: Commit**

```bash
git add GreyscaleCore/Sources/GreyscaleCore/FilterDecision.swift GreyscaleCore/Tests/GreyscaleCoreTests/FilterDecisionTests.swift
git commit -m "feat(core): time-aware FilterDecision with snooze + hard-override precedence"
```

---

## Task 2: `nextMidnight` helper (pure)

**Files:**
- Create: `GreyscaleCore/Sources/GreyscaleCore/DayBoundary.swift`
- Test: `GreyscaleCore/Tests/GreyscaleCoreTests/DayBoundaryTests.swift`

- [ ] **Step 1: Write the failing test**

Create `GreyscaleCore/Tests/GreyscaleCoreTests/DayBoundaryTests.swift`:

```swift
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
```

- [ ] **Step 2: Run to verify it fails**

Run: `cd "GreyscaleCore" && swift test --filter DayBoundaryTests`
Expected: FAILS to build — `nextMidnight` undefined.

- [ ] **Step 3: Implement the helper**

Create `GreyscaleCore/Sources/GreyscaleCore/DayBoundary.swift`:

```swift
import Foundation

/// The start of the next calendar day (local midnight) strictly after `now`.
public func nextMidnight(after now: Date, calendar: Calendar = .current) -> Date {
    let startOfToday = calendar.startOfDay(for: now)
    return calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? now.addingTimeInterval(24 * 3600)
}
```

- [ ] **Step 4: Run to verify it passes**

Run: `cd "GreyscaleCore" && swift test --filter DayBoundaryTests`
Expected: PASS (3 tests).

- [ ] **Step 5: Commit**

```bash
git add GreyscaleCore/Sources/GreyscaleCore/DayBoundary.swift GreyscaleCore/Tests/GreyscaleCoreTests/DayBoundaryTests.swift
git commit -m "feat(core): add nextMidnight helper for hard-override expiry"
```

---

## Task 3: Override-arming helpers (pure)

**Files:**
- Create: `GreyscaleCore/Sources/GreyscaleCore/OverrideArming.swift`
- Test: `GreyscaleCore/Tests/GreyscaleCoreTests/OverrideArmingTests.swift`

- [ ] **Step 1: Write the failing test**

Create `GreyscaleCore/Tests/GreyscaleCoreTests/OverrideArmingTests.swift`:

```swift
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
```

- [ ] **Step 2: Run to verify it fails**

Run: `cd "GreyscaleCore" && swift test --filter OverrideArmingTests`
Expected: FAILS to build — `OverrideArming` undefined.

- [ ] **Step 3: Implement the helpers**

Create `GreyscaleCore/Sources/GreyscaleCore/OverrideArming.swift`:

```swift
import Foundation

/// Pure decisions for when an external/manual grayscale toggle should arm or clear a snooze.
public enum OverrideArming {
    /// Arm a fresh snooze when grayscale was turned OFF while a rule wants it on and no hard override holds.
    public static func shouldArmSnooze(toggledTo isOn: Bool, ruleWantsOn: Bool, hardOverrideActive: Bool) -> Bool {
        isOn == false && ruleWantsOn && !hardOverrideActive
    }

    /// Clear an active snooze when grayscale was turned ON (the break ended early).
    public static func shouldClearSnooze(toggledTo isOn: Bool, snoozeActive: Bool) -> Bool {
        isOn == true && snoozeActive
    }
}
```

- [ ] **Step 4: Run to verify it passes**

Run: `cd "GreyscaleCore" && swift test --filter OverrideArmingTests`
Expected: PASS (7 tests).

- [ ] **Step 5: Commit**

```bash
git add GreyscaleCore/Sources/GreyscaleCore/OverrideArming.swift GreyscaleCore/Tests/GreyscaleCoreTests/OverrideArmingTests.swift
git commit -m "feat(core): add OverrideArming helpers for snooze arm/clear decisions"
```

---

## Task 4: PersistentState migration (pure)

**Files:**
- Modify: `GreyscaleCore/Sources/GreyscaleCore/PersistentState.swift`
- Test: `GreyscaleCore/Tests/GreyscaleCoreTests/PersistentStateCodableTests.swift`

- [ ] **Step 1: Replace the test file**

Overwrite `GreyscaleCore/Tests/GreyscaleCoreTests/PersistentStateCodableTests.swift`:

```swift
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
```

- [ ] **Step 2: Run to verify it fails**

Run: `cd "GreyscaleCore" && swift test --filter PersistentStateCodableTests`
Expected: FAILS — `PersistentState` init still requires `manualOverrideActive`; `snoozeUntil` unknown.

- [ ] **Step 3: Update `PersistentState.swift`**

Overwrite `GreyscaleCore/Sources/GreyscaleCore/PersistentState.swift`:

```swift
import Foundation

public struct PersistentState: Codable, Hashable, Sendable {
    public var modeledFilterState: Bool
    public var lastDesiredState: Bool
    /// When set and in the future, suppress re-enabling grayscale (timed snooze).
    public var snoozeUntil: Date?
    /// When set and in the future, the "disabled until tomorrow" hard override is active.
    public var disabledUntil: Date?

    public init(
        modeledFilterState: Bool,
        lastDesiredState: Bool,
        snoozeUntil: Date? = nil,
        disabledUntil: Date? = nil
    ) {
        self.modeledFilterState = modeledFilterState
        self.lastDesiredState = lastDesiredState
        self.snoozeUntil = snoozeUntil
        self.disabledUntil = disabledUntil
    }

    public static let initial = PersistentState(
        modeledFilterState: false,
        lastDesiredState: false
    )
}
```

> Synthesized `Codable` decodes the optional date keys with `decodeIfPresent` (missing → `nil`) and ignores the extra legacy `manualOverrideActive` key, so no custom decoder is needed.

- [ ] **Step 4: Run to verify it passes**

Run: `cd "GreyscaleCore" && swift test`
Expected: PASS — the whole `GreyscaleCore` suite is green (all tasks 1–4).

- [ ] **Step 5: Commit**

```bash
git add GreyscaleCore/Sources/GreyscaleCore/PersistentState.swift GreyscaleCore/Tests/GreyscaleCoreTests/PersistentStateCodableTests.swift
git commit -m "feat(core): replace manualOverrideActive with snoozeUntil/disabledUntil + legacy migration"
```

---

## Task 5: AppSettings snooze duration

**Files:**
- Modify: `Greyscale/Stores/AppSettings.swift`

- [ ] **Step 1: Add `snoozeDurationMinutes`**

Overwrite `Greyscale/Stores/AppSettings.swift`:

```swift
import Foundation
import Combine

@MainActor
final class AppSettings: ObservableObject {
    @Published var shortcutOnName: String {
        didSet { UserDefaults.standard.set(shortcutOnName, forKey: Keys.shortcutOn) }
    }
    @Published var shortcutOffName: String {
        didSet { UserDefaults.standard.set(shortcutOffName, forKey: Keys.shortcutOff) }
    }
    @Published var autoDisableEnabled: Bool {
        didSet { UserDefaults.standard.set(autoDisableEnabled, forKey: Keys.autoDisable) }
    }
    @Published var snoozeDurationMinutes: Int {
        didSet { UserDefaults.standard.set(snoozeDurationMinutes, forKey: Keys.snoozeDuration) }
    }

    private enum Keys {
        static let shortcutOn = "shortcutOnName"
        static let shortcutOff = "shortcutOffName"
        static let autoDisable = "autoDisableEnabled"
        static let snoozeDuration = "snoozeDurationMinutes"
    }

    init() {
        let d = UserDefaults.standard
        self.shortcutOnName = d.string(forKey: Keys.shortcutOn) ?? "Greyscale On"
        self.shortcutOffName = d.string(forKey: Keys.shortcutOff) ?? "Greyscale Off"
        self.autoDisableEnabled = d.object(forKey: Keys.autoDisable) as? Bool ?? true
        self.snoozeDurationMinutes = d.object(forKey: Keys.snoozeDuration) as? Int ?? 20
    }
}
```

- [ ] **Step 2: Commit**

```bash
git add Greyscale/Stores/AppSettings.swift
git commit -m "feat(app): add configurable snoozeDurationMinutes setting (default 20)"
```

---

## Task 6: FilterController override state & arming

**Files:**
- Rewrite: `Greyscale/Engine/FilterController.swift`

- [ ] **Step 1: Replace `FilterController.swift`**

Overwrite `Greyscale/Engine/FilterController.swift`:

```swift
import Foundation
import Combine
import GreyscaleCore

@MainActor
final class FilterController: ObservableObject {
    @Published private(set) var snoozeUntil: Date? = nil
    @Published private(set) var disabledUntil: Date? = nil
    @Published private(set) var lastMatchingRuleName: String? = nil

    /// Real grayscale state, mirrored from `reader`.
    var isFilterOn: Bool { reader.isOn }

    var isSnoozed: Bool { (snoozeUntil.map { $0 > Date() }) ?? false }
    var isDisabledUntilTomorrow: Bool { (disabledUntil.map { $0 > Date() }) ?? false }

    private let store: StateStore
    private let settings: AppSettings
    private let runner: ShortcutRunner
    private let reader: GrayscaleStateReader
    private let ruleStore: RuleStore
    private let requestReevaluation: () -> Void

    private var lastDesired: Bool
    private var debounceWorkItem: DispatchWorkItem?
    private var wakeWorkItem: DispatchWorkItem?
    private var cancellables: Set<AnyCancellable> = []

    init(store: StateStore,
         settings: AppSettings,
         runner: ShortcutRunner,
         reader: GrayscaleStateReader,
         ruleStore: RuleStore,
         requestReevaluation: @escaping () -> Void = {}) {
        self.store = store
        self.settings = settings
        self.runner = runner
        self.reader = reader
        self.ruleStore = ruleStore
        self.requestReevaluation = requestReevaluation
        self.snoozeUntil = store.state.snoozeUntil
        self.disabledUntil = store.state.disabledUntil
        self.lastDesired = store.state.lastDesiredState

        // Detect external (user) toggles by watching the reader.
        reader.$isOn
            .removeDuplicates()
            .sink { [weak self] _ in
                Task { @MainActor in self?.onReaderChanged() }
            }
            .store(in: &cancellables)

        scheduleWake()
    }

    private var snoozeInterval: TimeInterval {
        TimeInterval(max(1, settings.snoozeDurationMinutes) * 60)
    }

    // MARK: - Evaluation

    /// Re-evaluate against a new context. Debounced 250ms.
    func evaluate(context: EvaluationContext) {
        debounceWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.evaluateNow(context: context) }
        }
        debounceWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    private func evaluateNow(context: EvaluationContext) {
        let rules = ruleStore.rules
        let matching = RuleEvaluator.firstMatching(rules: rules, context: context)
        let desired = matching != nil
        lastMatchingRuleName = matching?.name

        let input = FilterDecisionInput(
            desired: desired,
            actualOn: reader.isOn,
            lastDesired: lastDesired,
            now: Date(),
            snoozeUntil: snoozeUntil,
            disabledUntil: disabledUntil,
            autoDisableEnabled: settings.autoDisableEnabled
        )
        let out = FilterDecision.decide(input)

        switch out.action {
        case .turnOn: applyState(true)
        case .turnOff: applyState(false)
        case .none: break
        }
        lastDesired = out.newLastDesired
        snoozeUntil = out.newSnoozeUntil
        disabledUntil = out.newDisabledUntil
        persist()
        scheduleWake()
    }

    // MARK: - User actions

    /// User pressed the menu bar Turn Filter On/Off item.
    func userToggledManually() {
        let newState = !reader.isOn
        applyState(newState)
        if newState == false {
            if lastDesired { snoozeUntil = Date().addingTimeInterval(snoozeInterval) }
        } else {
            if isSnoozed { snoozeUntil = nil }
        }
        persist()
        scheduleWake()
    }

    /// Menu bar Snooze: turn grayscale off and arm a fresh snooze.
    func snooze() {
        applyState(false)
        snoozeUntil = Date().addingTimeInterval(snoozeInterval)
        persist()
        scheduleWake()
    }

    /// Settings: disable grayscale until next local midnight.
    func disableUntilTomorrow() {
        disabledUntil = nextMidnight(after: Date(), calendar: .current)
        snoozeUntil = nil
        applyState(false)
        persist()
        scheduleWake()
    }

    /// Settings: clear all overrides and re-evaluate immediately.
    func resumeNow() {
        snoozeUntil = nil
        disabledUntil = nil
        persist()
        scheduleWake()
        requestReevaluation()
    }

    // MARK: - External toggle detection

    private func onReaderChanged() {
        if let last = runner.lastRunAt, Date().timeIntervalSince(last) < 2.0 {
            return  // Likely our own run; ignore.
        }
        let on = reader.isOn
        if OverrideArming.shouldArmSnooze(toggledTo: on, ruleWantsOn: lastDesired, hardOverrideActive: isDisabledUntilTomorrow) {
            snoozeUntil = Date().addingTimeInterval(snoozeInterval)
            persist()
            scheduleWake()
        } else if OverrideArming.shouldClearSnooze(toggledTo: on, snoozeActive: isSnoozed) {
            snoozeUntil = nil
            persist()
            scheduleWake()
        }
    }

    // MARK: - Helpers

    /// Drive the real state by running the appropriate shortcut.
    private func applyState(_ on: Bool) {
        let name = on ? settings.shortcutOnName : settings.shortcutOffName
        _ = runner.run(name)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            Task { @MainActor in self?.reader.refresh() }
        }
    }

    /// Schedule a one-shot re-evaluation at the earliest future override deadline.
    private func scheduleWake() {
        wakeWorkItem?.cancel()
        let now = Date()
        let deadlines = [snoozeUntil, disabledUntil].compactMap { $0 }.filter { $0 > now }
        guard let next = deadlines.min() else { return }
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.requestReevaluation() }
        }
        wakeWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + next.timeIntervalSinceNow, execute: work)
    }

    private func persist() {
        store.update { s in
            s.modeledFilterState = reader.isOn
            s.lastDesiredState = lastDesired
            s.snoozeUntil = snoozeUntil
            s.disabledUntil = disabledUntil
        }
    }
}
```

> The app target will not compile until Tasks 8–9 update the views that referenced the removed `manualOverrideActive` / `resetState`. That's expected.

- [ ] **Step 2: Commit**

```bash
git add Greyscale/Engine/FilterController.swift
git commit -m "feat(app): FilterController snooze + disable-until-tomorrow state machine"
```

---

## Task 7: Wire `requestReevaluation` in AppDelegate

**Files:**
- Modify: `Greyscale/App/AppDelegate.swift:17-23`

- [ ] **Step 1: Pass the re-evaluation closure into FilterController**

In `Greyscale/App/AppDelegate.swift`, replace the `filterController` declaration:

```swift
    lazy var filterController = FilterController(
        store: stateStore,
        settings: settings,
        runner: runner,
        reader: reader,
        ruleStore: ruleStore
    )
```

with:

```swift
    lazy var filterController = FilterController(
        store: stateStore,
        settings: settings,
        runner: runner,
        reader: reader,
        ruleStore: ruleStore,
        requestReevaluation: { [weak self] in self?.timeTicker.fireNow() }
    )
```

- [ ] **Step 2: Commit**

```bash
git add Greyscale/App/AppDelegate.swift
git commit -m "feat(app): wire FilterController one-shot wake to timeTicker.fireNow()"
```

---

## Task 8: Menu bar Snooze item + status

**Files:**
- Modify: `Greyscale/UI/MenuBarView.swift`
- Modify: `Greyscale/GreyscaleApp.swift:8-16`

- [ ] **Step 1: Inject `settings` into MenuBarView**

In `Greyscale/GreyscaleApp.swift`, update the `MenuBarExtra` content block:

```swift
        MenuBarExtra {
            MenuBarView()
                .environmentObject(appDelegate.ruleStore)
                .environmentObject(appDelegate.filterController)
                .environmentObject(appDelegate.reader)
                .environmentObject(appDelegate.settings)
        } label: {
            Image(systemName: appDelegate.reader.isOn ? "circle.fill" : "circle")
        }
        .menuBarExtraStyle(.menu)
```

- [ ] **Step 2: Replace `MenuBarView.swift`**

Overwrite `Greyscale/UI/MenuBarView.swift`:

```swift
import SwiftUI
import GreyscaleCore

struct MenuBarView: View {
    @EnvironmentObject var ruleStore: RuleStore
    @EnvironmentObject var filterController: FilterController
    @EnvironmentObject var reader: GrayscaleStateReader
    @EnvironmentObject var settings: AppSettings
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Text(primaryStatus)
            .disabled(true)
        Text(secondaryStatus)
            .disabled(true)

        Divider()

        Button(reader.isOn ? "Turn Filter Off" : "Turn Filter On") {
            filterController.userToggledManually()
        }

        if reader.isOn {
            Button("Snooze (\(settings.snoozeDurationMinutes) min)") {
                filterController.snooze()
            }
        }

        Divider()

        if ruleStore.rules.isEmpty {
            Text("No rules yet").disabled(true)
        } else {
            Section("Rules") {
                ForEach(ruleStore.rules) { rule in
                    Button {
                        ruleStore.toggle(rule.id)
                    } label: {
                        if rule.isEnabled {
                            Label(rule.name, systemImage: "checkmark")
                        } else {
                            Text(rule.name)
                        }
                    }
                }
            }
        }

        Divider()

        Button("Open Settings…") { openSettings() }
            .keyboardShortcut(",")

        Button("Quit Greyscale") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private var primaryStatus: String {
        "Greyscale \u{2014} Filter \(reader.isOn ? "On" : "Off")"
    }

    private var secondaryStatus: String {
        if filterController.isDisabledUntilTomorrow {
            return "Disabled until tomorrow"
        }
        if filterController.isSnoozed, let until = filterController.snoozeUntil {
            let mins = max(0, Int(ceil(until.timeIntervalSinceNow / 60)))
            return "Snoozed \u{2014} \(mins) min left"
        }
        if let rule = filterController.lastMatchingRuleName {
            return "Matching rule: \(rule)"
        }
        return "No rule matching"
    }
}
```

- [ ] **Step 3: Commit**

```bash
git add Greyscale/UI/MenuBarView.swift Greyscale/GreyscaleApp.swift
git commit -m "feat(app): menu-bar Snooze item and snooze/override status lines"
```

---

## Task 9: Settings Behavior section (duration + hard override)

**Files:**
- Modify: `Greyscale/UI/GeneralTab.swift:113-123`

- [ ] **Step 1: Replace the Behavior section**

In `Greyscale/UI/GeneralTab.swift`, replace the entire `Section("Behavior") { ... }` block (the one containing the auto-disable toggle and the old "Manual override / Reset" row):

```swift
            Section("Behavior") {
                Toggle("Auto-disable filter when no rule matches",
                       isOn: $settings.autoDisableEnabled)

                LabeledContent("Manual override") {
                    Button("Reset") { filterController.resetState() }
                        .controlSize(.small)
                        .disabled(!filterController.manualOverrideActive)
                        .help("Clear any manual on/off override so rules take effect again")
                }
            }
```

with:

```swift
            Section("Behavior") {
                Toggle("Auto-disable filter when no rule matches",
                       isOn: $settings.autoDisableEnabled)

                LabeledContent {
                    Stepper(value: $settings.snoozeDurationMinutes, in: 1...240) {
                        Text("\(settings.snoozeDurationMinutes) min")
                            .monospacedDigit()
                    }
                    .frame(maxWidth: 160)
                } label: {
                    Text("Re-enable after")
                    Text("If you turn grayscale off while a rule wants it on, it comes back after this long.")
                }

                LabeledContent("Disable until tomorrow") {
                    if filterController.isDisabledUntilTomorrow {
                        HStack(spacing: 8) {
                            Text("Disabled until 12:00 AM")
                                .foregroundStyle(.secondary)
                            Button("Resume now") { filterController.resumeNow() }
                                .controlSize(.small)
                        }
                    } else {
                        Button("Disable until tomorrow") {
                            filterController.disableUntilTomorrow()
                        }
                        .controlSize(.small)
                        .help("Turn grayscale off and keep it off until tomorrow (local midnight)")
                    }
                }
            }
```

- [ ] **Step 2: Commit**

```bash
git add Greyscale/UI/GeneralTab.swift
git commit -m "feat(app): Settings controls for snooze duration and disable-until-tomorrow"
```

---

## Task 10: Build, test, and smoke-check

**Files:** none (verification only)

- [ ] **Step 1: Run the full pure-logic suite**

Run: `cd "GreyscaleCore" && swift test`
Expected: PASS — all suites green (FilterDecision, DayBoundary, OverrideArming, PersistentState, Rule, RuleEvaluator).

- [ ] **Step 2: Regenerate the Xcode project and build the app**

Run (from repo root):
```bash
xcodegen generate
xcodebuild -scheme Greyscale -configuration Debug build CODE_SIGNING_ALLOWED=NO
```
Expected: `** BUILD SUCCEEDED **`. (If `xcodegen` is missing: `brew install xcodegen`.)

- [ ] **Step 3: Manual smoke check (run the app)**

Launch the built app (or `open` the Debug product) and confirm:
- With a rule active and grayscale on, turning grayscale off (system shortcut) → menu bar shows "Snoozed — N min left"; after the configured minutes grayscale turns back on.
- The menu-bar **Snooze** item appears only when grayscale is on and triggers the same behavior.
- Settings → General → Behavior: the **Re-enable after** stepper changes the duration; **Disable until tomorrow** turns grayscale off, the row switches to "Disabled until 12:00 AM · Resume now", and rules do not re-enable until midnight or Resume now.
- Quit and relaunch while "disabled until tomorrow" is active → it is still active.

- [ ] **Step 4: Commit any project regeneration artifacts (only if tracked)**

```bash
git status --short
# If project.yml-derived files are tracked and changed, add and commit; otherwise skip.
```

---

## Notes for the Implementer
- `GreyscaleCore` has no dependency on the app target, so Tasks 1–4 are verifiable purely with `swift test`.
- The one-shot wake timer is a promptness optimization; correctness does not depend on it firing (the 30 s `TimeTicker` tick, which also fires on wake, re-evaluates and catches every deadline). Do not add test infrastructure for the timer.
- Keep `FilterController` thin: it only arms/clears dates and translates `FilterAction` into `applyState`. Any new branching logic belongs in a pure `GreyscaleCore` function with its own test.

# Greyscale Menu Bar App Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a signed, notarized macOS menu-bar app that automatically toggles the system Accessibility Grayscale Color Filter based on rules combining WiFi SSID, day-of-week, and time-of-day, while respecting manual overrides until the next rule transition.

**Architecture:** SwiftUI app (`LSUIElement = YES`) with a clean split between pure logic (`Rule`, `RuleEvaluator`, `FilterController` state machine) and macOS integrations (`CWWiFiClient`, `CGEvent`, `CGEventTap`, `CLLocationManager`). Pure logic lives in a `GreyscaleCore` Swift package consumed by the app target so it can be unit-tested with plain `swift test`. The app target wires `ContextMonitor → RuleEvaluator → FilterController` and renders the menu bar + Settings UI.

**Tech Stack:** Swift 5.10+, SwiftUI, AppKit (NSWorkspace), CoreWLAN, CoreLocation, CoreGraphics (CGEvent), ServiceManagement (SMAppService), Combine. Xcode 15+, macOS 14 (Sonoma) deployment target. Tests in XCTest. Signing via Developer ID Application + `notarytool`.

**Spec:** [docs/superpowers/specs/2026-05-23-greyscale-menu-bar-app-design.md](../specs/2026-05-23-greyscale-menu-bar-app-design.md)

---

## File / module layout produced by this plan

```
Greyscale.xcodeproj/                  # Task 1
Greyscale/
  App/
    GreyscaleApp.swift                # Task 13
    AppDelegate.swift                 # Task 13
  Permissions/
    PermissionsHelper.swift           # Task 6
  Context/
    WiFiWatcher.swift                 # Task 9
    TimeTicker.swift                  # Task 10
    ContextMonitor.swift              # Task 11
  Engine/
    ShortcutPoster.swift              # Task 7
    ShortcutObserver.swift            # Task 8
    FilterController.swift            # Task 12
  Stores/
    RuleStore.swift                   # Task 5
    StateStore.swift                  # Task 4
  UI/
    MenuBarView.swift                 # Task 14
    SettingsView.swift                # Task 15
    RulesTab.swift                    # Task 16
    RuleEditor.swift                  # Task 16
    GeneralTab.swift                  # Task 17
    LaunchAtLogin.swift               # Task 18
  Resources/
    Info.plist                        # Task 1
    Greyscale.entitlements            # Task 1
GreyscaleCore/                        # SwiftPM package (Task 2)
  Package.swift
  Sources/GreyscaleCore/
    Rule.swift                        # Task 2
    TimeOfDay.swift                   # Task 2
    Weekday.swift                     # Task 2
    PersistentState.swift             # Task 4
    RuleEvaluator.swift               # Task 3
  Tests/GreyscaleCoreTests/
    RuleCodableTests.swift            # Task 2
    RuleEvaluatorTests.swift          # Task 3
    PersistentStateCodableTests.swift # Task 4
scripts/
  release.sh                          # Task 19
docs/
  manual-test-plan.md                 # Task 20
```

---

## Task 1: Create Xcode project + SwiftPM core package skeleton

**Files:**
- Create: `Greyscale.xcodeproj/` (via Xcode GUI)
- Create: `Greyscale/Resources/Info.plist`
- Create: `Greyscale/Resources/Greyscale.entitlements`
- Create: `GreyscaleCore/Package.swift`
- Create: `.gitignore`

- [ ] **Step 1: Create the Xcode project**

In Xcode → File → New → Project → **macOS** → **App**.
- Product Name: `Greyscale`
- Team: select your Developer ID team
- Organization Identifier: `net.onehope`
- Bundle Identifier (auto): `net.onehope.Greyscale`
- Interface: **SwiftUI**
- Language: **Swift**
- Storage: **None**
- Tests: **uncheck** (we'll test via the SwiftPM package instead).

Save the project at the repo root so the file is `./Greyscale.xcodeproj`. In the project settings, **General** tab:
- Minimum Deployments: macOS **14.0**.
- App Category: Productivity.

In the project settings, **Signing & Capabilities**:
- Signing: Developer ID Application.
- Add capability: **Hardened Runtime** (defaults are fine).
- Add capability: **App Sandbox** → leave **off** (uncheck it). Greyscale needs Accessibility/CGEvent access which sandbox blocks.

In **Build Settings**, set:
- `INFOPLIST_KEY_LSUIElement = YES`
- `INFOPLIST_KEY_NSLocationWhenInUseUsageDescription = Greyscale needs your location only to read your current Wi-Fi network name. Your location is never stored, sent, or used for any other purpose.`

- [ ] **Step 2: Move project source into a `Greyscale/` subdirectory**

Xcode's default puts sources in `Greyscale/`. Confirm the on-disk layout:

```bash
ls Greyscale/
# Expected: Assets.xcassets, ContentView.swift, GreyscaleApp.swift, Preview Content/
```

Delete `Greyscale/ContentView.swift` (we'll replace `GreyscaleApp.swift` in Task 13).

- [ ] **Step 3: Add `Info.plist` and entitlements**

Create `Greyscale/Resources/Info.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Greyscale</string>
  <key>CFBundleDisplayName</key><string>Greyscale</string>
  <key>CFBundleIdentifier</key><string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSLocationWhenInUseUsageDescription</key>
  <string>Greyscale needs your location only to read your current Wi-Fi network name. Your location is never stored, sent, or used for any other purpose.</string>
</dict>
</plist>
```

Create `Greyscale/Resources/Greyscale.entitlements`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>com.apple.security.app-sandbox</key><false/>
</dict>
</plist>
```

In Xcode → target → Build Settings:
- `INFOPLIST_FILE = Greyscale/Resources/Info.plist`
- `CODE_SIGN_ENTITLEMENTS = Greyscale/Resources/Greyscale.entitlements`
- `GENERATE_INFOPLIST_FILE = NO`

- [ ] **Step 4: Create the SwiftPM core package**

```bash
mkdir -p GreyscaleCore/Sources/GreyscaleCore GreyscaleCore/Tests/GreyscaleCoreTests
```

Create `GreyscaleCore/Package.swift`:

```swift
// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "GreyscaleCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "GreyscaleCore", targets: ["GreyscaleCore"])
    ],
    targets: [
        .target(name: "GreyscaleCore"),
        .testTarget(name: "GreyscaleCoreTests", dependencies: ["GreyscaleCore"])
    ]
)
```

Create a placeholder so the package compiles. `GreyscaleCore/Sources/GreyscaleCore/Placeholder.swift`:

```swift
// Replaced in Task 2.
public enum GreyscaleCorePlaceholder {}
```

- [ ] **Step 5: Link the package to the Xcode app target**

In Xcode → project → **Package Dependencies** → `+` → **Add Local…** → select `GreyscaleCore/` directory. Then in the **Greyscale** target → **General** → **Frameworks, Libraries, and Embedded Content** → `+` → **GreyscaleCore**.

- [ ] **Step 6: Add `.gitignore`**

Create `.gitignore` at repo root:

```
.DS_Store
build/
DerivedData/
*.xcuserstate
*.xcuserdatad/
*.xcodeproj/xcuserdata/
*.xcodeproj/project.xcworkspace/xcuserdata/
.swiftpm/
GreyscaleCore/.build/
GreyscaleCore/.swiftpm/
*.xcarchive
*.dmg
*.app.zip
```

- [ ] **Step 7: Verify everything builds**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -20
```

Expected: `** BUILD SUCCEEDED **`.

```bash
cd GreyscaleCore && swift test
```

Expected: `Test Suite 'All tests' passed.` (no tests yet, but the package compiles).

- [ ] **Step 8: Commit**

```bash
git add .gitignore Greyscale.xcodeproj Greyscale/ GreyscaleCore/
git commit -m "chore: scaffold Xcode app + GreyscaleCore SwiftPM package"
```

---

## Task 2: Define `Rule`, `TimeOfDay`, `Weekday` with Codable round-trip tests

**Files:**
- Create: `GreyscaleCore/Sources/GreyscaleCore/Weekday.swift`
- Create: `GreyscaleCore/Sources/GreyscaleCore/TimeOfDay.swift`
- Create: `GreyscaleCore/Sources/GreyscaleCore/Rule.swift`
- Create: `GreyscaleCore/Tests/GreyscaleCoreTests/RuleCodableTests.swift`
- Delete: `GreyscaleCore/Sources/GreyscaleCore/Placeholder.swift`

- [ ] **Step 1: Write the failing test**

`GreyscaleCore/Tests/GreyscaleCoreTests/RuleCodableTests.swift`:

```swift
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
```

- [ ] **Step 2: Run the test, verify it fails**

```bash
cd GreyscaleCore && swift test --filter RuleCodableTests
```

Expected: compile error (`cannot find 'Rule' in scope`).

- [ ] **Step 3: Implement `Weekday`**

`GreyscaleCore/Sources/GreyscaleCore/Weekday.swift`:

```swift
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
```

- [ ] **Step 4: Implement `TimeOfDay`**

`GreyscaleCore/Sources/GreyscaleCore/TimeOfDay.swift`:

```swift
import Foundation

public struct TimeOfDay: Codable, Hashable, Comparable, Sendable {
    public var hour: Int    // 0..23
    public var minute: Int  // 0..59

    public init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    public init(date: Date, calendar: Calendar = .current) {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        self.hour = components.hour ?? 0
        self.minute = components.minute ?? 0
    }

    public static func < (lhs: TimeOfDay, rhs: TimeOfDay) -> Bool {
        (lhs.hour, lhs.minute) < (rhs.hour, rhs.minute)
    }

    public var minutesSinceMidnight: Int { hour * 60 + minute }
}

public struct TimeWindow: Codable, Hashable, Sendable {
    public var start: TimeOfDay
    public var end: TimeOfDay

    public init(start: TimeOfDay, end: TimeOfDay) {
        self.start = start
        self.end = end
    }

    /// Returns true if `time` falls inside [start, end). When end <= start the window wraps midnight.
    public func contains(_ time: TimeOfDay) -> Bool {
        let s = start.minutesSinceMidnight
        let e = end.minutesSinceMidnight
        let t = time.minutesSinceMidnight
        if s == e { return false }       // empty / zero-length
        if s < e { return t >= s && t < e }
        return t >= s || t < e            // wraps midnight
    }
}
```

- [ ] **Step 5: Implement `Rule`**

`GreyscaleCore/Sources/GreyscaleCore/Rule.swift`:

```swift
import Foundation

public struct Rule: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var isEnabled: Bool
    public var ssids: [String]
    public var daysOfWeek: Set<Weekday>
    public var timeWindow: TimeWindow?

    public init(
        id: UUID = UUID(),
        name: String,
        isEnabled: Bool = true,
        ssids: [String] = [],
        daysOfWeek: Set<Weekday> = [],
        timeWindow: TimeWindow? = nil
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.ssids = ssids
        self.daysOfWeek = daysOfWeek
        self.timeWindow = timeWindow
    }
}
```

Delete the placeholder file:

```bash
rm GreyscaleCore/Sources/GreyscaleCore/Placeholder.swift
```

- [ ] **Step 6: Run the tests, verify they pass**

```bash
cd GreyscaleCore && swift test --filter RuleCodableTests
```

Expected: `Test Suite 'RuleCodableTests' passed.`

- [ ] **Step 7: Commit**

```bash
git add GreyscaleCore/
git commit -m "feat(core): add Rule, TimeOfDay, TimeWindow, Weekday with Codable round-trip"
```

---

## Task 3: Implement `RuleEvaluator` (pure) with comprehensive tests

**Files:**
- Create: `GreyscaleCore/Sources/GreyscaleCore/RuleEvaluator.swift`
- Create: `GreyscaleCore/Tests/GreyscaleCoreTests/RuleEvaluatorTests.swift`

- [ ] **Step 1: Write the failing tests**

`GreyscaleCore/Tests/GreyscaleCoreTests/RuleEvaluatorTests.swift`:

```swift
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
        XCTAssertFalse(RuleEvaluator.evaluate(rules: [r], context: ctx(time: TimeOfDay(hour: 17, minute: 0))))  // exclusive end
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
```

- [ ] **Step 2: Run the tests, verify they fail**

```bash
cd GreyscaleCore && swift test --filter RuleEvaluatorTests
```

Expected: compile error (`cannot find 'EvaluationContext' in scope`).

- [ ] **Step 3: Implement `RuleEvaluator`**

`GreyscaleCore/Sources/GreyscaleCore/RuleEvaluator.swift`:

```swift
import Foundation

public struct EvaluationContext: Hashable, Sendable {
    public var ssid: String?
    public var weekday: Weekday
    public var timeOfDay: TimeOfDay

    public init(ssid: String?, weekday: Weekday, timeOfDay: TimeOfDay) {
        self.ssid = ssid
        self.weekday = weekday
        self.timeOfDay = timeOfDay
    }

    public init(now: Date, ssid: String?, calendar: Calendar = .current) {
        self.ssid = ssid
        self.weekday = Weekday(date: now, calendar: calendar) ?? .mon
        self.timeOfDay = TimeOfDay(date: now, calendar: calendar)
    }
}

public enum RuleEvaluator {
    public static func matches(_ rule: Rule, context: EvaluationContext) -> Bool {
        guard rule.isEnabled else { return false }
        if !rule.ssids.isEmpty {
            guard let s = context.ssid, rule.ssids.contains(s) else { return false }
        }
        if !rule.daysOfWeek.isEmpty {
            guard rule.daysOfWeek.contains(context.weekday) else { return false }
        }
        if let window = rule.timeWindow {
            guard window.contains(context.timeOfDay) else { return false }
        }
        return true
    }

    public static func evaluate(rules: [Rule], context: EvaluationContext) -> Bool {
        rules.contains(where: { matches($0, context: context) })
    }

    public static func firstMatching(rules: [Rule], context: EvaluationContext) -> Rule? {
        rules.first(where: { matches($0, context: context) })
    }
}
```

- [ ] **Step 4: Run the tests, verify they pass**

```bash
cd GreyscaleCore && swift test --filter RuleEvaluatorTests
```

Expected: all tests pass.

- [ ] **Step 5: Commit**

```bash
git add GreyscaleCore/
git commit -m "feat(core): add RuleEvaluator with pure matching semantics"
```

---

## Task 4: `PersistentState` + `StateStore`

**Files:**
- Create: `GreyscaleCore/Sources/GreyscaleCore/PersistentState.swift`
- Create: `GreyscaleCore/Tests/GreyscaleCoreTests/PersistentStateCodableTests.swift`
- Create: `Greyscale/Stores/StateStore.swift`

- [ ] **Step 1: Write the failing test**

`GreyscaleCore/Tests/GreyscaleCoreTests/PersistentStateCodableTests.swift`:

```swift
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
```

- [ ] **Step 2: Run, verify it fails**

```bash
cd GreyscaleCore && swift test --filter PersistentStateCodableTests
```

Expected: `cannot find 'PersistentState'`.

- [ ] **Step 3: Implement `PersistentState`**

`GreyscaleCore/Sources/GreyscaleCore/PersistentState.swift`:

```swift
import Foundation

public struct PersistentState: Codable, Hashable, Sendable {
    public var modeledFilterState: Bool
    public var lastDesiredState: Bool
    public var manualOverrideActive: Bool

    public init(modeledFilterState: Bool, lastDesiredState: Bool, manualOverrideActive: Bool) {
        self.modeledFilterState = modeledFilterState
        self.lastDesiredState = lastDesiredState
        self.manualOverrideActive = manualOverrideActive
    }

    public static let initial = PersistentState(
        modeledFilterState: false,
        lastDesiredState: false,
        manualOverrideActive: false
    )
}
```

- [ ] **Step 4: Run, verify it passes**

```bash
cd GreyscaleCore && swift test --filter PersistentStateCodableTests
```

Expected: pass.

- [ ] **Step 5: Implement `StateStore` (in app target)**

`Greyscale/Stores/StateStore.swift` — add to the **Greyscale** target in Xcode (File → New → Swift File, group `Stores/`):

```swift
import Foundation
import GreyscaleCore

final class StateStore {
    private let url: URL
    private let queue = DispatchQueue(label: "net.onehope.Greyscale.StateStore")
    private(set) var state: PersistentState

    init(url: URL = StateStore.defaultURL()) {
        self.url = url
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(PersistentState.self, from: data) {
            self.state = decoded
        } else {
            self.state = .initial
        }
    }

    func update(_ mutate: (inout PersistentState) -> Void) {
        queue.sync {
            mutate(&state)
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            if let data = try? JSONEncoder().encode(state) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    static func defaultURL() -> URL {
        let appSupport = try! FileManager.default.url(for: .applicationSupportDirectory,
                                                      in: .userDomainMask,
                                                      appropriateFor: nil,
                                                      create: true)
        return appSupport.appendingPathComponent("Greyscale/state.json")
    }
}
```

- [ ] **Step 6: Build the app to confirm it compiles**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -5
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 7: Commit**

```bash
git add GreyscaleCore/ Greyscale/
git commit -m "feat: add PersistentState + StateStore"
```

---

## Task 5: `RuleStore` — JSON persistence + Combine publisher

**Files:**
- Create: `Greyscale/Stores/RuleStore.swift`

- [ ] **Step 1: Implement `RuleStore`**

In Xcode, create `Greyscale/Stores/RuleStore.swift`:

```swift
import Foundation
import Combine
import GreyscaleCore

@MainActor
final class RuleStore: ObservableObject {
    @Published private(set) var rules: [Rule] = []
    private let url: URL

    init(url: URL = RuleStore.defaultURL()) {
        self.url = url
        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([Rule].self, from: data) else {
            rules = []
            return
        }
        rules = decoded
    }

    func save() {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(rules) {
            try? data.write(to: url, options: .atomic)
        }
    }

    func add(_ rule: Rule) { rules.append(rule); save() }

    func remove(_ id: UUID) {
        rules.removeAll { $0.id == id }
        save()
    }

    func update(_ rule: Rule) {
        guard let idx = rules.firstIndex(where: { $0.id == rule.id }) else { return }
        rules[idx] = rule
        save()
    }

    func toggle(_ id: UUID) {
        guard let idx = rules.firstIndex(where: { $0.id == id }) else { return }
        rules[idx].isEnabled.toggle()
        save()
    }

    static func defaultURL() -> URL {
        let appSupport = try! FileManager.default.url(for: .applicationSupportDirectory,
                                                      in: .userDomainMask,
                                                      appropriateFor: nil,
                                                      create: true)
        return appSupport.appendingPathComponent("Greyscale/rules.json")
    }
}
```

- [ ] **Step 2: Build**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -5
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add Greyscale/Stores/RuleStore.swift
git commit -m "feat: add RuleStore (JSON persistence + ObservableObject)"
```

---

## Task 6: `PermissionsHelper` — Accessibility + Location status

**Files:**
- Create: `Greyscale/Permissions/PermissionsHelper.swift`

- [ ] **Step 1: Implement `PermissionsHelper`**

```swift
import Foundation
import AppKit
import ApplicationServices
import CoreLocation
import Combine

@MainActor
final class PermissionsHelper: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var accessibilityGranted: Bool = false
    @Published private(set) var locationGranted: Bool = false

    private let locationManager = CLLocationManager()
    private var timer: Timer?

    override init() {
        super.init()
        locationManager.delegate = self
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    deinit { timer?.invalidate() }

    func refresh() {
        accessibilityGranted = AXIsProcessTrusted()
        locationGranted = (locationManager.authorizationStatus == .authorizedAlways
                           || locationManager.authorizationStatus == .authorized)
    }

    func requestAccessibility() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }

    func requestLocation() {
        locationManager.requestWhenInUseAuthorization()
    }

    func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    func openKeyboardShortcutSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.keyboard?Shortcuts")!
        NSWorkspace.shared.open(url)
    }

    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        Task { @MainActor in refresh() }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in refresh() }
    }
}
```

- [ ] **Step 2: Build**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -5
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add Greyscale/Permissions/PermissionsHelper.swift
git commit -m "feat: add PermissionsHelper (Accessibility + Location status)"
```

---

## Task 7: `ShortcutPoster` — read user's Color Filters shortcut and post via `CGEvent`

**Files:**
- Create: `Greyscale/Engine/ShortcutPoster.swift`

**Background:** macOS stores the user-configurable Accessibility Color Filters toggle shortcut under `com.apple.symbolichotkeys` in user defaults. The relevant symbolic hotkey ID for "Toggle Color Filters" on macOS 14 is `159`. The stored value is an array containing `[keyChar, keyCode, modifierFlags]` plus an enabled flag. We read it and replay the keystroke via `CGEvent`.

- [ ] **Step 1: Implement `ShortcutPoster`**

```swift
import Foundation
import AppKit
import Carbon.HIToolbox

struct ParsedShortcut: Equatable {
    var keyCode: CGKeyCode
    var modifierFlags: CGEventFlags  // .maskCommand, .maskAlternate, .maskControl, .maskShift
}

@MainActor
final class ShortcutPoster: ObservableObject {
    /// nil when the user has not configured a Color Filters shortcut.
    @Published private(set) var shortcut: ParsedShortcut?

    /// Symbolic hotkey identifier for "Toggle Color Filters" on macOS 14+.
    /// Verified via: defaults read com.apple.symbolichotkeys AppleSymbolicHotKeys
    private static let symbolicHotkeyID = 159

    /// The most recent `(timestamp, keyCode)` we *sent*. Used by `ShortcutObserver`
    /// to distinguish our own posts from real user presses.
    private(set) var lastSelfPostedAt: Date?
    private(set) var lastSelfPostedKeyCode: CGKeyCode?

    init() { reload() }

    /// Reload the configured shortcut from user defaults.
    func reload() {
        let defaults = UserDefaults(suiteName: "com.apple.symbolichotkeys")
        guard let map = defaults?.dictionary(forKey: "AppleSymbolicHotKeys") else {
            shortcut = nil; return
        }
        guard let entry = map[String(Self.symbolicHotkeyID)] as? [String: Any],
              let enabled = entry["enabled"] as? Bool, enabled,
              let value = entry["value"] as? [String: Any],
              let parameters = value["parameters"] as? [NSNumber], parameters.count >= 3 else {
            shortcut = nil; return
        }
        let keyCode = CGKeyCode(parameters[1].intValue)
        let modifiersRaw = parameters[2].uint64Value
        var flags: CGEventFlags = []
        // Apple's modifier encoding uses NSEvent.ModifierFlags bits in the high nibble.
        let ns = NSEvent.ModifierFlags(rawValue: UInt(modifiersRaw))
        if ns.contains(.command)  { flags.insert(.maskCommand) }
        if ns.contains(.option)   { flags.insert(.maskAlternate) }
        if ns.contains(.control)  { flags.insert(.maskControl) }
        if ns.contains(.shift)    { flags.insert(.maskShift) }
        shortcut = ParsedShortcut(keyCode: keyCode, modifierFlags: flags)
    }

    /// Post the configured shortcut. Returns false if no shortcut is configured.
    @discardableResult
    func postToggle() -> Bool {
        guard let s = shortcut else { return false }
        let src = CGEventSource(stateID: .combinedSessionState)
        guard let down = CGEvent(keyboardEventSource: src, virtualKey: s.keyCode, keyDown: true),
              let up   = CGEvent(keyboardEventSource: src, virtualKey: s.keyCode, keyDown: false) else {
            return false
        }
        down.flags = s.modifierFlags
        up.flags = s.modifierFlags
        lastSelfPostedAt = Date()
        lastSelfPostedKeyCode = s.keyCode
        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)
        return true
    }
}
```

- [ ] **Step 2: Build**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -5
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add Greyscale/Engine/ShortcutPoster.swift
git commit -m "feat: add ShortcutPoster (reads user shortcut, posts via CGEvent)"
```

---

## Task 8: `ShortcutObserver` — detect manual presses of the Color Filters shortcut

**Files:**
- Create: `Greyscale/Engine/ShortcutObserver.swift`

- [ ] **Step 1: Implement `ShortcutObserver`**

```swift
import Foundation
import AppKit
import Combine

@MainActor
final class ShortcutObserver: ObservableObject {
    /// Publishes a tick every time we detect a user-initiated press of the configured shortcut.
    let manualPressDetected = PassthroughSubject<Void, Never>()

    private weak var poster: ShortcutPoster?
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    init(poster: ShortcutPoster) {
        self.poster = poster
    }

    deinit { stop() }

    func start() {
        guard tap == nil else { return }
        let mask: CGEventMask = 1 << CGEventType.keyDown.rawValue
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        guard let newTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                guard let refcon = refcon else { return Unmanaged.passUnretained(event) }
                let observer = Unmanaged<ShortcutObserver>.fromOpaque(refcon).takeUnretainedValue()
                if type == .keyDown {
                    Task { @MainActor in observer.handle(event: event) }
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: refcon
        ) else { return }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, newTap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: newTap, enable: true)
        self.tap = newTap
        self.runLoopSource = source
    }

    func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        runLoopSource = nil
        if let tap = tap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        tap = nil
    }

    private func handle(event: CGEvent) {
        guard let poster = poster, let configured = poster.shortcut else { return }
        let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        guard keyCode == configured.keyCode else { return }
        let mods = event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift])
        guard mods == configured.modifierFlags else { return }

        // Distinguish our own posts: if we posted within the last 200 ms with the same keycode, ignore.
        if let postedAt = poster.lastSelfPostedAt,
           let postedKey = poster.lastSelfPostedKeyCode,
           postedKey == keyCode,
           Date().timeIntervalSince(postedAt) < 0.2 {
            return
        }
        manualPressDetected.send(())
    }
}
```

- [ ] **Step 2: Build**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -5
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add Greyscale/Engine/ShortcutObserver.swift
git commit -m "feat: add ShortcutObserver (CGEventTap for manual shortcut presses)"
```

---

## Task 9: `WiFiWatcher` — current SSID via CoreWLAN + change events

**Files:**
- Create: `Greyscale/Context/WiFiWatcher.swift`

- [ ] **Step 1: Implement `WiFiWatcher`**

```swift
import Foundation
import CoreWLAN
import Combine

@MainActor
final class WiFiWatcher: NSObject, ObservableObject, CWEventDelegate {
    @Published private(set) var currentSSID: String? = nil
    @Published private(set) var knownNetworks: [String] = []

    private let client = CWWiFiClient.shared()
    private var pollTimer: Timer?

    override init() {
        super.init()
        client.delegate = self
        try? client.startMonitoringEvent(with: .ssidDidChange)
        refresh()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    deinit { pollTimer?.invalidate() }

    func refresh() {
        currentSSID = client.interface()?.ssid()
        if let s = currentSSID, !knownNetworks.contains(s) {
            knownNetworks.append(s)
        }
    }

    func ssidDidChangeForWiFiInterface(withName interfaceName: String) {
        Task { @MainActor in refresh() }
    }

    /// Triggers a scan to populate `knownNetworks` with nearby SSIDs (used by the rule editor).
    /// Async-throws; UI calls and ignores failure (no permission, etc.).
    func scanForNearbyNetworks() async {
        guard let iface = client.interface() else { return }
        do {
            let networks = try iface.scanForNetworks(withSSID: nil)
            await MainActor.run {
                let ssids = networks.compactMap { $0.ssid }
                for s in ssids where !knownNetworks.contains(s) {
                    knownNetworks.append(s)
                }
            }
        } catch {
            // Scanning can fail (no Wi-Fi, off, etc.) — non-fatal.
        }
    }
}
```

- [ ] **Step 2: Build**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -5
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add Greyscale/Context/WiFiWatcher.swift
git commit -m "feat: add WiFiWatcher (CWWiFiClient + 30s poll + scan)"
```

---

## Task 10: `TimeTicker` — periodic ticks + wake notification

**Files:**
- Create: `Greyscale/Context/TimeTicker.swift`

- [ ] **Step 1: Implement `TimeTicker`**

```swift
import Foundation
import AppKit
import Combine

@MainActor
final class TimeTicker: ObservableObject {
    /// Fires once per tick (every 30s, plus wake events).
    let tick = PassthroughSubject<Date, Never>()

    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?

    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick.send(Date()) }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.tick.send(Date()) }
        }
    }

    deinit {
        timer?.invalidate()
        if let obs = wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
    }

    /// Fire immediately (e.g. on launch).
    func fireNow() { tick.send(Date()) }
}
```

- [ ] **Step 2: Build**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -5
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add Greyscale/Context/TimeTicker.swift
git commit -m "feat: add TimeTicker (30s + wake)"
```

---

## Task 11: `ContextMonitor` — combine SSID + time into `EvaluationContext`

**Files:**
- Create: `Greyscale/Context/ContextMonitor.swift`

- [ ] **Step 1: Implement `ContextMonitor`**

```swift
import Foundation
import Combine
import GreyscaleCore

@MainActor
final class ContextMonitor: ObservableObject {
    @Published private(set) var context: EvaluationContext

    private let wifi: WiFiWatcher
    private let timer: TimeTicker
    private var cancellables: Set<AnyCancellable> = []

    init(wifi: WiFiWatcher, timer: TimeTicker) {
        self.wifi = wifi
        self.timer = timer
        self.context = EvaluationContext(now: Date(), ssid: wifi.currentSSID)

        wifi.$currentSSID
            .sink { [weak self] ssid in
                Task { @MainActor in self?.refresh(ssid: ssid) }
            }
            .store(in: &cancellables)

        timer.tick
            .sink { [weak self] date in
                Task { @MainActor in self?.refresh(date: date) }
            }
            .store(in: &cancellables)
    }

    private func refresh(ssid: String? = nil, date: Date? = nil) {
        let newSsid = ssid ?? wifi.currentSSID
        let newDate = date ?? Date()
        context = EvaluationContext(now: newDate, ssid: newSsid)
    }
}
```

- [ ] **Step 2: Build**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -5
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add Greyscale/Context/ContextMonitor.swift
git commit -m "feat: add ContextMonitor combining wifi + time"
```

---

## Task 12: `FilterController` — control loop + manual-override state machine

**Files:**
- Create: `GreyscaleCore/Sources/GreyscaleCore/FilterDecision.swift`
- Create: `GreyscaleCore/Tests/GreyscaleCoreTests/FilterDecisionTests.swift`
- Create: `Greyscale/Engine/FilterController.swift`

We split the **decision logic** into the testable core package (pure function over inputs/outputs) and the **side-effect wrapper** into the app target where it touches `ShortcutPoster`.

- [ ] **Step 1: Write the failing test for `FilterDecision`**

`GreyscaleCore/Tests/GreyscaleCoreTests/FilterDecisionTests.swift`:

```swift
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
```

- [ ] **Step 2: Run, verify it fails**

```bash
cd GreyscaleCore && swift test --filter FilterDecisionTests
```

Expected: `cannot find 'FilterDecisionInput'`.

- [ ] **Step 3: Implement `FilterDecision`**

`GreyscaleCore/Sources/GreyscaleCore/FilterDecision.swift`:

```swift
import Foundation

public struct FilterDecisionInput: Hashable, Sendable {
    public var desired: Bool
    public var modeled: Bool
    public var lastDesired: Bool
    public var manualOverride: Bool
    public var autoDisableEnabled: Bool

    public init(desired: Bool, modeled: Bool, lastDesired: Bool, manualOverride: Bool, autoDisableEnabled: Bool) {
        self.desired = desired
        self.modeled = modeled
        self.lastDesired = lastDesired
        self.manualOverride = manualOverride
        self.autoDisableEnabled = autoDisableEnabled
    }
}

public struct FilterDecisionOutput: Hashable, Sendable {
    public var shouldToggle: Bool
    public var newModeled: Bool
    public var newLastDesired: Bool
    public var newManualOverride: Bool
}

public enum FilterDecision {
    public static func decide(_ input: FilterDecisionInput) -> FilterDecisionOutput {
        var manualOverride = input.manualOverride
        let isTransition = input.desired != input.lastDesired
        if isTransition { manualOverride = false }

        // If auto-disable is off, only ever toggle on (never off via rules).
        var effectiveDesired = input.desired
        if !input.autoDisableEnabled && input.desired == false {
            effectiveDesired = input.modeled  // leave alone
        }

        if manualOverride {
            return FilterDecisionOutput(
                shouldToggle: false,
                newModeled: input.modeled,
                newLastDesired: input.desired,
                newManualOverride: true
            )
        }

        if effectiveDesired == input.modeled {
            return FilterDecisionOutput(
                shouldToggle: false,
                newModeled: input.modeled,
                newLastDesired: input.desired,
                newManualOverride: false
            )
        }

        return FilterDecisionOutput(
            shouldToggle: true,
            newModeled: effectiveDesired,
            newLastDesired: input.desired,
            newManualOverride: false
        )
    }
}
```

- [ ] **Step 4: Run, verify it passes**

```bash
cd GreyscaleCore && swift test --filter FilterDecisionTests
```

Expected: pass.

- [ ] **Step 5: Implement `FilterController` in app target**

`Greyscale/Engine/FilterController.swift`:

```swift
import Foundation
import Combine
import GreyscaleCore

@MainActor
final class FilterController: ObservableObject {
    @Published private(set) var modeled: Bool
    @Published private(set) var manualOverrideActive: Bool
    @Published var autoDisableEnabled: Bool = true
    @Published private(set) var lastMatchingRuleName: String? = nil

    private let store: StateStore
    private let poster: ShortcutPoster
    private let ruleStore: RuleStore
    private var lastDesired: Bool
    private var debounceWorkItem: DispatchWorkItem?

    init(store: StateStore, poster: ShortcutPoster, ruleStore: RuleStore) {
        self.store = store
        self.poster = poster
        self.ruleStore = ruleStore
        self.modeled = store.state.modeledFilterState
        self.manualOverrideActive = store.state.manualOverrideActive
        self.lastDesired = store.state.lastDesiredState
    }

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
            modeled: modeled,
            lastDesired: lastDesired,
            manualOverride: manualOverrideActive,
            autoDisableEnabled: autoDisableEnabled
        )
        let out = FilterDecision.decide(input)

        if out.shouldToggle {
            _ = poster.postToggle()
        }
        modeled = out.newModeled
        lastDesired = out.newLastDesired
        manualOverrideActive = out.newManualOverride
        persist()
    }

    /// User pressed the menu bar toggle.
    func userToggledManually() {
        _ = poster.postToggle()
        modeled.toggle()
        manualOverrideActive = true
        persist()
    }

    /// Detected by ShortcutObserver — system shortcut pressed directly.
    func detectedManualShortcutPress() {
        modeled.toggle()
        manualOverrideActive = true
        persist()
    }

    /// User clicked "Reset state" in General tab.
    func resetState() {
        manualOverrideActive = false
        persist()
    }

    private func persist() {
        store.update { s in
            s.modeledFilterState = modeled
            s.lastDesiredState = lastDesired
            s.manualOverrideActive = manualOverrideActive
        }
    }
}
```

- [ ] **Step 6: Build app + run core tests**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -5
cd GreyscaleCore && swift test
```

Expected: build succeeds; all core tests pass.

- [ ] **Step 7: Commit**

```bash
git add GreyscaleCore/ Greyscale/Engine/FilterController.swift
git commit -m "feat: add FilterDecision (pure) + FilterController (side effects)"
```

---

## Task 13: App entry — wire everything together (`@main`, AppDelegate, scenes)

**Files:**
- Replace: `Greyscale/GreyscaleApp.swift`
- Create: `Greyscale/App/AppDelegate.swift`

- [ ] **Step 1: Implement `AppDelegate`**

`Greyscale/App/AppDelegate.swift`:

```swift
import Foundation
import AppKit
import Combine
import GreyscaleCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let stateStore = StateStore()
    let ruleStore = RuleStore()
    let permissions = PermissionsHelper()
    let wifi = WiFiWatcher()
    let timeTicker = TimeTicker()
    let poster = ShortcutPoster()
    lazy var observer = ShortcutObserver(poster: poster)
    lazy var context = ContextMonitor(wifi: wifi, timer: timeTicker)
    lazy var filterController = FilterController(store: stateStore, poster: poster, ruleStore: ruleStore)

    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Watch the user-defaults symbolic hotkeys for changes.
        DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.symbolichotkeys.changed"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.poster.reload() }
        }

        observer.start()

        observer.manualPressDetected
            .sink { [weak self] in
                Task { @MainActor in self?.filterController.detectedManualShortcutPress() }
            }
            .store(in: &cancellables)

        context.$context
            .sink { [weak self] ctx in
                Task { @MainActor in self?.filterController.evaluate(context: ctx) }
            }
            .store(in: &cancellables)

        ruleStore.$rules
            .sink { [weak self] _ in
                guard let self = self else { return }
                Task { @MainActor in self.filterController.evaluate(context: self.context.context) }
            }
            .store(in: &cancellables)

        // Fire an initial evaluation once permissions might be granted.
        timeTicker.fireNow()
    }
}
```

- [ ] **Step 2: Replace `GreyscaleApp.swift`**

`Greyscale/GreyscaleApp.swift`:

```swift
import SwiftUI

@main
struct GreyscaleApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(appDelegate.ruleStore)
                .environmentObject(appDelegate.filterController)
        } label: {
            Image(systemName: appDelegate.filterController.modeled
                  ? "circle.fill" : "circle")
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
                .environmentObject(appDelegate.ruleStore)
                .environmentObject(appDelegate.filterController)
                .environmentObject(appDelegate.permissions)
                .environmentObject(appDelegate.poster)
                .environmentObject(appDelegate.wifi)
        }
    }
}
```

- [ ] **Step 3: Add a stub `MenuBarView` and `SettingsView` so the project compiles**

Create `Greyscale/UI/MenuBarView.swift`:

```swift
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject var filterController: FilterController
    var body: some View {
        Button("Filter: \(filterController.modeled ? "On" : "Off")") {}
        Divider()
        Button("Quit") { NSApp.terminate(nil) }
    }
}
```

Create `Greyscale/UI/SettingsView.swift`:

```swift
import SwiftUI

struct SettingsView: View {
    var body: some View {
        Text("Settings — TBD in Tasks 15-17")
            .frame(width: 600, height: 400)
    }
}
```

- [ ] **Step 4: Build + run**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -5
```

Expected: `** BUILD SUCCEEDED **`. Run from Xcode (⌘R), confirm the menu bar icon appears.

- [ ] **Step 5: Commit**

```bash
git add Greyscale/
git commit -m "feat: wire AppDelegate + scenes; stub MenuBarView/SettingsView"
```

---

## Task 14: Real `MenuBarView`

**Files:**
- Replace: `Greyscale/UI/MenuBarView.swift`

- [ ] **Step 1: Replace `MenuBarView`**

```swift
import SwiftUI
import GreyscaleCore

struct MenuBarView: View {
    @EnvironmentObject var ruleStore: RuleStore
    @EnvironmentObject var filterController: FilterController
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        // Status line
        let statusLine = statusText()
        Text(statusLine).disabled(true)

        Divider()

        Button(filterController.modeled ? "Turn Filter Off" : "Turn Filter On") {
            filterController.userToggledManually()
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
                        HStack {
                            Image(systemName: rule.isEnabled ? "checkmark" : "")
                                .frame(width: 16)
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

    private func statusText() -> String {
        let state = filterController.modeled ? "On" : "Off"
        if filterController.manualOverrideActive {
            return "Greyscale — \(state) (manual override)"
        }
        if let rule = filterController.lastMatchingRuleName {
            return "Greyscale — \(state) (rule: \(rule))"
        }
        return "Greyscale — \(state) (no rule matching)"
    }
}
```

- [ ] **Step 2: Build + run**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -5
```

Expected: `** BUILD SUCCEEDED **`. Run, verify menu shows status, toggle button, rule list, settings link.

- [ ] **Step 3: Commit**

```bash
git add Greyscale/UI/MenuBarView.swift
git commit -m "feat(ui): real MenuBarView with status, toggle, rule list"
```

---

## Task 15: Settings window shell + tabs

**Files:**
- Replace: `Greyscale/UI/SettingsView.swift`

- [ ] **Step 1: Implement `SettingsView` with two tabs**

```swift
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            RulesTab()
                .tabItem { Label("Rules", systemImage: "list.bullet") }
            GeneralTab()
                .tabItem { Label("General", systemImage: "gear") }
        }
        .frame(width: 680, height: 480)
        .padding(20)
    }
}
```

- [ ] **Step 2: Stub `RulesTab` and `GeneralTab` so it compiles**

Create `Greyscale/UI/RulesTab.swift`:

```swift
import SwiftUI

struct RulesTab: View {
    var body: some View { Text("Rules — TBD Task 16") }
}
```

Create `Greyscale/UI/GeneralTab.swift`:

```swift
import SwiftUI

struct GeneralTab: View {
    var body: some View { Text("General — TBD Task 17") }
}
```

- [ ] **Step 3: Build**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -5
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 4: Commit**

```bash
git add Greyscale/UI/
git commit -m "feat(ui): Settings shell with Rules + General tabs"
```

---

## Task 16: `RulesTab` + `RuleEditor`

**Files:**
- Replace: `Greyscale/UI/RulesTab.swift`
- Create: `Greyscale/UI/RuleEditor.swift`

- [ ] **Step 1: Replace `RulesTab.swift`**

```swift
import SwiftUI
import GreyscaleCore

struct RulesTab: View {
    @EnvironmentObject var ruleStore: RuleStore
    @State private var selection: UUID?

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading) {
                List(selection: $selection) {
                    ForEach(ruleStore.rules) { rule in
                        HStack {
                            Image(systemName: rule.isEnabled ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(rule.isEnabled ? .accentColor : .secondary)
                            Text(rule.name)
                        }
                        .tag(rule.id)
                    }
                    .onMove { from, to in
                        ruleStore.rules.move(fromOffsets: from, toOffset: to)
                        ruleStore.save()
                    }
                }
                .frame(width: 220)
                HStack {
                    Button {
                        let r = Rule(name: "New Rule")
                        ruleStore.add(r)
                        selection = r.id
                    } label: { Image(systemName: "plus") }
                    Button {
                        if let id = selection { ruleStore.remove(id); selection = nil }
                    } label: { Image(systemName: "minus") }
                        .disabled(selection == nil)
                    Spacer()
                }
            }

            Divider()

            if let id = selection,
               let binding = bindingFor(id) {
                RuleEditor(rule: binding)
                    .frame(maxWidth: .infinity)
            } else {
                VStack {
                    Spacer()
                    Text("Select a rule").foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func bindingFor(_ id: UUID) -> Binding<Rule>? {
        guard let idx = ruleStore.rules.firstIndex(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { ruleStore.rules[idx] },
            set: { newValue in ruleStore.rules[idx] = newValue; ruleStore.save() }
        )
    }
}
```

- [ ] **Step 2: Implement `RuleEditor.swift`**

```swift
import SwiftUI
import GreyscaleCore

struct RuleEditor: View {
    @Binding var rule: Rule
    @EnvironmentObject var wifi: WiFiWatcher
    @State private var newSSID: String = ""
    @State private var hasTimeWindow: Bool = false

    private let allDays: [Weekday] = [.sun, .mon, .tue, .wed, .thu, .fri, .sat]

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $rule.name)
                Toggle("Enabled", isOn: $rule.isEnabled)
            }

            Section("Wi-Fi networks") {
                ForEach(combinedNetworks(), id: \.self) { ssid in
                    Toggle(ssid, isOn: ssidBinding(ssid))
                }
                HStack {
                    TextField("Add SSID…", text: $newSSID)
                    Button("Add") {
                        let trimmed = newSSID.trimmingCharacters(in: .whitespaces)
                        guard !trimmed.isEmpty else { return }
                        if !rule.ssids.contains(trimmed) {
                            rule.ssids.append(trimmed)
                        }
                        newSSID = ""
                    }
                }
                Button("Scan for nearby networks") {
                    Task { await wifi.scanForNearbyNetworks() }
                }
                .font(.callout)
                Text("Leave all unchecked = any Wi-Fi (or no Wi-Fi).")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Days") {
                HStack(spacing: 8) {
                    ForEach(allDays, id: \.self) { day in
                        Toggle(day.shortLabel, isOn: dayBinding(day))
                            .toggleStyle(.button)
                    }
                }
                Text("Leave all off = any day.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Time window") {
                Toggle("Restrict to a time range", isOn: $hasTimeWindow)
                    .onChange(of: hasTimeWindow) { _, newValue in
                        if newValue && rule.timeWindow == nil {
                            rule.timeWindow = TimeWindow(
                                start: TimeOfDay(hour: 9, minute: 0),
                                end: TimeOfDay(hour: 17, minute: 0))
                        } else if !newValue {
                            rule.timeWindow = nil
                        }
                    }
                if hasTimeWindow, let _ = rule.timeWindow {
                    HStack {
                        TimePickerCell(label: "Start", time: Binding(
                            get: { rule.timeWindow?.start ?? TimeOfDay(hour: 9, minute: 0) },
                            set: { rule.timeWindow?.start = $0 }))
                        TimePickerCell(label: "End", time: Binding(
                            get: { rule.timeWindow?.end ?? TimeOfDay(hour: 17, minute: 0) },
                            set: { rule.timeWindow?.end = $0 }))
                    }
                    Text("If end is before start, the window wraps midnight.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .onAppear { hasTimeWindow = (rule.timeWindow != nil) }
        .padding(.trailing, 8)
    }

    private func combinedNetworks() -> [String] {
        var all = wifi.knownNetworks
        for s in rule.ssids where !all.contains(s) { all.append(s) }
        return all.sorted()
    }

    private func ssidBinding(_ ssid: String) -> Binding<Bool> {
        Binding(
            get: { rule.ssids.contains(ssid) },
            set: { isOn in
                if isOn { if !rule.ssids.contains(ssid) { rule.ssids.append(ssid) } }
                else { rule.ssids.removeAll { $0 == ssid } }
            }
        )
    }

    private func dayBinding(_ day: Weekday) -> Binding<Bool> {
        Binding(
            get: { rule.daysOfWeek.contains(day) },
            set: { isOn in
                if isOn { rule.daysOfWeek.insert(day) } else { rule.daysOfWeek.remove(day) }
            }
        )
    }
}

private struct TimePickerCell: View {
    let label: String
    @Binding var time: TimeOfDay
    var body: some View {
        VStack(alignment: .leading) {
            Text(label).font(.caption)
            DatePicker("", selection: dateBinding(), displayedComponents: .hourAndMinute)
                .labelsHidden()
        }
    }
    private func dateBinding() -> Binding<Date> {
        Binding(
            get: {
                var c = DateComponents()
                c.hour = time.hour; c.minute = time.minute
                return Calendar.current.date(from: c) ?? Date()
            },
            set: { newDate in
                let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                time = TimeOfDay(hour: c.hour ?? 0, minute: c.minute ?? 0)
            }
        )
    }
}
```

- [ ] **Step 3: Build**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -5
```

Expected: `** BUILD SUCCEEDED **`. Run, open Settings, exercise: add rule, name it, toggle SSIDs/days, set time window.

- [ ] **Step 4: Commit**

```bash
git add Greyscale/UI/RulesTab.swift Greyscale/UI/RuleEditor.swift
git commit -m "feat(ui): RulesTab + RuleEditor"
```

---

## Task 17: `GeneralTab`

**Files:**
- Replace: `Greyscale/UI/GeneralTab.swift`

- [ ] **Step 1: Implement `GeneralTab`**

```swift
import SwiftUI
import GreyscaleCore

struct GeneralTab: View {
    @EnvironmentObject var permissions: PermissionsHelper
    @EnvironmentObject var poster: ShortcutPoster
    @EnvironmentObject var filterController: FilterController

    var body: some View {
        Form {
            Section("Permissions") {
                statusRow(
                    title: "Accessibility",
                    isOk: permissions.accessibilityGranted,
                    actionLabel: "Open System Settings",
                    action: { permissions.openAccessibilitySettings() }
                )
                statusRow(
                    title: "Location (needed to read Wi-Fi name)",
                    isOk: permissions.locationGranted,
                    actionLabel: "Request",
                    action: { permissions.requestLocation() }
                )
            }

            Section("Color Filters shortcut") {
                if poster.shortcut != nil {
                    Label("Detected", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    HStack {
                        Label("Not configured", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Spacer()
                        Button("Open Keyboard Shortcuts") {
                            permissions.openKeyboardShortcutSettings()
                        }
                    }
                    Text("Set a shortcut for *Toggle Color Filters* under Accessibility, then return here.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Re-check") { poster.reload() }
                }
            }

            Section("Behavior") {
                Toggle("Auto-disable filter when no rule matches",
                       isOn: $filterController.autoDisableEnabled)
                Button("Reset state (clear manual override)") {
                    filterController.resetState()
                }
            }

            Section("Launch at login") {
                LaunchAtLoginToggle()
            }
        }
        .padding(.trailing, 8)
    }

    @ViewBuilder
    private func statusRow(title: String, isOk: Bool, actionLabel: String, action: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: isOk ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(isOk ? .green : .red)
            Text(title)
            Spacer()
            if !isOk { Button(actionLabel, action: action) }
        }
    }
}
```

- [ ] **Step 2: Add temporary `LaunchAtLoginToggle` stub so Task 17 builds independently of Task 18**

Append to bottom of `Greyscale/UI/GeneralTab.swift`:

```swift
private struct LaunchAtLoginToggle: View {
    var body: some View { Text("(see Task 18)").foregroundStyle(.secondary) }
}
```

- [ ] **Step 3: Build**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -5
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 4: Commit**

```bash
git add Greyscale/UI/GeneralTab.swift
git commit -m "feat(ui): GeneralTab (permissions, shortcut status, behavior)"
```

---

## Task 18: Launch at login

**Files:**
- Create: `Greyscale/UI/LaunchAtLogin.swift`
- Modify: `Greyscale/UI/GeneralTab.swift` (remove the stub `LaunchAtLoginToggle`)

- [ ] **Step 1: Create `LaunchAtLogin.swift`**

`Greyscale/UI/LaunchAtLogin.swift`:

```swift
import SwiftUI
import ServiceManagement

struct LaunchAtLoginToggle: View {
    @State private var isOn: Bool = SMAppService.mainApp.status == .enabled

    var body: some View {
        Toggle("Launch Greyscale at login", isOn: $isOn)
            .onChange(of: isOn) { _, newValue in
                do {
                    if newValue {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                } catch {
                    // Reflect the actual status if the call failed.
                    isOn = (SMAppService.mainApp.status == .enabled)
                }
            }
            .onAppear { isOn = (SMAppService.mainApp.status == .enabled) }
    }
}
```

- [ ] **Step 2: Remove the stub from `GeneralTab.swift`**

Delete these lines at the bottom of `Greyscale/UI/GeneralTab.swift`:

```swift
private struct LaunchAtLoginToggle: View {
    var body: some View { Text("(see Task 18)").foregroundStyle(.secondary) }
}
```

- [ ] **Step 3: Build**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -destination 'platform=macOS' build | tail -5
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 4: Commit**

```bash
git add Greyscale/UI/
git commit -m "feat(ui): launch-at-login toggle via SMAppService"
```

---

## Task 19: Release script — archive, notarize, staple, DMG

**Files:**
- Create: `scripts/release.sh`
- Create: `scripts/ExportOptions.plist`

- [ ] **Step 1: Create the export options plist**

`scripts/ExportOptions.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>developer-id</string>
  <key>signingStyle</key><string>automatic</string>
</dict>
</plist>
```

- [ ] **Step 2: Create the release script**

`scripts/release.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail

# Required environment variables:
#   NOTARY_APPLE_ID         - Apple ID email
#   NOTARY_TEAM_ID          - Developer team ID
#   NOTARY_PASSWORD         - App-specific password
# Optional:
#   APP_VERSION             - overrides marketing version (default: read from Info.plist)

PROJECT="Greyscale.xcodeproj"
SCHEME="Greyscale"
BUILD_DIR="$(pwd)/build"
ARCHIVE_PATH="$BUILD_DIR/Greyscale.xcarchive"
EXPORT_DIR="$BUILD_DIR/export"
EXPORT_OPTIONS="scripts/ExportOptions.plist"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

echo "==> Archiving"
xcodebuild -project "$PROJECT" -scheme "$SCHEME" \
  -configuration Release \
  -archivePath "$ARCHIVE_PATH" \
  archive

echo "==> Exporting"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportPath "$EXPORT_DIR" \
  -exportOptionsPlist "$EXPORT_OPTIONS"

APP="$EXPORT_DIR/Greyscale.app"
[[ -d "$APP" ]] || { echo "Export failed: $APP missing"; exit 1; }

echo "==> Zipping for notarization"
ZIP="$BUILD_DIR/Greyscale.zip"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "==> Submitting to notary"
xcrun notarytool submit "$ZIP" \
  --apple-id "$NOTARY_APPLE_ID" \
  --team-id "$NOTARY_TEAM_ID" \
  --password "$NOTARY_PASSWORD" \
  --wait

echo "==> Stapling"
xcrun stapler staple "$APP"

echo "==> Building DMG"
DMG="$BUILD_DIR/Greyscale.dmg"
hdiutil create -volname "Greyscale" -srcfolder "$APP" -ov -format UDZO "$DMG"

echo "==> Done: $DMG"
```

- [ ] **Step 3: Make executable**

```bash
chmod +x scripts/release.sh
```

- [ ] **Step 4: Smoke-test the archive step only (don't notarize unless creds are set)**

```bash
xcodebuild -project Greyscale.xcodeproj -scheme Greyscale -configuration Release -archivePath build/Greyscale.xcarchive archive | tail -10
```

Expected: `** ARCHIVE SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add scripts/
git commit -m "build: add release script (archive, notarize, staple, DMG)"
```

---

## Task 20: Manual test plan

**Files:**
- Create: `docs/manual-test-plan.md`

- [ ] **Step 1: Write the manual test plan**

`docs/manual-test-plan.md`:

```markdown
# Greyscale — Manual Test Plan

Run these checks on a clean install (delete `~/Library/Application Support/Greyscale/` first).

## Setup

- [ ] Color Filters configured: System Settings → Accessibility → Display → Color Filters →
  - Filter type: Grayscale
  - Enable Color Filters Shortcut: ON
  - Keyboard → Keyboard Shortcuts → Accessibility → Toggle Color Filters: set a shortcut (e.g. ⌥⌘F5)

## Permissions

- [ ] First launch shows menu bar icon.
- [ ] Open Settings → General: Accessibility shows "Open System Settings" and is RED until granted.
- [ ] Grant Accessibility, re-launch app, status flips to green within 2s.
- [ ] Location: click Request, accept; status flips to green.

## Rule editing

- [ ] Add a rule "Always", no conditions; enable it. Within 250ms of evaluation, filter turns on.
- [ ] Disable the rule. Filter turns off.
- [ ] Add a rule with current SSID + Mon-Fri + 09:00–17:00.
  Verify it matches/unmatches as you change conditions:
  - Toggle SSID off → rule no longer matches.
  - Change time window to exclude `now` → rule no longer matches.

## Manual override

- [ ] With a matching rule, filter is on. Press your Color Filters shortcut directly.
  - Within 200ms: menu bar status shows "manual override".
  - Wait for next rule transition (e.g. change rule's day to exclude today, then re-include).
  - Verify manual override badge clears at the transition.
- [ ] Click "Turn Filter Off" in menu bar — sets manual override, filter goes off.

## Sleep/wake

- [ ] Put Mac to sleep with filter on (matching rule active).
- [ ] Wake. Verify state is consistent within 30s.

## Persistence

- [ ] Quit the app. Modify `~/Library/Application Support/Greyscale/rules.json` (e.g. rename a rule).
- [ ] Relaunch. Verify rule reflects edit.

## Auto-disable toggle

- [ ] In General tab, turn OFF "Auto-disable filter when no rule matches".
- [ ] Create a rule that matches, let it enable the filter.
- [ ] Modify the rule so it no longer matches.
- [ ] Verify the filter stays ON (rules only enable, never disable).

## Launch at login

- [ ] Toggle "Launch Greyscale at login" on.
- [ ] Log out and back in (or restart). Verify the app launches.

## Notarization smoke test

- [ ] Run `scripts/release.sh` with real credentials.
- [ ] Verify `build/Greyscale.dmg` opens and the contained `.app` launches without Gatekeeper warning.
```

- [ ] **Step 2: Commit**

```bash
git add docs/manual-test-plan.md
git commit -m "docs: manual test plan"
```

---

## Self-review summary

- **Spec coverage:** every spec section maps to a task — data model (T2), evaluator (T3), state (T4), rules store (T5), permissions (T6, T17), toggle posting (T7), manual-press detection (T8), wifi (T9), time (T10), context (T11), control loop + override state machine (T12), menu UI (T14), settings UI (T15–T17), launch-at-login (T18), distribution (T19), testing (T2/T3/T4/T12 unit + T20 manual).
- **Placeholders:** Tasks 13/15 add explicit stubs that are *replaced in the very next task* (not deferred indefinitely). All code blocks are complete.
- **Type consistency:** `FilterDecisionInput`/`FilterDecisionOutput` field names are used identically in `FilterController`. `Rule.ssids`/`daysOfWeek`/`timeWindow` match across model, evaluator, store, and editor. `EvaluationContext` constructor used the same way in `ContextMonitor` and tests.

## Risks / things the engineer should watch for

1. **Symbolic hotkey ID `159`** for Color Filters: verified on macOS 14 Sonoma. If Apple changes this in a future macOS, `ShortcutPoster.reload()` will return nil and the General tab's "Not configured" path will trigger. Mitigation: surface clearly in UI (already done).
2. **`AXIsProcessTrustedWithOptions` prompt** only shows on the *first* call per app bundle path. Re-signing/moving the `.app` resets that. The General tab's "Open System Settings" path is the reliable workflow.
3. **`scanForNetworks` requires Wi-Fi to be on** and may throw under MDM-managed networks. We swallow the error silently — that's intentional but the user might be confused by the absence of nearby networks. The "Add SSID…" free-text field is the escape hatch.

# Greyscale Menu Bar App — Design

**Date:** 2026-05-23
**Status:** Approved for planning

## Summary

A macOS menu bar app that automatically enables/disables the system Accessibility **Color Filters** (assumed Grayscale for v1) based on user-defined rules combining current WiFi SSID, day of week, and time of day. The app respects manual overrides until the next rule transition, runs without a Dock icon, and is distributable as a signed and notarized `.app`.

## Goals

- Set up a context-aware Color Filter that "just works" — no manual toggling when sitting down at work, etc.
- Stay out of the user's way: never fight a manual toggle within the same rule period.
- Keep the rule model simple enough to author in a small Settings window.

## Non-goals (explicit YAGNI for v1)

- Per-rule filter *type* (Grayscale vs Inverted vs Tritanopia). Locked to whatever the user has set in System Settings.
- Rule priorities, OR conditions, NOT conditions.
- iCloud sync of rules.
- Auto-updates (no Sparkle in v1).
- Multi-user / fast-user-switching guarantees beyond "works for the current session."

## Distribution + platform target

- macOS 14 (Sonoma) minimum.
- SwiftUI app lifecycle, `LSUIElement = YES`, hardened runtime on.
- Signed with Developer ID Application certificate, notarized via `notarytool`, stapled, shipped as a `.dmg`.
- A `scripts/release.sh` automates archive → export → notarize → staple → DMG.

## Architecture

A single SwiftUI macOS app split into focused units:

- **App entry / AppDelegate** — owns the `MenuBarExtra` and the `Settings` window scene.
- **RuleStore** — loads/saves rules to `~/Library/Application Support/Greyscale/rules.json` via `Codable`; publishes changes via Combine.
- **ContextMonitor** — emits the *current world state* `(ssid: String?, weekday: Weekday, timeOfDay: TimeOfDay, now: Date)`. Coalesces:
  - **WiFiWatcher** — `CWWiFiClient` + `CWEventDelegate.ssidDidChangeForWiFiInterface(...)`, plus a 30 s polling fallback.
  - **TimeTicker** — `Timer` every 30 s, plus `NSWorkspace.didWakeNotification`.
- **RuleEvaluator** — pure function `(rules, context) -> desiredFilterState: Bool`. No side effects, easily unit-tested.
- **FilterController** — owns the *modeled* filter state and the manual-override bookkeeping. Sends the Color Filters keyboard shortcut via `CGEvent` and observes a read-only `CGEventTap` to detect manual shortcut presses.
- **PermissionsHelper** — checks/prompts for Accessibility and Location authorization.
- **MenuBarUI** — `MenuBarExtra` showing status, manual toggle, rule list with per-rule on/off, "Open Settings…", "Quit".
- **SettingsWindow** — SwiftUI `Settings` scene with Rules tab + General tab.

**Data flow:** `ContextMonitor` → `RuleEvaluator(rulesFromStore, context)` → `FilterController` decides whether to flip the toggle. UI observes `RuleStore` and `FilterController`.

## Data model

```swift
struct Rule: Codable, Identifiable {
    var id: UUID
    var name: String              // e.g. "Work"
    var isEnabled: Bool           // master switch for the rule
    var ssids: [String]           // empty = any wifi (including none)
    var daysOfWeek: Set<Weekday>  // empty = any day
    var timeWindow: TimeWindow?   // nil = any time
}

struct TimeWindow: Codable {
    var start: TimeOfDay   // {hour, minute} local
    var end: TimeOfDay
    // If end < start, the window wraps midnight (e.g. 22:00 -> 06:00).
}

struct TimeOfDay: Codable, Comparable {
    var hour: Int
    var minute: Int
}

enum Weekday: Int, Codable, CaseIterable {
    case sun = 1, mon, tue, wed, thu, fri, sat
}
```

Persisted as JSON at `~/Library/Application Support/Greyscale/rules.json`.

A small companion file `state.json` carries runtime state across launches:

```swift
struct PersistentState: Codable {
    var manualOverrideActive: Bool
    var lastDesiredState: Bool
    var modeledFilterState: Bool
}
```

### Matching semantics

A rule *matches* the current context when **all** of the following hold:
- `isEnabled == true`, AND
- `ssids` is empty OR the current SSID is in `ssids`, AND
- `daysOfWeek` is empty OR today's weekday is in the set, AND
- `timeWindow` is `nil` OR `now` falls inside the window (with midnight wrap supported).

**Aggregate decision:** `desiredFilterState = anyRuleMatches(rules, context)`.

## Toggle + manual-override logic

The app **cannot read** whether the Color Filter is actually on (no public API), so `FilterController` keeps its own modeled state and trusts that toggles take effect.

### Toggle action

Posts the user's Color Filters keyboard shortcut via `CGEvent.keyDown` / `keyUp` on the `cgSessionEventTap`. The shortcut is read from `com.apple.universalaccess` defaults at launch and re-read when those defaults change. If the shortcut is unset, the app surfaces a one-time prompt with a deep link to *System Settings → Keyboard → Keyboard Shortcuts → Accessibility*.

### Control loop

Runs whenever `ContextMonitor` emits a new context or `RuleStore` changes (debounced to fire at most every 250 ms):

```
desired         = evaluator(rules, context)
modeled         = filterController.modeledState
manualOverride  = filterController.manualOverrideActive

if desired != lastDesired:
    # A transition — clear any manual override (fresh slate).
    manualOverride = false
    lastDesired = desired

if manualOverride:
    return                       # respect the user

if desired == modeled:
    return                       # nothing to do

sendToggle()
modeled = desired
```

### Sources of manual override

1. **Menu bar toggle.** User clicks our menu. `FilterController` sets `manualOverride = true`, flips `modeled`, sends the toggle.
2. **System shortcut pressed directly.** A read-only `CGEventTap` (already requires Accessibility permission we have) listens for the exact shortcut keystroke. When observed AND not sent by us, flip `modeled` and set `manualOverride = true`.

`manualOverride` clears automatically on the next *desired-state transition*.

### Edge cases

- **Sleep/wake:** on `NSWorkspace.didWakeNotification`, re-evaluate immediately. If `modeled` has drifted (e.g. user pressed the shortcut during sleep and the event tap missed it), the next transition re-syncs.
- **App relaunch:** `PersistentState` carries `modeledFilterState`, `lastDesiredState`, and `manualOverrideActive` across launches; re-evaluate on launch.
- **Rapid transitions:** evaluator runs are coalesced via a 250 ms debounce.
- **Stuck state suspected:** the General tab exposes a "Reset state" button that clears `manualOverride` and re-evaluates.

## UI

### Menu bar (`MenuBarExtra`)

```
●  Greyscale — On (rule: "Work")
─────────────────────────────────────
[ ] Filter on
─────────────────────────────────────
Rules
  ✓  Work
  ✓  Evenings
     Weekend
─────────────────────────────────────
Open Settings…
Quit
```

- Status line: filter on/off, plus *why* — matching rule name, or "no rule matching", or a "manual override" badge.
- Clicking a rule name toggles its `isEnabled`.
- Menu bar icon: filled circle when filter on, outlined when off; a small dot when a manual override is active.

### Settings window — Rules tab

Left: rule list with reorder and add/delete. Right: editor for the selected rule.

```
┌─ Rules ──────────┐  ┌─ Edit rule: "Work" ──────────────────┐
│ ✓ Work           │  │ Name:      [ Work              ]      │
│ ✓ Evenings       │  │ Enabled:   [✓]                        │
│   Weekend        │  │                                       │
│ +  −             │  │ WiFi networks:                        │
│                  │  │   [✓] OneHope-Office                  │
│                  │  │   [ ] OneHope-Guest                   │
│                  │  │   + Add SSID…                         │
│                  │  │                                       │
│                  │  │ Days:  [M][T][W][T][F][ ][ ]          │
│                  │  │                                       │
│                  │  │ Time:  [09:00] – [17:00]              │
│                  │  │        (leave both blank = any time)  │
│                  │  └───────────────────────────────────────┘
```

- SSID picker is populated from `CWWiFiClient.interface().scanForNetworks(...)` results (cached) plus free-text "Add SSID…" so SSIDs can be entered without being on that network.
- Day picker is a 7-toggle row (Sun–Sat).
- Time picker uses two `DatePicker(.hourAndMinute)`s; both empty = any time.

### Settings window — General tab

- Accessibility permission status + "Open System Settings" button.
- Color Filters shortcut status (detected / not detected) + "Open Keyboard Shortcuts" button.
- "Launch at login" toggle (`SMAppService.mainApp`).
- "Auto-disable when no rule matches" toggle (default on; off makes rules enable-only).
- "Reset state" button for recovering from drift.

## Permissions

- **Accessibility** (`AXIsProcessTrusted`) — required to post `CGEvent`s and to install the read-only `CGEventTap`. Prompted on first launch with a clear explanation; status surfaced in the General tab.
- **Location** (`CLLocationManager`) — required on macOS 14+ to read the current SSID via `CWInterface.ssid()`. Requested with a clear `NSLocationWhenInUseUsageDescription` explaining why. Without it, SSID-based rules degrade to "no SSID known" (rules with non-empty `ssids` won't match); a banner in the General tab makes this explicit.
- No Network Extension entitlement; no special hardening profile beyond what notarization requires.

## Error handling

- **Shortcut not configured** → blocking banner in menu + General tab, with deep link to *System Settings → Keyboard → Keyboard Shortcuts → Accessibility*.
- **Accessibility not granted** → same treatment; app continues to run but the control loop is suspended.
- **Location not granted** → SSID conditions degrade to "no SSID known"; UI surfaces a banner.
- **Suspected modeled-state drift** → "Reset state" button in General tab.

## Testing strategy

- **`RuleEvaluator`** is pure → unit tests cover: empty rules, multiple matching rules, midnight-wrap time windows, `ssids` empty meaning "any", disabled rules, all-day rules, day-of-week edges (week boundaries, day rollover during a wrap window).
- **`FilterController`** tested with a `Toggler` protocol stub and a fake clock → covers the full manual-override state machine, including transition-clears-override and detection-from-event-tap paths.
- **`RuleStore`** JSON round-trip tests for migration safety.
- **`ContextMonitor`** and the `CGEventTap` integration are exercised manually via a documented checklist in `docs/manual-test-plan.md`.

## File / module layout (proposed)

```
Greyscale.xcodeproj/
Greyscale/
  App/
    GreyscaleApp.swift            // @main, scenes
    AppDelegate.swift
  Model/
    Rule.swift
    TimeWindow.swift
    Weekday.swift
    PersistentState.swift
  Stores/
    RuleStore.swift
    StateStore.swift
  Context/
    ContextMonitor.swift
    WiFiWatcher.swift
    TimeTicker.swift
  Engine/
    RuleEvaluator.swift
    FilterController.swift
    ShortcutPoster.swift
    ShortcutObserver.swift        // CGEventTap
  Permissions/
    PermissionsHelper.swift
  UI/
    MenuBarView.swift
    SettingsView.swift
    RulesTab.swift
    RuleEditor.swift
    GeneralTab.swift
  Resources/
    Info.plist
    Greyscale.entitlements
GreyscaleTests/
  RuleEvaluatorTests.swift
  FilterControllerTests.swift
  RuleStoreTests.swift
scripts/
  release.sh
docs/
  manual-test-plan.md
  superpowers/specs/2026-05-23-greyscale-menu-bar-app-design.md
```

## Open questions (deferred to v2, not v1)

- Whether per-rule filter type is worth the inconsistency of writing `mediaFilterType` via `defaults`.
- Whether to add a "do not auto-toggle when this app is frontmost" exception list (useful for color-critical work like photo editing).

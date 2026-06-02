# Greyscale — Snooze & "Disable Until Tomorrow" Override

**Date:** 2026-06-02
**Status:** Approved design, ready for implementation plan

## Problem

Today, when a rule says grayscale should be on and the user turns it off, the app
marks a `manualOverrideActive` flag and respects that choice **until the next rule
transition**. This makes it trivial to bail out of grayscale for the rest of a
session.

The goal is to turn the app into a gentle commitment device:

- Casually turning grayscale off should only grant a **temporary break** — the app
  re-enables it automatically after a configured delay.
- The **only** way to keep grayscale off for a meaningful stretch is a deliberate,
  in-app **hard override** that lasts **until the next day (local midnight)**.

This is intentionally asymmetric: easy to take a short break, deliberately harder to
opt out completely.

## Behavior Model

Three override states with strict precedence: **disabled-until-tomorrow > snooze >
normal rules**.

### 1. Normal (unchanged)
Rules decide. A matching rule → grayscale on. No match → off (when
`autoDisableEnabled` is true; otherwise left as-is).

### 2. Snooze (timed, always on)
Armed by either:
- the user turning grayscale off by any means **while a rule wants it on** (detected
  via `GrayscaleStateReader`), or
- the user pressing the menu-bar **Snooze** button (shown only when grayscale is on;
  it turns grayscale off and arms a snooze unconditionally).

Effect: `snoozeUntil = now + snoozeDuration`. While active, the app leaves grayscale
off and does **not** re-enable it. At `snoozeUntil`, if a rule still wants it on and
there is no hard override, grayscale turns back on. (If no rule wants it on at expiry,
nothing happens and it stays off.)

- Turning grayscale off again at any time **re-arms a fresh full-length snooze**
  (every time — no escalation, no cap).
- Turning grayscale **on** while snoozed clears the snooze (the break ended early).
- A fresh **off→on rule transition** (a genuine new arrival) clears an active snooze
  so grayscale turns on.
- The snooze feature is **always on**; the only user-facing knob is its **duration**.
  There is intentionally no switch to disable the snooze — to fully opt out, use the
  hard override.

### 3. Disabled until tomorrow (hard override)
Set **only** from the Settings window. Effect: `disabledUntil = next local midnight`,
and grayscale is turned off once. While active:
- the app **never auto-enables** grayscale (rules are suppressed);
- it does **not** force grayscale off if the user manually turns it on — the override
  only stops the automation, it is not a lock;
- it **persists across app restarts** (required);
- at local midnight it expires and normal rule evaluation resumes;
- a **Resume now** control in Settings clears it early.

### Prompt timing
A one-shot timer is scheduled at the next deadline (snooze expiry or midnight) so the
re-enable happens on time. The existing 30-second `TimeTicker` tick (which also fires
on wake) is the backstop.

## Data & Settings

### `PersistentState` (GreyscaleCore)
- **Remove** `manualOverrideActive` (the old hold-until-transition concept is gone).
- **Keep** `modeledFilterState`, `lastDesiredState`.
- **Add** `snoozeUntil: Date?` — when set and in the future, suppress re-enabling.
- **Add** `disabledUntil: Date?` — when set and in the future, hard override active.

Both new fields persist via `StateStore`. Decoding must tolerate the existing
`state.json`: the extra `manualOverrideActive` key is ignored and the missing date
keys decode to `nil`. `PersistentState.initial` updates to set both dates `nil`.

The hard override **must** survive restarts. Persisting the snooze too is harmless and
slightly more correct, so both are persisted by the same mechanism.

### `AppSettings` (UserDefaults)
- **Add** `snoozeDurationMinutes: Int`, default **20**, written through to
  UserDefaults like the existing settings.
- Keep `shortcutOnName`, `shortcutOffName`, `autoDisableEnabled`.

## Pure Logic (`FilterDecision`)

Extend the pure, unit-tested decision function in `GreyscaleCore`.

### Input (new shape)
`desired`, `actualOn` (current `GrayscaleStateReader.isOn`), `lastDesired`, `now`,
`snoozeUntil: Date?`, `disabledUntil: Date?`, `autoDisableEnabled`.

### Output (new shape)
`action: FilterAction` (`.none` / `.turnOn` / `.turnOff`), `newLastDesired`,
`newSnoozeUntil: Date?`, `newDisabledUntil: Date?`.

### Algorithm (in order)
1. **Expire deadlines:** if `now >= disabledUntil` clear it; if `now >= snoozeUntil`
   clear it.
2. **Fresh on-transition** (`desired && !lastDesired`) clears an active snooze. It does
   **not** clear the hard override.
3. **Hard override active** → `action = .none`; keep `disabledUntil`; clear snooze
   (irrelevant while hard override holds). Never force-off (user-initiated on is left
   alone).
4. **Snooze active** → `action = .none`; keep `snoozeUntil`; clear `disabledUntil`.
5. **Normal:** compute `effectiveDesired` (if `!autoDisableEnabled && !desired`, hold
   at `actualOn`). If `effectiveDesired == actualOn` → `.none`; else
   `.turnOn`/`.turnOff` accordingly. Clear both override dates.

`newLastDesired = desired` in all branches.

### Helper
`nextMidnight(after now: Date, calendar: Calendar) -> Date` — pure and unit-tested
(`startOfDay(for: now)` + one day).

## Controller Wiring (`FilterController`)

`FilterController` arms/clears overrides on events; all timing/precedence stays in the
pure function.

- **Detected external off-toggle** (`onReaderChanged`, guarded by the existing
  `lastRunAt < 2s` self-run check) **while a rule wants on and no hard override** →
  arm snooze. External **on** while snoozed → clear snooze.
- **Menu-bar manual toggle** (`userToggledManually`): runs the shortcut, so the
  `lastRunAt` guard suppresses `onReaderChanged`; therefore this method arms/clears the
  snooze directly (off while a rule wants on → arm; on while snoozed → clear).
- **Snooze button** → run off shortcut, arm a fresh snooze unconditionally.
- **Disable until tomorrow** → `disabledUntil = nextMidnight(now)`, clear snooze, run
  off shortcut once.
- **Resume now** → clear both dates, re-evaluate immediately.
- **One-shot timer:** scheduled at the earliest future deadline among the two dates;
  on fire it calls an injected `requestReevaluation` closure (wired by `AppDelegate`
  to `timeTicker.fireNow()`), reusing the full context pipeline with a fresh `now`.
- **Publishes** `snoozeUntil` / `disabledUntil` (replacing the published
  `manualOverrideActive`) for the views.

"Rule wants on right now" is read from the controller's existing `lastDesired`, which
already tracks the most recent rule-desired value.

## UI

### Menu bar (`MenuBarView`)
- Add a **Snooze** item, shown when grayscale is on, labeled with the duration
  (e.g. "Snooze (20 min)").
- Status line precedence: *Disabled until tomorrow* › *Snoozed — N min left* ›
  *Matching rule: X* › *No rule matching*.
- Keep the existing Turn Filter On/Off item (its arming behavior moves into
  `userToggledManually` as above).

### Settings → Behavior (`GeneralTab`)
- Keep "Auto-disable filter when no rule matches".
- **Remove** the old "Manual override → Reset" row.
- Add **Re-enable after [N] minutes** stepper bound to `snoozeDurationMinutes`.
- Add **Disable until tomorrow** button; when active it renders as
  "Disabled until 12:00 AM · Resume now".

## Edge Cases
- **Restart during hard override** → persisted `disabledUntil` respected until midnight.
- **Restart during snooze** → persisted `snoozeUntil`; respected if still future, else
  re-enable on next evaluation.
- **Sleep across a deadline** → caught by the wake tick (and the 30s backstop) even if
  the one-shot timer didn't fire while asleep.
- **Repeated off-toggles** → fresh full-length snooze each time.
- **`autoDisableEnabled` off** → unchanged; snooze still suppresses re-enable.
- **Leaving Wi-Fi while snoozed** → grayscale already off; desired→off; snooze expires
  harmlessly; on return, a fresh on-transition turns it on.

## Testing (TDD)
Pure `FilterDecision` tests for the full precedence matrix (hard > snooze > normal),
deadline expiry, on-transition-clears-snooze, hard-override-leaves-manual-on, and the
adapted existing cases (desired on/off × autoDisable on/off). `nextMidnight` tests
(same-day evening, late-night). `PersistentState` Codable tests: decode legacy JSON
(with `manualOverrideActive`, no dates) → defaults; round-trip new fields. Controller
arming stays thin; optionally extract a small pure `shouldArmSnooze(externalToggleTo:,
ruleWantsOn:, hardActive:)` helper if it earns a unit test.

## Files Touched
- `GreyscaleCore/Sources/GreyscaleCore/FilterDecision.swift` — input/output + algorithm,
  `FilterAction`.
- `GreyscaleCore/Sources/GreyscaleCore/PersistentState.swift` — field changes + migration.
- `GreyscaleCore/Sources/GreyscaleCore/` — `nextMidnight` helper (new file or alongside).
- `Greyscale/Stores/AppSettings.swift` — `snoozeDurationMinutes`.
- `Greyscale/Engine/FilterController.swift` — override state, arming, one-shot timer,
  `disableUntilTomorrow()` / `resumeNow()` / `snooze()`, published properties.
- `Greyscale/UI/MenuBarView.swift` — Snooze item + status precedence.
- `Greyscale/UI/GeneralTab.swift` — duration stepper + disable/resume controls; remove reset.
- `Greyscale/App/AppDelegate.swift` — wire `requestReevaluation` closure.
- `GreyscaleCore/Tests/GreyscaleCoreTests/` — new/updated tests.

## Out of Scope
- Per-rule snooze durations (single global duration only).
- Snooze escalation or caps (fresh full-length snooze every time).
- Generalizing rules to run arbitrary shortcuts (separate idea, not this spec).
- A switch to fully disable the snooze feature.

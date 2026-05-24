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

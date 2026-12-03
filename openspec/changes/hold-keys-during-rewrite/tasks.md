# Tasks

## 1. Measure before changing

- [ ] 1.1 Write `scripts/type-during-rewrite.swift`: it posts unmarked key events, as a user would, typing a wrong-layout word, a space, and the next word's first letter after a set gap (0, 20, 40, 80 and 150 ms). Run it against TextEdit with debug logging on. Needs the user, because this harness's synthetic keystrokes are rejected. Verify: the before table (gap → resulting text, `cycle abort` lines) is recorded here and shows the corruption at short gaps.
- [ ] 1.2 Spike: create a disabled active tap at `.headInsertEventTap` on its own thread, enable it, and confirm that a swallowed key never reaches the main listen-only tap and that a re-posted one does, in order. Confirm that it can be created with only Accessibility granted, on a fresh install. Verify: the findings are recorded here, with the log lines.

## 2. The hold

- [ ] 2.1 Add the hold tap to `KeyboardMonitor`: created at startup and disabled, on a dedicated thread, holding key-down, key-up and flags-changed events, passing events with the retype or replay marker. If it cannot be created, log that and leave the hold unavailable. Verify: a unit-level test of the queue (order, pass-through of marked events, cap) passes, and the app logs the tap's creation.
- [ ] 2.2 Begin the hold in `TextConverter.retype` before the first backspace. Then check the real-input flag: if it is set, skip the rewrite and report it as not applied. Verify: a test drives the begin-then-check order through the converter's injected seams.
- [ ] 2.3 Release the hold from the completion path after `LayoutSwitcher.switchTo`, draining the queue with paced re-posts tagged with the replay marker. Keys arriving during the drain join its back. Verify: a test shows that a key queued during the drain is delivered after the earlier ones.
- [ ] 2.4 Cap the hold at 4 s, flushing on expiry. Log `hold: N key(s)` and never the keys. Verify: a test with a stuck rewrite ends the hold at the cap.
- [ ] 2.5 Keep abort-and-restore as the fallback when the hold is unavailable. Verify: with the hold tap forced unavailable, the 1.1 script reproduces today's behaviour and logs `cycle abort`.

## 3. Verify and ship

- [ ] 3.1 Re-run the 1.1 script on the installed build. Verify: every gap gives the converted word followed by the typed letter in the converted layout, with no `cycle abort` and with `hold:` lines in the log.
- [ ] 3.2 Type normally for a day with debug logging on. Verify: no tap-timeout lines and no held key reported lost, and the counts are recorded here.
- [ ] 3.3 Bump `version.json`, write en/uk/ru notes, update `CLAUDE.md` and the user guides where they describe typing during a conversion, and run `openspec validate hold-keys-during-rewrite --strict`. Verify: validation passes.

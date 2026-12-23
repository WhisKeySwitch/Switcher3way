# Tasks

## 1. Readings

- [x] 1.1 `KeyboardMonitor`: store `ProcessInfo.systemUptime` on each key press the main tap's callback receives, after the own-event filter. A time only; no key data. Done: `lastKeyDownUptime`, set in `keyboardCallback` after the marker filter, before the replay branch, so replayed held keys count.
- [x] 1.2 `KeyHold`: add `isTapEnabled`, read under the lock. Done.
- [x] 1.3 Secure input holder: read `kCGSSessionSecureInputPID` from `CGSessionCopyCurrentDictionary()` when `IsSecureEventInputEnabled()` is true; resolve to a bundle id; `unknown` when absent. Done: `AppDelegate.secureInputHolder()`. The key was checked first with a small program (23 December 2026, macOS 27.3): absent with secure input off, present while it called `EnableSecureEventInput()`, absent after. It named VS Code's pid, not the program's: the responsible application (design.md).

## 2. The line

- [x] 2.1 `checkMonitoringHealth`: store the time of each run at the top; when the tap reads off (permissions held), `logAlways` the line before `reenableTap()`. Done. The stored time is cleared where the timer is created, so the first check after monitoring restarts reports `first check`, not a gap that spans the restart.
- [x] 2.2 Confirm by reading that the re-enable, strikes and fault path are unchanged. Read in the diff: the line is one `logAlways` call inserted between the `isTapEnabled` guard and `reenableTap()`; nothing it calls changes state. The timer interval is now a named constant with the same value (2.0 s).

## 3. Verify and record

- [x] 3.1 `openspec validate log-why-the-tap-was-off --strict`. Valid (after the requirement text was shortened below the 500-character warning).
- [x] 3.2 `bash build_app.sh` builds. Built and signed (Developer ID), 23 December 2026. Not installed.
- [x] 3.3 `swift test`, full suite, count and failures as printed. `Test Suite 'All tests' passed`: 218 tests, 1 skipped, 0 failures (23 December 2026).
- [x] 3.4 In the installed app: the next time the tap is found off, read the line. Not something a test can force without changing behaviour; left open until it happens. Read in test build `1.7.12-tapdiag-test-1`, log line 40866: `2026-12-23 16:59:18 +0000: health: tap found off — secureInput=false front=com.viber.osx lastKey=0.0s ago timer=2.86s since last check (+0.86s late) hold=off`, then `tap: re-enable before=false after=true`. Every field present; written before the re-enable as specified. One reading; no cause drawn from it.

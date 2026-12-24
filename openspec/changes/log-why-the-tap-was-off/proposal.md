# Proposal

## Why

The main event tap (`KeyboardMonitor.start`, listen-only) is sometimes found disabled by the 2 s
health check (`AppDelegate.checkMonitoringHealth`). While it is off the app sees no keys, so words
typed in that window get no decision at all. On 23 December 2026 at 15:41:37 UTC a wrong-layout word
was missed this way: the first re-enable failed, the next check re-enabled the tap 2 s later.

The log on the development Mac holds five such episodes:

| When (UTC)        | What the log says                                                                     |
|-------------------|---------------------------------------------------------------------------------------|
| 2026-09-24 12:13  | re-enable failed (strike 1), re-enabled 1 s later                                     |
| 2026-11-13 12:08  | found off, re-enabled at once                                                         |
| 2026-12-03 15:41  | re-enable failed (strike 1); the callback's own "disabled by macOS after a timeout" line follows |
| 2026-12-07 14:03  | found off, re-enabled at once                                                         |
| 2026-12-23 15:41  | re-enable failed (strike 1), re-enabled 2 s later                                     |

Only one of the five carries the callback's timeout line. For the other four the log records that
the tap was off and nothing about the circumstances, so the cause cannot be read from it. This
change records no cause. It makes the next occurrence say what was going on.

## What Changes

- When the health check finds the main tap disabled while permissions are held, it writes one line
  with `logAlways` (so it is there with debug logging off), before it tries to re-enable the tap:
  - whether secure event input is on (`IsSecureEventInputEnabled()`), and the process holding it
    when the system says so;
  - the frontmost application's bundle identifier;
  - seconds since the main tap last saw a key press;
  - how long since the previous health check, and so how late this one ran (main-thread lag);
  - whether `KeyHold`'s tap is enabled.
- Nothing else changes: the re-enable, the strikes and the fault state behave exactly as before.

macOS only. Windows has no event tap that the system disables.

## Capabilities

### Modified Capabilities

- `permission-and-startup-lifecycle`: one added requirement, recording the circumstances whenever
  the health check finds the event tap disabled.

## Impact

- `Sources/Switcher3w/AppDelegate.swift`: the line, and the time of the previous health check.
- `Sources/Switcher3w/KeyboardMonitor.swift`: the time the main tap last saw a key press.
- `Sources/Switcher3w/KeyHold.swift`: a read-only `isTapEnabled`.
- No decision code, no settings, no UI. The log gains no typed text.

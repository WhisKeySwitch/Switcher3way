# Design

## Context

`checkMonitoringHealth` runs on the main thread every 2 s (a repeating `Timer`, hopping through a
`@MainActor` task). When the tap reads as disabled it calls `reenableTap()`, which writes
`tap: re-enable before=… after=…` with `rslog`; the follow-up `health:` lines are `rslog` too. The
callback writes `tap: disabled by macOS after a timeout` with `logAlways`, but only when macOS
delivers that event to it, which it did in one episode of five.

## Decisions

**One line, before the re-enable, on every check that finds the tap off.** Written before the
re-enable so that it describes the state in which the tap was found, not the state after the
attempt. An episode with a failed first re-enable therefore writes two lines, one per check; that is
wanted, since the circumstances may differ between them. `logAlways`, because the episodes this is
for happen in ordinary use with debug logging off.

Format:

```
health: tap found off — secureInput=<true|false>[ pid=<n|unknown>[ (<bundle id>)]] front=<bundle id|none> lastKey=<s>s ago|never timer=<gap>s since last check (+<late>s late) hold=<on|off|none>
```

**Secure input holder.** `IsSecureEventInputEnabled()` is documented. The holding process is not:
`CGSessionCopyCurrentDictionary()` carries it under the undocumented key `kCGSSessionSecureInputPID`.
Measured on the development Mac (macOS 27.3, 23 December 2026) with a small program that called
`EnableSecureEventInput()`: the key was absent before, present while secure input was on, absent
again after `DisableSecureEventInput()`. It named pid 1333, Visual Studio Code, not the program's own
pid: the program ran from VS Code's terminal, so the key names the *responsible* application, which
is the one a user would recognise. The line reads that key when secure input is on, resolves the pid
to a bundle identifier through `NSRunningApplication` when it can, and says `pid=unknown` otherwise.
Nothing depends on the key being there.

**Last key.** The main tap's callback stores `ProcessInfo.systemUptime` on each key press it is
given, after the app's own synthesized events have been filtered out (held keys replayed by
`KeyHold` count: they are the user's). The callback runs on the main run loop, as does the reader,
so the value needs no lock. It is a time, not a key: nothing about the key is stored. `never` until
the first key.

**Timer lag.** The health check stores `systemUptime` each time it runs (at the top, before any
early return). The line reports the gap since the previous run and the amount by which it exceeds
the 2 s interval. The gap includes the task hop, which is part of the main thread's latency. A
`Timer` that misses fires during a stall does not queue them, so a long stall shows as one long gap.
Monotonic uptime, so a sleep shows as a long gap too; the line cannot tell a stall from a sleep, and
does not try.

**KeyHold's tap.** `KeyHold.isTapEnabled` reads `CGEvent.tapIsEnabled` under the hold's lock.
`hold=none` when there is no hold (it could not be created, or `KeyHold.enabled` is false).

## Not done

- No cause is inferred or written. The line holds readings only.
- The existing `rslog` lines (`tap: re-enable …`, `health: event tap was disabled — re-enabled …`)
  stay gated; promoting them would change what an ordinary log holds beyond this one line.
- No timing of the callback itself, and no watchdog. If the line shows a main-thread stall, that is
  the next change's evidence.

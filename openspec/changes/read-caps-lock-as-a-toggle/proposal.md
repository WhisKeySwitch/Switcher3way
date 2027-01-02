## Why

A user of the Store build 0.10.1.0 (Windows 11 Home 26H2, English, Russian and Ukrainian layouts)
reported on 1 January 2027 that a word typed quickly with Shift gets a second capital when it is
converted (`Ghbdtn` becomes `ПРивет`), and that the two-capitals correction, switched on, does
nothing. Waiting a second after releasing Shift, or using Caps Lock for the capital, avoided it.
The debug log showed the screen holding one capital while the app had recorded two, and, on
2 January, a word kept with the reason "Caps Lock is on" while Caps Lock was off.

Not reproduced by Shift timing on the development machine (Windows 11 Pro, build 26200): 40 of 40
cases came out right on the Store build. Reading the code for what that log line means found the
cause, and it is a defect on every machine.

`KeyboardMonitor` recorded Caps Lock for each key with `GetAsyncKeyState(VK_CAPITAL) & 1`. The low
bit of that call means "pressed since the last call", not "Caps Lock is on". Measured inside a
low-level keyboard hook over 18 keys: the bit was set for exactly one key after any Caps Lock
press, on or off, and was 0 otherwise. `GetKeyState(VK_CAPITAL) & 1` gave the real state on all 18.

A key recorded with the bit is rendered as if Caps Lock were on, and a word with any such key is
treated as typed under Caps Lock, where the second capital is not lowered, the capital checks are
skipped and the two-capitals correction is refused. On the Store build 0.10.1.0, scripted keys in
Notepad, three rounds, 14 of 15 cases wrong:

| Typed | Expected | Store 0.10.1.0 |
|---|---|---|
| Caps Lock on then off, then `Ghbdtn` | `Привет` | `привет` |
| Caps Lock on then off, then `ПРивет` on the Russian layout | `Привет` | `ПРивет`, correction refused |
| Caps Lock on, `GHBDTN` | `ПРИВЕТ` | `Привет` |
| Caps Lock on, `NFR GHBDTN` | `ТАК ПРИВЕТ` | `Так привет` |

The fifteenth, `Ghbdtn` before any Caps Lock press, was right. On the reporter's machine the same
bit comes up for the key after Shift is released. Why is not known.

## What Changes

- `KeyboardMonitor` reads the Caps Lock state with `GetKeyState(VK_CAPITAL) & 1`.
- Nothing else. The resolver, the soft gates and the capital correction already do the right thing
  with a correct reading.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `windows-platform-support`: one added requirement, that the Caps Lock state recorded with a key
  is the state of the lock.

## Impact

- `windows/src/Switcher3way.App/KeyboardMonitor.cs`, `Native.cs`. No Core change, no new test: the
  reading is a Win32 call in the hook, outside the unit-tested core.
- Every word typed after a Caps Lock press, and every word typed under Caps Lock, changes
  behaviour, to what the specification already described.
- macOS is not touched and was not examined.

## Context

`KeyboardMonitor` stores each typed key as `TypedKey(vk, shift, caps)`. `Win32LayoutCatalog` renders
a word by handing those two bits to the layout, and `Engine` passes `word.Any(k => k.Caps)` to the
resolver as "Caps Lock". One wrong `caps` bit therefore changes the letter's case and switches the
whole word to the Caps Lock rules.

## Goals / Non-Goals

- Goal: the recorded bit is the state of the lock when the key was pressed.
- Non-goal: explaining why the "pressed since the last call" bit comes up after Shift on the
  reporter's machine. The fix stops reading that bit.
- Non-goal: changing what the app does under Caps Lock.

## Decisions

### 1. `GetKeyState`, read in the hook

Measured with a probe that installs its own low-level keyboard hook on a thread that only pumps
messages, and reads both calls on every key-down: 18 keys across Caps Lock off, on, and off again,
with and without Shift. `GetKeyState(VK_CAPITAL) & 1` was right on all 18, including the first key
after each Caps Lock press. `GetAsyncKeyState(VK_CAPITAL) & 1` was 1 on the first key after each
press and 0 on the other 16.

Shift, Ctrl and Alt keep `GetAsyncKeyState`: for those the app reads the high bit, "down now",
which that call does report.

### 2. Not tracked by counting Caps Lock presses

Counting presses in the hook from a starting state was the alternative. It drifts whenever the
lock changes without a key event the hook sees (Remote Desktop synchronising the lock, another
program setting it), and the measurement shows it is not needed.

## Risks / Trade-offs

- `GetKeyState` is documented as the state the calling thread has seen. It was right in the probe
  and in the app on this machine. A target or a Windows build where the hook thread's view lags is
  possible and not measured; the failure would be the old one, a wrong case on a word.
- The reporter's machine is the only place the Shift symptom occurs. Only they can confirm it is
  gone.
- Users who type under Caps Lock have had wrong-layout words rewritten in the wrong case on every
  build so far. The behaviour they get now is new to them, although it is what was specified.

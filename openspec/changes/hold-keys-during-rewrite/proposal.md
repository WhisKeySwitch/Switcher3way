# Proposal

## Why

If you keep typing while Switcher3way rewrites a word, your key can land inside the word. The macOS
retype erases the typed word with backspaces, then inserts the converted one. It checks for a real
keystroke before each backspace, and on one it aborts and puts back what it erased. But the key has
already reached the document by then. It sits in the gap, and the restored characters go in after it.
In a two-week field log (1.7.2, 28 Oct – 13 Nov 2026) this happened once in 184 rewrites:
`cycle abort: user typed (erased 1/11, restored)`. The letter ended up between the word and its
restored last character.

Windows had the same defect at a larger scale, because its erase is slower (about 15 ms a character
against 3 ms here). A user sent `lLj,hbqдень` for `Добрий день`. Windows 0.7.2 fixed it by holding the
user's keys for the length of a rewrite and sending them on afterwards (#126). The spec still describes
the old behaviour as correct: it says an aborted conversion leaves "the user's new keystrokes untouched",
but they are already inside the word.

## What Changes

- While the macOS app rewrites a word (an automatic conversion or a manual-trigger step), the keys the
  user types are held back. They are delivered once the rewrite and the layout switch are done, in the
  order they were typed, so they arrive after the word and in the layout it was converted to.
- The hold uses a second, active event tap that is enabled only while a rewrite runs, on a thread of
  its own. The main tap stays listen-only, so the app is not in the input path the rest of the time,
  and a stall on the main thread cannot hold anyone's keyboard.
- The hold is capped at a few seconds. If anything was typed between the word boundary and the start
  of the hold, the rewrite does not start at all. The existing abort-and-restore stays as the fallback
  for when the hold cannot be set up.
- The log records only how many keys were held, never which ones.

## Capabilities

### New Capabilities
<!-- none -->

### Modified Capabilities
- `automatic-conversion-on-word-boundaries`: "Abort conversion when the user keeps typing" changes from
  abort-and-restore to hold-and-deliver, with abort as the fallback.

## Impact

- `Sources/Switcher3w/KeyboardMonitor.swift` (the hold tap, the queue, replay), `TextConverter.swift`
  (start and end of the hold around `retype`), `AppDelegate.swift` (release after the layout switch).
- `Permissions`: an active tap needs Accessibility, which the direct build already requires. To be
  confirmed on a fresh install.
- Tests: the queue and its ordering rules are logic that can be tested without the app. The end-to-end
  result needs a key-posting script run by a person, because this harness's synthetic keystrokes are
  rejected.
- Ships as a macOS release after 1.7.4. Windows already has its own version of this (0.7.2).

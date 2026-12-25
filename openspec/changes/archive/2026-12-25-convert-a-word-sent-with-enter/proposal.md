## Why

A user wrote in December 2026 (email, in Ukrainian, received by 20 December): a single word typed on the wrong layout and sent at once with Enter is never corrected. With a space before the Enter it is. They see the same in Viber, Teams and Telegram. In a chat that is the commonest message there is ("ок", "дякую", "привіт").

Both apps do this on purpose. Windows evaluates the word and then declines (`Engine.cs`, "the word ends with Enter, whose boundary character cannot be re-typed"), because the rewrite erases the word *and its boundary* and types both back, and a line break typed as a Unicode character does not arrive. Pressing Enter again instead would send the message twice. The Mac does not even look at the word: Enter resets the buffer (`KeyboardMonitor.swift`). The spec says so too ("Do not attempt a replacement that cannot succeed").

That reasoning assumes the Enter has already reached the application. It does not have to. Both apps can already hold the user's keys back while a rewrite runs and send them on afterwards (Windows since 0.7.2, the Mac since 1.7.10). If the Enter is held before it is delivered, the text holds only the word, the rewrite replaces only the word, and the Enter is delivered once, after it. Nothing has to type a line break and nothing is pressed twice.

## What Changes

1. **Enter after a word is held, not delivered**, until the word has been decided. A word sent with Enter is converted exactly when the same word followed by a space would be, and nothing else changes about the decision.
2. **The Enter is delivered exactly once** after the decision: straight away when the word is left alone, after the rewrite when it is converted, and in every failure or timeout. It keeps the modifiers it was pressed with (Shift+Enter is a new line in these chats and Enter alone sends).
3. **An Enter that converts nothing waits only for the decision.** On Windows the decision is made before the password check and the log line; when the answer is "leave it", the Enter goes at once and the check and the log follow, and only a conversion waits for the password check and the rewrite. On the Mac the order stays as it is, because the whole decision is short there (15 ms at the 90th percentile, task 1.3).
4. **After a conversion sent with Enter nothing can be undone.** The message is gone, so the trigger must not erase anything and the chip carries no undo hint.
5. **The rule against re-issuing a boundary as a key press stays.** What changes is the requirement that forbids converting a word ended by Enter: it is replaced by "hold the Enter, convert, deliver it once".

6. **Tab after a word is held the same way** (added 23 December 2026, at the maintainer's request, after the Enter hold was running on Windows). A word ended by Tab is converted exactly when it would be after a space, the word alone is replaced, and the Tab is delivered once, with its Shift state, after the decision. Tab moves the focus or inserts a tab character, so nothing can be undone afterwards, as with Enter. Windows first; the Mac half is listed in the tasks and not written.

7. **Two switches in Settings, Auto-fix** (added 23 December 2026, at the maintainer's request): "Fix a word sent with Enter", on by default, and "Fix a word ended with Tab", off by default. Off, the key goes straight through and the word it ends is left as typed, as before this change. Both ride on the Auto-fix switch. Windows first.

Both ports. Tab was first left out ("it moves focus in forms and chats, and nobody has reported it"); the first half of that is why it needs the same treatment as Enter, not a reason against it.

**Not in this change:** a short word sent alone (`так`, `ні`, `ok`). Under six letters a word typed alone is not decided on its own today, after a space or anything else; it waits for the next word, and after Enter there is none. This change makes Enter behave like a space, so those words stay as typed. Whether Enter should settle them is a precision question for its own change (Known issues, "Lone short messages"). The user's own words ("with a space the correction happens") are within this change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `automatic-conversion-on-word-boundaries`: "Do not attempt a replacement that cannot succeed" is replaced; a new requirement covers holding the Enter after a word and delivering it once.
- `windows-platform-support`: the keyboard hook holds an Enter or a Tab that ends a word and replays it after the decision.

## Impact

- `windows/src/Switcher3way.App/KeyboardMonitor.cs`: the hook swallows Enter (main and numpad) when a word is buffered, starts the hold, and replays the Enter first when it ends.
- `windows/src/Switcher3way.App/Engine.cs`: the `hardBoundary` refusal goes; an Enter-held word is decided, rewritten without a boundary, and its cancel cycle dropped; the decision runs before the password check when the outcome is "leave it".
- `Sources/Switcher3w/KeyboardMonitor.swift`, `KeyHold.swift`: the active hold tap is enabled while a word is being typed, swallowing only Enter; Enter fires the word boundary instead of a plain reset.
- `Sources/Switcher3w/AppDelegate.swift`, `TextConverter.swift`: the auto path for a word with no boundary to re-type. The decision keeps today's order (task 1.3 dropped the reordering on the Mac).
- Debug log: how long each Enter was held and why it was released.
- Risk: a lost or doubled Enter is worse than a missed conversion. Every release path is tested, including the timeout.
- Risk, Tab: it ends the value of a form field, and a field's value (a login, a code, a search term) never met a word boundary before unless it held a space. Words that are not prose now reach the decision there. The decision is the one a space gets, with the typo guard and the password check; what is new is where it is asked.

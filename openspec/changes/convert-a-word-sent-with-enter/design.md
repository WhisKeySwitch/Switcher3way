## Context

Today an Enter that ends a word reaches the application at once. On Windows `CompleteWord` reports the word with boundary `'\n'`, `Engine` evaluates it and declines any conversion (`hardBoundary`). On the Mac `handleKeyDown` calls `fullReset()` for Enter, so the word is never evaluated. Both decisions were right given that the Enter was already delivered: a rewrite could not type the line break back (Windows edit controls ignore U+000A and U+000D; measured in Notepad, one character short every time), and pressing Enter again would send a chat message twice.

Both apps already hold keys during an automatic rewrite:
- **Windows**: `KeyboardMonitor.TryBeginHold` / `EndHold`. The low-level hook swallows the user's keys while `_holding`, queues them, and replays them after the rewrite and the layout switch, with a 4 s cap (`MaxHoldMs`).
- **Mac**: `KeyHold`, a second, active tap at the head of the stream on its own thread, enabled only while a rewrite runs. The main tap is listen-only unless the trigger needs an active tap.

Measured costs that bear on this:
- Mac: the decision arrives about 90 ms after the space, mostly the password check (AX calls into the frontmost app) and dictionary lookups (`hold-keys-during-rewrite`, task 3.1). Measured by itself in task 1.1, the decision for a word left alone is 15 ms at the 90th percentile in ordinary use, with the password check under 5; the 90 ms was the whole window to the rewrite.
- Windows, task 1.1: the dictionary is about 1 ms, and the password check is nearly the whole decision, from about 10 ms at the 90th percentile on light targets to 105 to 110 ms on the heaviest test page.
- Windows: a conversion holds the next keys for 300 to 400 ms at the 90th percentile (erase, retype and two read-back readings; archived `release-held-keys-before-the-read-back`).

## Goals / Non-Goals

**Goals:**
- A word ended by Enter converts exactly when the same word ended by a space would.
- The Enter is delivered exactly once, in its original modifier state, on every path.
- An Enter after a word that is left alone is not noticeably delayed.

**Non-Goals:**
- Lone short words (under six letters) sent with Enter. They are held after a space today and stay as typed after Enter. Separate change.
- Tab was a non-goal until 23 December 2026; see decision 8.
- Undoing a conversion after the Enter: the message has been sent.
- Converting the earlier words of the phrase on Enter beyond what a space would do. A phrase correction that a space would trigger happens too; nothing new is invented for Enter.

## Decisions

### 1. Hold the Enter before delivery, not re-issue it after

The Enter is swallowed at the hook or tap when a word is buffered, and delivered once after the decision. The alternative, letting the Enter through and re-issuing a line break after a rewrite, is what the spec forbids and stays forbidden: in a chat the first Enter has already sent the message.

A word is "buffered" when the current word has at least one key and focus has not moved since. An Enter with an empty buffer (after a space, on an empty line) passes straight through, as today, and still ends the phrase.

### 2. Windows only: decide first, check the password field only for a conversion

The Enter waits for whatever comes before the release. Today the password check runs before the dictionary, because the `nway:` log line carries the word and must not be written for a password field. For an Enter that would put 90 ms of AX calls on every message sent on the Mac.

So for an Enter-held word the order changes: evaluate silently, and if the outcome changes nothing on screen (keep, held, nil), release the Enter immediately, *then* run the password check and write the log line as today (suppressed in a password field, as today). Only a convert, ambiguous or rescued outcome waits for the password check before the rewrite. The log is unchanged in content: every decision still logs its reason, and nothing about a password field is written.

Alternative considered: hold every Enter for the full decision as a space does. Simpler, but adds the decision time to every message sent. Measured first (task 1.1); if the whole decision is under the gate anyway, the reordering is dropped.

**Gate outcome (task 1.3, 23 December 2026): kept on Windows, dropped on the Mac.** On the Mac the whole decision for a word left alone is 15.2 ms at the 90th percentile in ordinary use (86 ms longest), so the 90 ms above did not hold; the reordering would save about 5 ms and is not built. A Mac Enter-held word is decided in today's order, password check first, and the Enter waits for the whole decision as a space's rewrite does. On Windows the password check is the slow part (105 to 110 ms at the 90th percentile on the heaviest test page, the dictionary 4 ms at most), so the reordering is what keeps an Enter from waiting on it there.

### 3. Deliver the Enter with the modifiers it was pressed with

Shift+Enter is a new line in Teams, Telegram and Viber; Enter alone sends. The user may have released Shift by the time the Enter is replayed, and a replay without Shift sends a half-written message. So the held Enter records its modifier state at press time and is replayed with exactly that state (Windows: Shift down, Enter, Shift up around it in one `SendInput` when Shift is no longer physically down; Mac: the event's flags). Ctrl+Enter and Alt+Enter already clear the buffer (command chord) and are never held.

### 4. Rewrite the word without a boundary

The word's rewrite erases the word's own keys and types the converted word, with no boundary character: the Enter is not in the text yet. On Windows the read-back expects the converted word at the caret, with nothing after it. On the Mac `boundaryCount` is 0 for this rewrite. After the rewrite, the layout switches, the Enter is delivered, then any keys queued behind it.

### 5. No undo after the Enter

After an Enter-held conversion both buffers are cleared, the phrase ends (as Enter always ends it), and no cancel cycle is seeded. The trigger then finds nothing to convert. The chip is shown without the trigger hint, because the hint would promise an undo that cannot happen.

### 6. On the Mac, the hold tap is enabled while a word is being typed

The main tap is listen-only and cannot swallow. `KeyHold` can, but is enabled only during a rewrite. So it is also enabled, in an "Enter only" mode, from the first key of a word until the word ends: in that mode it swallows keyDown of Return and keypad Enter and passes everything else at once. Enabling and disabling a tap per word costs two calls; the cost to every keystroke of an active tap in the stream is measured (task 1.2) before this is accepted. The fallback is the always-active tap with the same filter.

### 7. Every release path is bounded

The held Enter has its own cap, shorter than the rewrite hold's 4 s: if no decision has arrived in 1.5 s, the Enter is delivered and the word is left as typed (logged with `logAlways`). A rewrite that is already running when the cap passes keeps the existing 4 s rewrite cap, and the Enter goes after it. An exception on the decision path releases the Enter in a `finally`. A focus change or click while the Enter is held releases it at once and drops the word.

### 8. Tab is held like Enter

Added 23 December 2026. A Tab that ends a buffered word is swallowed, the word is decided and rewritten alone, and the Tab is delivered once after it, through the same queue, the same single release and the same 1.5 s limit as the Enter. Everything said of the Enter in decisions 1, 3, 4, 5 and 7 holds for it: an empty buffer passes the Tab straight through, Shift+Tab stays Shift+Tab, the rewrite has no boundary character, and after it nothing can be undone, because the focus has usually left the field. Alt+Tab and Ctrl+Tab are command chords, clear the buffer and are never held. Decision 2 applies on Windows as it does for Enter. Its own constant (`HoldsTabAfterAWord`), so it can be switched off without the Enter.

What is different is where it is pressed. Enter ends a message; Tab ends a field, or accepts a completion in an editor, or indents. A converted word followed by its Tab is what a space would have produced there, so the editor and indent cases are no worse than a space. The form case is new ground: see the risk below.

### 9. Each key has its own switch, and Tab's is off by default

Added 23 December 2026. Settings, Auto-fix: `ConvertOnEnter` (default on) and `ConvertOnTab` (default off), read by the hook each time the key is pressed, so a change takes effect at once. The constants of the migration plan stay as the build's own switch; the hook holds a key only when both say yes. Enter is on because it is what the report asked for and the popup and timing cases were tried by hand. Tab is off because of the form-field risk below, which nothing has measured; that follows the capital correction, the other thing the app does that the user has to ask for. A `settings.json` without the keys reads as Enter on, Tab off. On the Mac the same two are `SettingsManager.convertOnEnter` and `convertOnTab` (`com.switcher3w.convertOnEnter` / `convertOnTab` in the app's defaults, absent reading as Enter on, Tab off), asked by `KeyboardMonitor.syncEnterWatch` on every key, which hands `KeyHold` the set of key codes to hold; the Mac constant for Tab is `KeyHold.holdsTabAfterAWord`.

## Risks / Trade-offs

- **Tab ends form fields, and their values are often not prose.** A login, a product code or a surname typed in Latin letters met no word boundary before, unless it held a space. With the Tab held, each such value is evaluated like a word. The typo guard, the six-letter rule and the password check all apply, and a value that is no word anywhere is kept; but a Latin value that happens to read as a Cyrillic word would be converted, and the layout with it. Not measured. The exception list and the denied-apps list are the user's remedies, as for a space.

- **A lost Enter** (the message never sent) or **a doubled Enter** (sent twice) is worse than a missed conversion. → One release function, called from every path, idempotent; tests for each path; the cap.
- **Suggestion popups that take Enter** (a Teams @mention, a Telegram emoji or command suggestion, an editor's autocomplete): a rewrite before the Enter changes the text the popup was built from, and the popup may close or choose something else. → Measured by hand in Teams and Telegram (task 4.4). If it misbehaves, the fallback is to decline when the focused element reports an open popup; not designed until seen.
- **The wait on a conversion**: on Windows the message is sent 300 to 400 ms later than the user pressed Enter. That is the cost of the read-back, accepted for a word that would otherwise go out wrong.
- **Terminals and editors**: Enter executes a command or inserts a line. A word converted there before Enter is the same conversion a space would have made; the denied-apps list applies as today.
- **The Mac's active tap in the stream during typing**: a slow callback delays every key. → Measured; the callback does no work but compare a key code.

## Migration Plan

No settings, no stored data. Each port ships behind a constant (`HoldsEnterAfterAWord` / `holdsEnterAfterAWord`); off restores today's behaviour exactly.

## Open Questions

- Should Enter settle a lone short word (the reporter's `ок`, `так`)? Out of scope here; the user decides whether a separate change measures it.
- Is 100 ms at the 90th percentile the right gate for an Enter that converts nothing (task 1.3)? It is a judgement: below what a person notices between pressing Enter and seeing the message go.

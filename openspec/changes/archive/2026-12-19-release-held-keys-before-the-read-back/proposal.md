> **Closed at the gate, 19 December 2026. Not implemented beyond the hold line.** The hold was measured before anything else was changed (`tasks.md`, section 1): 199 automatic rewrites, 187 scripted and 12 typed by hand in Gmail. The hold is 300 to 400 ms at the 90th percentile in Notepad, in plain and rich-text boxes in Edge and Chrome, and in Gmail, and 490 to 590 ms on the rebuilt heavy test page. On none of those did the verification go past its second reading, so the wait this proposal removes cost nothing there. It ran only on test pages three or more times heavier, where it added 50 to 200 ms to a hold of about 650 ms, and once per browser start, where one read-back call took 1.5 s. The review's "hangs" is not explained by it. What follows is the proposal as written, before the measurement.

## Why

A Microsoft Store review of 0.8.1 (December 2026, one star, in Russian) says the app "hangs". The tray hangs were fixed in 0.7.2, so this is something else, and the 0.8.1 code holds a likely cause.

Since 0.7.2 the user's keys are held back while an automatic rewrite runs and are sent on afterwards. Since 0.8.1 the rewrite also waits, for up to 1.2 seconds, for a reader that is behind the screen, which is every web page that does work per keystroke. That wait is inside the hold. So in a browser, after a conversion, what the user types can stay off the screen for up to 1.2 seconds and then arrive in a burst. The constant's own comment says so: "this is also how long a typist can be made to wait". In Notepad the caret can be counted, nothing is waited for, and nobody testing there would see it.

**This is read from the code and has not been measured.** The review gives no application and no log. Section 1 of the tasks measures it first, and the change is abandoned if the measurement does not show it.

## What Changes

1. **The hold is measured.** Each automatic rewrite logs how long the user's keys were held and how many were queued. Today the log shows how long the reader took to catch up, not what the typist paid for it.
2. **The keys are released once the rewrite has been typed and read twice.** The first two readings (about 60 ms) stay inside the hold, and so does every repair that is made today. If those two readings are not believed, because the reader is behind, the rewrite is treated as applied, the layout is switched and the keys are sent on. The app goes on reading afterwards only to record what happened.
3. **Nothing is repaired after the keys are released.** A repair erases "the last N characters", and after the release those are the user's. This removes one repair that exists today: a reading that arrives late, is believed, and shows the rewrite landed wrong. It is reported and not put back. Task 1.3 counts how often that happens.
4. **The late reading stops when the user types.** What is before the caret is then no longer what the rewrite left there, and no comparison is honest. The log says the verification was abandoned.

Windows only. The Mac app does not read text back after a rewrite and has no such wait.

**Not in this change:** the review's other two complaints. Random keys typed on the English layout are converted to Cyrillic by the gibberish rescue (`asdfgh` gives `фівапр`; 10 of 12 strings tried against the real dictionaries on 18 December 2026). That is a decision-core question with its own measurement and belongs in its own change. "Switches poorly between three languages" is too general to reproduce. The manual trigger does not hold keys and is not touched.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `windows-platform-support`: the rewrite's verification no longer keeps the user's typing waiting beyond its first two readings, and makes no repair after the user's keys have been sent on.

## Impact

- `windows/src/Switcher3way.App/TextRewriter.cs`: `Verify` splits into the part that runs inside the hold and the part that runs after it.
- `windows/src/Switcher3way.App/Engine.cs`: the four automatic rewrite sites (`ArmedRewrite` callers) treat "applied, still being read" as applied, and handle a late report.
- `windows/src/Switcher3way.App/KeyboardMonitor.cs`: the hold's duration and queue length are logged; the late reading asks whether a key has arrived since the release.
- `windows/src/Switcher3way.Core/ReadBackJudge.cs`: the decision "believed or not, after two readings" becomes a pure function with tests, so it can be run on any machine.
- Debug log: two new lines. No setting, no string, no change to what is stored.
- Risk: the rewrite is the dangerous code. Every step here must be built and run on Windows, on a page that re-renders on input as well as a plain one and a rich-text box.

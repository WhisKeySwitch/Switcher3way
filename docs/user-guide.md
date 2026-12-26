# Switcher3Way — User Guide

*Also available in: [Українська](user-guide.uk.md) · [Русский](user-guide.ru.md)*

Switcher3Way notices when you've typed a word in the wrong keyboard layout and fixes it —
retyping the word in the layout you meant and switching the keyboard for you. It works across
**all** your installed layouts (e.g. English, Ukrainian, Russian, Bulgarian), not just a pair.

It runs in the **menu bar** on macOS and in the **notification area** on Windows. This guide is
written with the macOS names for menus and settings; the Windows app has the same settings under
the same names, reached from the tray icon.

- [How detection works](#how-detection-works)
- [First launch](#first-launch)
- [The menu bar](#the-menu-bar)
- [Converting by hand: the trigger key](#converting-by-hand-the-trigger-key)
- [Auto-fix: converting as you type](#auto-fix-converting-as-you-type)
- [Exceptions](#exceptions)
- [Settings reference](#settings-reference)
- [Pausing the app](#pausing-the-app)
- [Privacy](#privacy)
- [Troubleshooting & FAQ](#troubleshooting--faq)

## How detection works

When you finish a word, Switcher3Way renders the keystrokes you actually pressed through
**every keyboard layout installed on your Mac** that has a macOS dictionary, and checks each
candidate word against its own language's dictionary. Only when exactly **one** candidate is a
valid word does it convert and switch the layout.

This is deliberately **precision-first**: a word that looks like code, is ALL-CAPS, or is very
short is left alone rather than guessed at. A missed fix costs you one trigger tap; a wrong fix
costs you trust.

**A typo is not treated as a wrong layout.** Before converting a word, the app checks
whether the language you are already typing in has a real word one keystroke away — a dropped letter,
a doubled one, two letters swapped. If it does, the simpler explanation is that you missed a key, and
the word is left alone. This is why fumbling a word while writing Ukrainian no longer throws it into
English and drags the layout with it. The check is only consulted on words of six letters or more:
below that nearly every string has some real word one key away, so it would refuse everything.
Four- and five-letter words go by the dictionary and the phrase instead.

One exception, for Ukrainian and Russian. The two keyboards share every key but a few: the same
key types `і` on one and `ы` on the other, `є` and `э`, `ї` and `ъ`. If you write Ukrainian with
the Russian layout on, a word such as `версыя` is the proof that the layout is wrong, yet Russian
has `версия` one letter away. A different letter at exactly one of those keys is therefore not
counted as a typo; a missed, doubled or swapped letter anywhere in the word still is.

**On Windows, a word kept as a typo gets a second look.** One word cannot always tell a typo from a
wrong layout: `привіт` typed with the Russian layout on lands as `привыт`, and Russian has `привык`
one letter away, so on its own it is left alone. The words after it can tell. If a later word in the
same phrase turns out to be Ukrainian, the app goes back and fixes the first one together with it,
and two such words in one phrase are treated as a wrong layout, not as two typos. A word that stands
alone, or is followed by words of the language you were typing in, stays exactly as you typed it.

**Very short words must be words people type.** Spell checkers accept a lot of two- and three-letter
junk as English: `wt`, `ye`, `pf`. That mattered, because `це` typed on a Latin layout lands as `wt`,
and the app used to see a valid English word and leave your Ukrainian alone. Below four letters the
app now believes the dictionary only for words that are genuinely typed, in either alphabet, so
`це`, `ну` and the like get fixed while `in`, `of` and `app` are still left as you wrote them.

**A word spelled the same in Ukrainian and Russian** — `слишком` typed while the Ukrainian layout is
active — is a special case: nothing on screen would change, only the layout. Because a Ukrainian typo
is a real Russian word as often as not (`адже` mistyped as `даже`), the app moves the layout only once
the phrase already reads as that language, and then without retyping anything; the chip shows the word
and the new layout's flag. Contractions and hyphenated words (`you're`, `кто-то`) convert like any
other word.

**Very short words wait for their sentence.** Under about four letters, a dictionary hit means almost
nothing — a quarter of all two-letter Latin strings are in the English dictionary, mostly as
abbreviations like `ft` or `lb`. So the app does not decide such a word on its own: it uses the
language the rest of the phrase has settled into. If nothing has settled it yet, the word is left on
screen untouched and converted a moment later, together with the first word long enough to settle the
question — or, in a message where every word is short, as soon as two of them agree. A word left alone
because it was truly the only thing you typed is always fixable with one tap of the trigger.

**On Windows, a short word with no vowel does not wait.** `щт` is what `on` looks like on the
Ukrainian layout, and nothing in Ukrainian is written that way, so it is converted at once. Real
abbreviations are the exception: `шт`, `кг`, `пн`, `см` and the like are left as typed and wait for
the sentence, like any other short word.

Words valid in **both Ukrainian and Russian** (`там`, `добре`) — or in Bulgarian and one of them —
get special treatment: they are converted to the **language for ambiguous words** (Settings →
Auto-fix; Ukrainian by default). If you write Bulgarian and also have the Ukrainian layout enabled,
choose Bulgarian there: `нещо` typed on the English layout is also the Ukrainian `луна`.
If the phrase you're typing later turns out to be the other language — a word appears that's
valid **only** in it — the earlier ambiguous words are re-converted automatically, in one step
you can undo with a single trigger tap. Set the option to *Do not convert* to keep such words
untouched instead.

## First launch

macOS requires two permissions before any layout switcher can work:

| Permission | Why Switcher3Way needs it |
|---|---|
| **Accessibility** | To replace a word typed in the wrong layout, and to keep away from password fields |
| **Input Monitoring** | To see what you type, so it can catch the wrong layout |

On first launch a **setup checklist** window opens. For each permission, click **Open
Settings**, flip the switch for Switcher3Way, and come back — the checklist detects the grant by
itself within a couple of seconds.

The list is in System Settings → **Privacy & Security**. On macOS 26 and earlier, Accessibility
and Input Monitoring are separate entries there; **macOS 27 renamed and merged them** into a
single list called **Device Control and Data Access** (the name may appear translated in your
language). If Switcher3Way is not already listed, add it with the **+** button at the bottom of
the list — on macOS 27 the app cannot raise that dialog for you. After Input
Monitoring is granted, the app restarts itself once (macOS requires it). The same window offers
a **Launch at login** switch.

**macOS 27.3 changed this again.** The list is now called **System & App Protection Override**
(a separate list named Accessibility is only for screen readers and similar tools, and
Switcher3Way does not appear there). To add the app, press **+** under the list and pick
Switcher3Way. macOS then offers two buttons, and the one it highlights is the wrong one for this
app:

- **Override System Protections** is the one Switcher3Way needs.
- **Choose Apps** lets it see a word typed in the wrong layout but not type the correction, in
  any app, chosen or not. The layout would switch and the word would stay as it was. If you added
  the app this way, the checklist says so: remove it from the list and add it again.

After **Override System Protections**, macOS lists everything an app with this access could do
(read your data, browse as you, control your Mac, see what you type) and wants an **OK** on each
line before **Allow** becomes active, then your password. The list is the same for every app that
asks, and it describes what macOS stops guarding, not what this app does: Switcher3Way looks at
the keys you type and the text field you are in, and nothing else. See "Privacy" below.

While the app runs, macOS 27.3 shows a small indicator in the menu bar; clicking it reads
"Switcher3Way — Accessing keyboard and mouse". That is macOS telling you which apps have this
access, and it stays for as long as the app is running.

Permissions you granted before updating to 27.3 stay in place. If the checklist says one is
missing while System Settings shows it switched on, press **Reset Permissions** in the checklist
and grant it again; the app no longer resets anything by itself.

**The App Store version asks for one permission, not two.** It requires macOS 27 and needs only
**Device Control and Data Access**, which on macOS 27 also covers seeing what you type — so its
checklist has a single step and it never asks for Input Monitoring or restarts itself. Nothing you
type leaves your Mac in either version.

Closing the window loses nothing: your grants stay, and the checklist can be reopened from the
menu (**Check Permissions…** — the item appears only while something is missing).

> Installed from source? The app is unnotarized, so the very first launch on a new Mac needs
> right-click → **Open**.

## The menu bar

The status icon shows the **flag of the active layout** (🇺🇸 / 🇺🇦 / 🇷🇺 …) and live-tracks
switches made by any means, including the system shortcut. While the app is paused or turned
off, the icon gains a **⏸** prefix — a disabled switcher never looks enabled.

Click the icon to open the menu:

- **Header** — the current layout (badge + name), a reminder of your trigger key, and the app
  version.
- **Quick toggles** — *Auto-fix as I type*, *Layout sound*, *Flag at cursor*. These mirror the
  corresponding switches in Settings.
- **Pause Switcher3Way ▸** — see [Pausing the app](#pausing-the-app).
- **Help (⌘?)** — opens this guide right in the app, in your interface language.
- **Settings… (⌘,)** and **Quit (⌘Q)**.

Two optional signals about layout changes (both off by default):

- **Layout sound** — a short sound on the first keystroke after the layout changed, so a switch
  never goes unnoticed.
- **Flag at cursor** — briefly shows the layout flag next to the text caret after a switch. It
  works wherever apps expose the caret position via Accessibility; a few editors that draw
  their own text (e.g. the VS Code editor area) don't.

## Converting by hand: the trigger key

Typed a word in the wrong layout? Tap the **trigger key** — by itself, without any other key —
and Switcher3Way converts the **last word** you typed and switches the layout. If you select
text first, the selection is converted instead.

Tap the trigger **again without typing anything in between** to step through the other layouts:
each extra tap retypes the word in the next installed layout and switches to it, and one more tap
past the last one brings back your original text and layout. With two layouts this is just the
familiar "tap again to undo"; with three or more it lets you reach any layout by tapping.

The trigger is configurable in **Settings → General → Trigger**:

- **Convert with** — Option ⌥ (default), Command ⌘, Control ⌃, Shift ⇧, or a two-key combo
  (⌘⇧, ⌃⇧, ⌘⌥, ⌃⌥) in the style of Windows' Alt+Shift.
- **Right key only** — react only to the right-hand modifier key.
- **Require double tap** — conversion fires on a quick double tap instead of a single tap.
  Useful when the chosen key is one you often tap alone by accident (e.g. Shift).

The manual trigger is fully N-way: it converts to the best-matching layout, and because it's an
explicit request it acts even on words that Auto-fix would leave alone (for example a word that's
valid in more than one language) — just tap again to move to the next candidate if the first
guess wasn't what you wanted. There is no layout pair to configure.

**When two layouts spell a word the same way.** Ukrainian and Russian share most letters, so a word
with no і/ї/є or ы/э/ъ looks identical in both. You get one cycle step for it, not two — an extra
tap that changed nothing visible would look like the app was broken. The layout that step switches
to is the one the dictionary points at (`хорошо` → Russian), and for a word that exists in both
languages it follows **Language for ambiguous words** in Settings → Auto-fix, the same preference
Auto-fix uses. Set that to *Do not convert* and the trigger simply takes the next layout in order.

**After an Auto-fix, the trigger keeps cycling.** Auto-fix picks one layout; tapping the trigger —
with no typing in between — walks through the *other* installed layouts for the same word, and one
more tap brings back exactly what you typed and the layout you were in. Type `dblyj`, let Auto-fix
make it `видно` in Ukrainian, then tap: Russian, then back to `dblyj`. So undoing an Auto-fix takes
one tap when there is only one other candidate, and one tap per remaining layout otherwise.

**Learning from undo:** if Auto-fix converted a word and you immediately undo it with the
trigger, Switcher3Way offers to add that word to the **Never convert** list so it won't be
touched again. The offer arrives as a notification with a **Add to exceptions** button — it
never interrupts your typing, and ignoring it simply leaves the lists unchanged.

**Password fields:** the trigger does nothing in a password field. That is deliberate — an
explicit request still isn't a reason to read or rewrite a credential. See *Privacy* below for
how a password field is recognised.

**Seeing what changed:** when a conversion happens, a small badge appears next to the cursor
showing what you typed, struck through, and what replaced it — plus the trigger key, as a
reminder of how to undo it. Turn it off with **Settings → General → Show what was corrected**.
If an app doesn't tell macOS where its cursor is, the badge appears near the window instead.

**When there's nothing to convert:** the trigger always answers. If it can't do anything it tells
you why, at the cursor and as a notification, rather than appearing dead. The usual reason is that
only one keyboard layout is installed — Switcher3Way converts *between* the layouts your system
has, so with a single one there is nothing to convert between; add Ukrainian or Russian and try
again. You'll also see it when nothing has been typed or selected yet, when the text is already
right for the current layout, and when a selection is longer than 200 characters.

## Auto-fix: converting as you type

**Off by default.** Enable it in **Settings → Auto-fix** or via the menu's quick toggle.

When enabled, every finished word (you typed a space) is run through the detection described
above and converted automatically when there is an unambiguous winner. Auto-fix additionally
holds back when:

- the frontmost app is in the **Apps** exception list (terminals, IDEs, password managers…);
- the word is in **Never convert**;
- the focused field is a **password field** (see *Privacy* below);
- you moved the cursor, clicked, or switched apps mid-word — converting then could damage the
  wrong text;
- the word looks like code, is ALL-CAPS, or is too short.

Words in **Always convert** are converted even if the dictionary doesn't know them.

**Words sent with Enter.** In a chat, Enter sends the message, so a word typed in the wrong layout
used to go out as typed. Now, when you press Enter straight after a word, Switcher3Way holds the
Enter back for a moment, decides about the word exactly as it would after a space, corrects it if
it needs correcting, and then lets the Enter through, once. The message is sent corrected. Usually
the wait is too short to notice; when the word is corrected it is a fraction of a second, and it is
never longer than 1.5 seconds. A few things are different from a space:

- **There is no undo.** The message has already gone, so the trigger does nothing afterwards, and
  the badge shows no undo hint. If a word you meant is corrected, add it to **Never convert**.
- **A short word sent on its own is left as typed** (a one-word `так` or `ok`), as it would be at
  the end of any phrase. Tap the trigger *before* pressing Enter.
- Shift+Enter (a new line in most chats) works the same way. Enter with ⌘, ⌃ or ⌥ (Ctrl or Alt on Windows) is a shortcut
  and is never held.

Turn it off with **Settings → Auto-fix → Fix a word sent with Enter**.

**Words ended with Tab** can be handled the same way, but this is **off by default**: in a form,
Tab moves to the next field, and fields often hold logins, codes and surnames rather than words.
Turn it on with **Settings → Auto-fix → Fix a word ended with Tab**. The word is corrected in its
field before the focus moves; Shift+Tab works too, and ⌘-Tab, ⌃-Tab and ⌥-Tab (Alt+Tab and Ctrl+Tab on Windows) are never held.

**Ambiguous words and phrases.** A word valid in more than one of your Cyrillic languages converts to the
*language for ambiguous words* (default: Ukrainian). Auto-fix then remembers the phrase you're
typing (until Enter, a click, an arrow key, or an app switch). If a later word is valid in only
one language, the phrase's ambiguous words are re-converted to that language together with it —
one replacement, one trigger-tap undo. Phrases that mix clearly-Ukrainian and clearly-Russian
words are never touched retroactively.

**Ukrainian and Russian words that differ only in і/ы, є/э, ї/ъ.** Some words are real in both
languages and differ only at the keys the two layouts place differently: `мені` typed on the
Russian layout lands as `мены`, a Russian word, and `сыном` typed on the Ukrainian layout lands as
`сіном`. One such word proves nothing, so it is left alone, and it no longer decides on its own
what language the phrase is in. Once the phrase holds a word only the other language has, and none
only the language you are typing in has, those words are converted to it together, in one
replacement, and the layout switches: `так, обламала мены прогулянку лысом` becomes
`так, обламала мені прогулянку лісом` by the time you have typed `прогулянку`. A phrase with a
clearly Russian word in it (`та да, обломала мены…`) is left as typed, and so is a word that looks
like a slip of your own language. Words under four letters, such as `да` or `ні`, do not count.
One trigger tap undoes the correction and restores the layout.

**Bulgarian, and phonetic layouts.** Auto-fix converts into the standard **Bulgarian** layout. The
**Bulgarian – Phonetic** layout puts Cyrillic letters on the Latin keys that sound alike, so an
English typo such as `reda` is already a Bulgarian word (`реда`) there — Auto-fix therefore never
converts *into* it. Typing *on* it works as usual, and the trigger still reaches it. (macOS only:
the Windows app handles Bulgarian on its own terms.)

**Jargon and names the dictionaries don't know.** Slang, tech loanwords and names (`апка`,
`айді`, `Kyiv`) are valid in no dictionary, so for a long time they simply stayed as typed.
Auto-fix now rescues them when the evidence is one-sided: what you typed is unpronounceable
gibberish in the layout it landed in, while its reading in another layout looks like a real
word shape. `fgrf` becomes `апка` (using the same *language for ambiguous words*; set it to
*Do not convert* and this rescue is off too), and `Лншм` typed in a Cyrillic layout becomes
`Kyiv`. Words that look plausible in the layout you typed them in — names, acronyms, code —
are never touched, and a rescued word undoes with one trigger tap like any conversion.

**Two capitals at the start of a word (optional).** If you hold Shift a moment too long you get
`THanks` or `ВІтаю`. A word like that typed in the *wrong* layout is converted and its second
capital lowered in the same step. To have it corrected in the *right* layout too, turn on
**Fix two capitals at the start of a word** in Settings → Auto-fix; it is off unless you turn it
on. It only touches dictionary words of five letters or more, so `IDs`, `PCs`, `МВт` and code
such as `HTTPs` stay as typed, and so do the few real words written this way (`ВКонтакте`). The
layout does not change, the correction shows like any other, and a trigger tap puts the word back
as you typed it — after which that word is left alone until you restart the app.

## Exceptions

**Settings → Exceptions** (on Windows, **Settings → Auto-fix**) manages all three lists in one place. Use the segmented
filter to switch between them (counts shown live), the search field to find entries, and the
**+ Add** button to add an app (file picker) or a word (text prompt). Select an entry and press
**−** or the Delete key to remove it, or right-click it and choose **Remove**. Cmd-click and
Shift-click select several entries at once.

- **Apps** — applications where Auto-fix never runs. Ships with sensible defaults (terminals,
  IDEs, password managers). Password managers are marked **🔒 always off** and cannot be
  removed. Entries ending in `*` match a vendor prefix (e.g. all JetBrains apps).
- **Never convert** — words Auto-fix must never touch: nicknames, logins, brand names. The
  undo-learning notification adds words here. A word on this list is also left alone when the
  short words around it are converted together.
- **Always convert** — words to convert even though no dictionary contains them.

The exception lists apply to **Auto-fix**; the manual trigger always obeys you.

## Settings reference

Open with **⌘,** from the menu. Five tabs (four on Windows, where the exception lists are on the
Auto-fix page):

### General

- **Status card** — master on/off switch for the whole app (trigger + Auto-fix).
- **Trigger** — the trigger key, right-key-only, double-tap (see above). Both the trigger and
  Auto-fix are N-way over all installed layouts; there is no layout pair to pick.
- **Show what was corrected** — the badge next to the cursor after a conversion (on by default).
- **System** — Launch at login, Remember layout per app (restores each app's last layout when
  you switch back to it), Interface language (16 languages; "System default" follows macOS).

### Auto-fix

The automatic-conversion master switch, the **Language for ambiguous words** popup
(Ukrainian / Russian / Do not convert, plus Bulgarian when a Bulgarian layout is enabled — see
*Auto-fix* above), the optional **Fix two capitals at the start of a word** switch (off by
default), and two switches for words that end without a space: **Fix a word sent with Enter**
(on by default) and **Fix a word ended with Tab** (off by default) — see *Auto-fix* above.

### Exceptions

The three exception lists — apps, never convert, always convert (see *Exceptions* above).

### Advanced

- **Show layout flag at the cursor** (beta) — briefly shows the layout flag next to the text
  caret after a switch (the same *Flag at cursor* feature described above).
- **Remote Desktop mode** (beta) — for Apple Screen Sharing: run Switcher3Way on the remote Mac
  too and enable this on both.
- **Debug logging** — off by default; when enabled the app writes
  `~/Library/Logs/Switcher3w/switcher3w.log` (rotated at 5 MB). **Show Log File** reveals it in
  Finder. Useful for bug reports. It records decisions, including the words being decided about —
  see *Privacy* for exactly what does and does not reach it.

### About

App name and version. **About Switcher3Way** in the menu opens this tab directly.

Settings, Help and the setup window close with Esc or Cmd+W.

## Pausing the app

**Menu → Pause Switcher3Way ▸** offers **30 minutes**, **1 hour**, or **until restart**.
While paused, nothing converts and the status icon shows **⏸**. Timed pauses resume
automatically — even if the app is relaunched in between; "until restart" ends when the app is
restarted. Select **Resume** to end any pause immediately.

## Updates

Switcher3Way checks its own [releases page](https://github.com/WhisKeySwitch/Switcher3way/releases)
shortly after launch and once a day, and offers new versions in a dialog. **Install and
Relaunch** downloads the update, verifies it (checksum and code-signing identity), replaces
the app, and relaunches — your permissions are kept. **Later** asks again on the next check;
**Skip This Version** stays quiet about that version until a newer one appears. Turn the
automatic check off in **Settings → General → Check for updates automatically**; you can
always check manually via **menu → Check for Updates…**. Update checks talk only to GitHub
and send nothing about you or your typing.

The Microsoft Store build on Windows has neither the switch nor the menu command: the Store
installs its updates and the app checks nothing.

## Rating the app

If you installed Switcher3way from the **Microsoft Store**, the tray menu and **Settings → About**
both carry **Rate Switcher3way…**, which opens the Store's own rating dialog without leaving the app.
It is there whenever you want it; the app does not interrupt you to ask.

The direct-download (MSI) build has no such entry, because there is no Store listing attached to it.

## Privacy

Detection and conversion happen **entirely locally on your Mac** — no telemetry, no
dictionaries downloaded (it uses the macOS system dictionaries). The only network access is
the **optional update check** (see above): a request to GitHub for the latest release
version, which you can switch off in Settings → General. Keystrokes are held only in a short
in-memory buffer for the current word and are never written to disk.

**On Windows, the clipboard is used for long corrections.** Replacing a long selection or phrase —
more than about two dozen characters — is done by putting the corrected text on the clipboard,
pasting it, and restoring your previous clipboard contents immediately. Typing text that long one
keystroke at a time turned out to be unreliable: applications sometimes received it garbled. Shorter
corrections, which is nearly all of them, are typed and never touch the clipboard. The text is always
your own, on its way back into your document, and nothing is stored or sent — but a clipboard-history
tool may record that momentary entry, as it would for anything you copy.

**What the app counts.** Switcher3way keeps a running count of how many words it has fixed for you,
how many separate days it has fixed something on, and the date you first ran it. These are plain
numbers in your settings file: no words, no record of when any individual correction happened, and
nothing is sent anywhere. They exist so the app can tell whether it has been useful to you before it
ever considers asking you to rate it.

**Password fields.** Neither Auto-fix, nor the trigger, nor the badge does anything while a
password field has focus. A field counts as one when *any* of these is true:

- macOS signals **secure input** — the classic case, and until recently the only check;
- the focused control is a **secure text field** as macOS describes it — what a masked
  `type="password"` box in a browser publishes;
- the focused text field is **labelled** as a password (in any of a dozen languages, matched
  against whatever the page or app calls it) even when it is *not* masked.

That last one matters: any login form with a "show password" toggle turns its box into ordinary
text while revealed, and some sites mask in their own code and never use a real password field.
Neither sets the secure-input flag. The check errs on the side of doing nothing — a field
labelled "password" is left alone even if it isn't one.

**The debug log.** Opt-in, and off unless you switch it on. It never records which keys you
pressed — only that a keystroke was buffered and how many are in the buffer. It *does* record
the word being decided about, on the line where a conversion is decided; that line cannot be
reached for a password field, because the check above runs first. If you have had logging on
and want the history gone, delete `~/Library/Logs/Switcher3w/`.

**Notifications.** Switcher3Way notifies you in exactly two cases: a rewrite it could not apply,
and the offer to remember a word after you undo a conversion. It never notifies on success. If
you decline notification permission, both simply go to the log and nothing else changes.

## Troubleshooting & FAQ

**Nothing converts at all.**
Check permissions first: if the menu shows **Check Permissions…**, a grant is missing — click
it and follow the checklist. Verify the app isn't paused (⏸ in the menu bar) and the status
card in Settings → General says *On*.

**A specific word never auto-converts.**
Most likely it's absent from the macOS dictionary of the target language, or the *language for
ambiguous words* is set to *Do not convert*. Add it to **Always convert**, or just use the
trigger — manual conversion doesn't require dictionary confidence.

**Auto-fix converted something it shouldn't have.**
Tap the trigger to undo — you'll be offered to add the word to **Never convert**. If it happens
in one particular app, add that app to the **Apps** exception list.

**The trigger fires when I don't want it to.**
Enable **Require double tap**, or **Right key only**, or move the trigger to a two-key combo.

**Permissions reset after I rebuilt the app from source.**
Rebuilds must be signed with the same stable certificate — see `signing/README.md` in the
repository. Ad-hoc-signed builds lose TCC grants on every rebuild.

**Layout names show in the wrong language.**
Names follow the app's interface language. If you force an interface language different from
the macOS system language, language-neutral names (e.g. "Russian", "Terminal") are used by
design.

**Where do I report a bug?**
Enable **Debug logging** (Settings → Advanced), reproduce the issue, and attach
`~/Library/Logs/Switcher3w/switcher3w.log` — it contains decision traces (`auto: …` lines) but
not the text you typed.

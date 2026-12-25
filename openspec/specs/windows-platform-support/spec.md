# Windows Platform Support

## Purpose

The system SHALL, on Windows, reproduce Switcher3way's N-way wrong-layout detection and correction behavior across English, Ukrainian, and Russian — observing keystrokes, rendering them through every installed layout, validating against bundled offline dictionaries, and switching/rewriting only on a single unambiguous winner — while adapting to Windows-specific input, layout, and distribution mechanisms. Implemented and shipping: a WinUI 3 application distributed as a direct-download MSI and submitted to the Microsoft Store. Where a requirement here is not yet met — notifications, for instance — the gap is recorded in the archived change that introduced it.

## Requirements

### Requirement: Observe keystrokes and buffer words globally
The Windows build SHALL observe keystrokes system-wide without requiring focus in the app, and SHALL buffer the current word and detect word boundaries so that finished words can be evaluated, mirroring the macOS keystroke buffer. The buffer SHALL retain punctuation and digit keys that produce letters in another installed layout as part of the token, and SHALL ignore the application's own synthesized keystrokes so a rewrite does not corrupt the buffer.

#### Scenario: Buffer a word up to a boundary
- **WHEN** the user types letters followed by a space or other word-boundary key in any foreground application
- **THEN** the system SHALL record the ordered keystrokes of the completed word and mark that a boundary occurred

#### Scenario: Reset the buffer on unsafe cursor movement
- **WHEN** the user moves the caret with arrows, clicks the mouse, or switches applications
- **THEN** the system SHALL discard the current keystroke buffer so a later rewrite cannot delete unrelated text

#### Scenario: Keep punctuation keys that are letters in another layout
- **WHEN** the user types a key that is punctuation in the current layout but a letter in another installed layout (for example the `,` key, which is `б` on a Ukrainian/Russian layout)
- **THEN** the system SHALL keep that key in the current word's buffer rather than treating it as a word boundary or reset

#### Scenario: Ignore the app's own synthesized input
- **WHEN** the application synthesizes keystrokes to rewrite text (backspaces and Unicode characters)
- **THEN** the system SHALL not let those synthesized events alter the keystroke buffer

### Requirement: Enumerate installed layouts and their languages
The Windows build SHALL enumerate the installed keyboard layouts and determine each layout's language so that conversion decisions can be made against the available layouts.

#### Scenario: Resolve available layouts at runtime
- **WHEN** the system needs to evaluate or switch layouts
- **THEN** the system SHALL inspect the currently installed keyboard layouts and their language identifiers

#### Scenario: Ignore layouts without a usable language
- **WHEN** an installed layout does not map to a language usable for validation
- **THEN** the system SHALL exclude that layout from language-based detection

### Requirement: Render buffered keystrokes through each candidate layout
The Windows build SHALL render the buffered keystrokes into text as each candidate layout would produce it, so the input can be validated in every layout's language.

#### Scenario: Produce per-layout renderings
- **WHEN** the system evaluates a completed word against the installed layouts
- **THEN** the system SHALL produce, for each candidate layout, the character string those keystrokes would yield in that layout

#### Scenario: Preserve dead-key and live-typing state
- **WHEN** the system renders keystrokes through a layout that uses dead keys
- **THEN** the rendering SHALL NOT corrupt the user's in-progress keyboard state or subsequent keystrokes

### Requirement: Validate words offline against bundled dictionaries
The Windows build SHALL validate candidate words against Hunspell dictionaries bundled with the application, so that detection works with no network access and no dependency on the language packs a particular machine happens to have installed.

A bundled dictionary SHALL carry a licence permitting redistribution inside this application, and its licence text SHALL ship alongside it. Where a dictionary is offered under several licences, the permissive branch SHALL be the one relied upon and recorded.

Adding a language SHALL NOT reduce detection quality for the languages already supported. Because every additional language is another opportunity for a mistyped word to be a real word somewhere, the effect of adding one SHALL be measured against the existing precision corpora before it ships, in the configuration least favourable to the candidate rather than the most.

#### Scenario: Validation works with no network
- **WHEN** the application validates a candidate word
- **THEN** it SHALL consult the bundled dictionaries only, without network access

#### Scenario: Validate without installed OS language packs
- **WHEN** the target language's operating-system spellcheck feature is not installed
- **THEN** the system SHALL still validate words for that language using the bundled dictionaries

#### Scenario: A language's shape rules are supplied with its dictionary
- **WHEN** a language is bundled
- **THEN** the data its heuristics depend on — the letters it uses and which of them are vowels — SHALL be supplied for that language, since a heuristic that silently has no data for a language answers for it anyway

#### Scenario: A language whose words can lack vowels
- **WHEN** a bundled language contains ordinary words with no vowel — as Serbian does, through syllabic R, in everyday words such as `крв`, `прст` and `врх`
- **THEN** the plausibility heuristic SHALL account for that, so those words are not read as unpronounceable and converted into another language
- **AND** the check SHALL consider how common such words are, not only how many of them there are: counting distinct words made Serbian's syllabic R look negligible at 0.14% while the words behind that figure are among the most frequent in the language

#### Scenario: Adding a language is priced before it ships
- **WHEN** a new language is proposed for bundling
- **THEN** its effect on the existing precision corpora SHALL be measured, and it SHALL NOT ship if the languages already supported lose accuracy
- **AND** the measurement SHALL place the candidate in its worst case — for instance rendering it through a keyboard layout it does not use, so that its output collides with an existing language instead of diverging from it

#### Scenario: A dictionary without a redistributable licence is declined
- **WHEN** the only available dictionary for a language is licensed in a way that cannot be redistributed inside this application
- **THEN** that language SHALL NOT be bundled, however desirable it is, and the reason SHALL be recorded so the decision is not revisited from scratch

### Requirement: Preserve N-way precision-first detection semantics
The Windows build SHALL reproduce the application's N-way detection behavior: validate the word's
letter core, convert when the input is valid in exactly one alternative language, re-render the whole
token (including punctuation keys) in the target layout, and apply the same short-word and code-like
safety gates. When the input is valid in **more than one** alternative language (uk↔ru ambiguity),
the Windows build SHALL resolve it to the *preferred ambiguity language* — the phrase's locked
language if the current phrase is locked to one of the candidates, otherwise the configured preference
— rather than leaving it unchanged, unless the preference is "do not convert". Input already valid in
the current language SHALL be left unchanged. The Windows build SHALL track the words typed since the
last hard reset as a phrase and, when a later word is valid in exactly one language, re-convert earlier
words that were defaulted to a *different* language in a single replacement together with that word; a
phrase locked to a conflicting language SHALL NOT be re-converted (precision-first).

The Windows build SHALL apply the same evidence rules as the macOS core, with the same thresholds:
the one-edit typo test is consulted only from six letters up, on the shorter of the typed and winning
letter cores; a same-text winner switches the layout without rewriting only when the phrase already
reads as its language, and is otherwise kept with its own reason; a token with no letters is not a word
anywhere; a word valid in the current language settles the phrase only from four
letters; an internal apostrophe or hyphen passes the soft gates; a lone held word with no vowel in the
typed language settles at once once the fixture measurement admits the rule. The two ports SHALL
decide identically for the same input, and the shared measurement suite SHALL show typo conversion
still at zero after these changes.

#### Scenario: Switch to a single unambiguous winner
- **WHEN** the buffered word's letter core is valid in exactly one alternative language and passes the safety gates
- **THEN** the system SHALL switch to that language's layout and rewrite the word in it

#### Scenario: Resolve an ambiguous word to the preferred language
- **WHEN** the word's letter core is valid in more than one language, the preference is a language (not "do not convert"), and no phrase lock among the candidates overrides it
- **THEN** the system SHALL convert the word to the preferred language's layout and mark it internally as a defaulted conversion

#### Scenario: Preference "do not convert" leaves ambiguous input unchanged
- **WHEN** the word is ambiguous and the ambiguity preference is "do not convert"
- **THEN** the system SHALL leave the text and layout unchanged

#### Scenario: Phrase self-corrects when disambiguated later
- **WHEN** the phrase contains words defaulted to one language and the user then types a word valid only in another language in the wrong layout, with no conflicting lock
- **THEN** the system SHALL replace the segment from the first defaulted word through the current word so all of them render in the newly established language, and SHALL switch to that layout

#### Scenario: Contradictory phrase is left untouched
- **WHEN** the phrase already contains a word valid only in one language and the user then types a word valid only in a conflicting language
- **THEN** the system SHALL convert only the current word per the single-word rule and SHALL NOT re-convert earlier words

#### Scenario: Convert words with attached punctuation
- **WHEN** a convertible word carries leading or trailing punctuation
- **THEN** the system SHALL validate only the letter core and rewrite the whole token — punctuation included — in the target layout

#### Scenario: The same decision on both ports
- **WHEN** the shared test inputs for the typo-guard band, the same-text winner, the empty letter core, the short current-language word, the internal apostrophe, and the vowel-less held word are evaluated by the Windows core
- **THEN** each SHALL produce the outcome the macOS core's tests assert for the same input

#### Scenario: Typo conversion stays at zero
- **WHEN** the paragraph-level typing simulation is re-run after these rules are applied
- **THEN** the measured typo-conversion rate SHALL remain 0% and wrong-layout recall SHALL not fall

### Requirement: Switch the foreground application's layout
The Windows build SHALL change the active keyboard layout of the foreground application,
accounting for the per-thread nature of the Windows input language, and SHALL confirm the
change took effect rather than assuming a single switch mechanism always succeeds.

#### Scenario: Change the layout of the active window
- **WHEN** the system decides to convert a word to another language
- **THEN** the system SHALL activate the corresponding layout for the foreground application so continued typing uses that layout

#### Scenario: Confirm the switch and fall back when it does not take effect
- **WHEN** the system requests a foreground-layout change through its primary mechanism
- **THEN** the system SHALL determine whether the active layout actually changed, and SHALL attempt an alternative switch mechanism when the primary request did not take effect

### Requirement: Rewrite typed text in place
The Windows build SHALL replace the mistyped word with its converted form by removing the original
characters and inserting the corrected Unicode text, with a clipboard-based fallback for selected
text. It MAY remove the original either by erasing it or by selecting the range and replacing it, so
long as the outcome is verified; the choice is an implementation matter except that a method whose lost
events silently delete the wrong text SHALL NOT be preferred over one whose lost events produce a
detectable wrong result. When a real (user-originated, non-synthetic) keystroke is detected while a
replacement is in progress, the Windows build SHALL abort the replacement, restore any characters it has
already removed, and record no conversion — so that neither a single-word rewrite nor a multi-word phrase
correction can leave the on-screen text partially deleted.

The Windows build SHALL inject its input at a rate the target application can consume. That rate is a
measured property of the target, not a number this project may choose: at the time of writing it is about
fifteen milliseconds per removal event against a Windows text control, so a replacement at the maximum
selection length takes a few seconds and a single word about a quarter of a second. Attempts to go faster
— batching the removals, or pausing accurately for a shorter interval — were measured and each of them
lost events. Where speed and correctness conflict here, correctness wins and the delay is accepted.

A replacement SHALL verify that the text it replaced is gone, not merely that the text it inserted
arrived. Checking only the insertion passes a replacement that landed *beside* the old text instead of
over it, which is a corruption that reports itself as a success.

Above a threshold length it SHALL insert the replacement as a single clipboard paste rather
than as one event per character, because per-character injection of long text is both slow and the form
the target mis-renders. Where it borrows the clipboard it SHALL restore the previous text afterwards,
and only once the paste has been observed on screen.

The Windows build SHALL NOT report a replacement as successful on the strength of the input events
having been accepted. It SHALL compare the text that landed against the text it intended to produce,
and where they differ it SHALL report the replacement as failed, restore the text to its pre-rewrite
state where it can, and record the intended and landed text so the discrepancy is diagnosable.

Where the landed text cannot be read at all, the Windows build SHALL record the replacement as
unverified and SHALL treat it as applied: it SHALL NOT repair the text, SHALL NOT present a failure to
the user, and SHALL allow a cycle to continue. An unreadable target is an absence of evidence, not
evidence of failure — several applications, including Chromium-based ones, expose no readable text
until an accessibility client has asked once, and treating that as a fault would put an error in front
of conversions that demonstrably worked.

#### Scenario: Rewrite a buffered word
- **WHEN** a conversion is applied to a buffered word
- **THEN** the system SHALL remove the original characters and insert the converted text, preserving any trailing spaces

#### Scenario: Abort and restore on concurrent typing
- **WHEN** the user types a real key while a single-word or multi-word segment replacement is being injected
- **THEN** the system SHALL stop injecting, restore the characters it already removed, leave the layout unchanged, and treat the conversion as not having happened

#### Scenario: Surface protected targets rather than failing silently
- **WHEN** the foreground window cannot receive synthesized input because it runs at a higher integrity level
- **THEN** the system SHALL NOT report a successful conversion and SHALL make the limitation observable

#### Scenario: A replacement that lands mangled is not a success
- **WHEN** every injected event is accepted but the text that lands differs from the text the replacement intended
- **THEN** the system SHALL report the replacement as failed, SHALL NOT show feedback claiming a conversion, and SHALL record both the intended and the landed text

#### Scenario: A large replacement is not corrupted by its own injection rate
- **WHEN** a replacement removes and reinserts a selection of at least fifty characters
- **THEN** the text that lands SHALL match the text intended, character for character

#### Scenario: A single-word replacement stays fast
- **WHEN** a conversion is applied to a word of about five characters
- **THEN** it SHALL complete within about a quarter of a second, so the common case is not slowed by accommodating the long one

#### Scenario: The old text being left behind is a failure, not a success
- **WHEN** the replacement is inserted but the text it was meant to replace is still present next to it
- **THEN** the system SHALL report the replacement as failed, and SHALL restore the screen by removing only what it inserted — leaving the original text as it was rather than re-inserting a second copy of it

#### Scenario: Removal is judged independently of what the words are
- **WHEN** a replacement is applied in a document that repeats the same word, so that a correct result and a failed removal read alike
- **THEN** the system SHALL still distinguish them, by measuring the text's position rather than comparing only its content

#### Scenario: A long replacement borrows the clipboard and gives it back
- **WHEN** a replacement longer than the paste threshold is applied while the user has text on the clipboard
- **THEN** the replacement SHALL be inserted as one paste, and the user's previous clipboard text SHALL be on the clipboard again afterwards

#### Scenario: A short replacement leaves the clipboard alone
- **WHEN** a replacement at or below the paste threshold is applied
- **THEN** it SHALL be typed rather than pasted, and the clipboard SHALL NOT be touched

#### Scenario: A replacement across a change of script is not corrupted
- **WHEN** a replacement switches the layout from one script to another immediately before inserting its characters
- **THEN** the text that lands SHALL match the text intended, character for character

#### Scenario: An unreadable result is recorded, not treated as a failure
- **WHEN** the target application exposes no way to read back the text that landed
- **THEN** the system SHALL record the replacement as unverified, SHALL NOT repair the text, SHALL NOT show the user a failure, and SHALL allow a cycle to continue from it

### Requirement: Provide manual conversion and undo
The Windows build SHALL let the user convert the last word or selection on demand via a configurable
trigger, cycle through candidate layouts on repeated invocations, and restore the original text and
pre-conversion layout when the cycle completes. When the word is ambiguous, the first candidate
offered SHALL be the preferred ambiguity language (when it is one of the candidates), so a single
trigger invocation yields the same result automatic conversion would. The same trigger SHALL also
cancel an automatic conversion: an auto-fix seeds a single-candidate cycle whose candidate is
already on screen, so the first trigger invocation after it restores the original text and layout.

A cycle SHALL NOT continue from text the build has established is wrong. When a step of the cycle is
reported as failed, the Windows build SHALL end the cycle rather than advance it, so that a corrupted
result is never used as the input to a further conversion. A step that merely could not be read back
SHALL NOT end the cycle.

#### Scenario: Convert on explicit trigger
- **WHEN** the user invokes the manual trigger after typing a word
- **THEN** the system SHALL convert the word to the best candidate layout even if automatic detection would have left it unchanged

#### Scenario: Ambiguous word offers the preferred language first
- **WHEN** the user invokes the manual trigger on a word valid in more than one language and the preference names one of them
- **THEN** the first candidate applied SHALL be the preferred ambiguity language

#### Scenario: Cycle and restore
- **WHEN** the user repeatedly invokes the trigger with no typing in between
- **THEN** the system SHALL advance through the remaining candidate layouts and, after the last one, restore the original text and the layout active before the first conversion

#### Scenario: Cancel an automatic conversion with the trigger
- **WHEN** the user invokes the trigger immediately after an automatic conversion, with no typing in between
- **THEN** the system SHALL restore the original text and the layout that was active before the automatic conversion

#### Scenario: A failed step ends the cycle instead of compounding
- **WHEN** a step of the cycle is reported as failed
- **THEN** the system SHALL end the cycle, and a subsequent trigger invocation SHALL start afresh from what is on screen rather than continue from the failed step's assumptions

#### Scenario: An unverified step does not interrupt cycling
- **WHEN** a step of the cycle lands in a target whose text cannot be read back
- **THEN** the system SHALL continue the cycle on the next trigger invocation, so that cycling works in applications that expose no readable text

### Requirement: Apply exclusion and exception policy
The Windows build SHALL suppress automatic conversion in excluded applications and secure input contexts, and SHALL honor user-configured never-convert and always-convert word lists.

#### Scenario: Skip an excluded application
- **WHEN** the foreground application matches the denied-apps list or is a credential/password context
- **THEN** the system SHALL not perform automatic conversion in that context

#### Scenario: Honor word exception lists
- **WHEN** the typed or converted word matches a configured never-convert or always-convert rule
- **THEN** the system SHALL respectively prevent or force the conversion for that word

### Requirement: Present a tray-based status and control surface
The Windows build SHALL provide a system-tray presence whose flyout shows a live status header — the
foreground window's current layout and whether conversion is on or paused — and offers the core
controls: enable/disable, auto-fix toggle, remember-layout-per-app toggle, pause with selectable
durations, open Settings, and open Help. In a direct-download build it SHALL additionally offer a
check for updates; a packaged build SHALL NOT show that control, nor the automatic-check switch in
Settings, because the Store installs its updates and neither would do anything. In a packaged build it SHALL additionally
offer a way to rate the application, available at all times rather than only when the application
itself asks, so that a user who wants to leave a review need not wait for a prompt or be unable to
after declining one. The check-for-updates control SHALL show a busy state while a check runs. Debug
logging and opening the log folder SHALL NOT appear in the tray; they live in the Settings window's
Advanced section. The tray icon itself SHALL continue to indicate the current layout and a
dimmed/paused state.

#### Scenario: Show status and toggles in the tray
- **WHEN** the user opens the tray icon's flyout
- **THEN** the system SHALL display the current layout and enabled/paused state and provide controls to toggle conversion, toggle auto-fix, pause it for a chosen duration, and open Settings and Help

#### Scenario: Diagnostics controls are not in the tray
- **WHEN** the user opens the tray flyout
- **THEN** neither "Debug logging" nor "Open log folder" SHALL appear there — both are reached from Settings → Advanced

#### Scenario: Update check reflects progress
- **WHEN** an update check is running in a direct-download build
- **THEN** the check-for-updates control SHALL show a busy/disabled state until it completes

#### Scenario: A packaged build offers no update check
- **WHEN** the user opens the tray flyout or Settings in a packaged build
- **THEN** neither the check-for-updates control nor the automatic-check switch SHALL appear

#### Scenario: Rating is reachable without being asked
- **WHEN** the user opens the tray flyout of a packaged build
- **THEN** a control for rating the application SHALL be present, and choosing it SHALL take the same path as accepting the application's own ask

#### Scenario: Rating is absent from a direct-download build
- **WHEN** the user opens the tray flyout of an unpackaged build
- **THEN** no rating control SHALL be shown, rather than one that fails when used

### Requirement: Ask for a Store review once, and only when earned
A build distributed through the Microsoft Store SHALL be able to ask the user to rate and review it, and
SHALL do so at most once unless the user invites a second ask. The request SHALL be made through the
platform's in-app rating facility so that the user does not leave the application, and SHALL be preceded
by the application's own prompt offering a permanent opt-out — the platform dialog carries no such
control, so without a preamble there is no click that means "never ask me again".

The ask SHALL be earned rather than scheduled. It SHALL become eligible only after the application has
demonstrably done its job for this user — a threshold of successful automatic conversions, spread over
several distinct days of use, on an installation that is not new — and those thresholds SHALL be
calibrated against recorded field use rather than chosen by taste. Conversions the user reversed SHALL
NOT count toward the threshold. A conversion made with the manual trigger SHALL count once — the field
log showed manual fixes outnumbering automatic ones — but further taps that steer the same trigger cycle
through its candidates SHALL NOT count, since they are one fix, not several.

The evidence the ask depends on SHALL be local counts only — no typed text, no per-event record, and
nothing transmitted anywhere — and SHALL hold the same line as the debug log, which does not record what
was typed.

No benefit, feature or behaviour SHALL be conditioned on rating the application, and the ask SHALL NOT
be routed by predicted sentiment: every user who reaches the threshold SHALL be offered the same dialog,
rather than the satisfied being sent to the store and the dissatisfied diverted to a private channel.

#### Scenario: The ask appears once the application has earned it
- **WHEN** a packaged build has successfully converted wrong-layout words for this user above the calibrated threshold, across the required number of distinct days, on an installation older than the required age
- **THEN** the application SHALL offer its own prompt asking whether the user would rate it, with three outcomes: rate, not now, and a permanent decline

#### Scenario: Only the explicit acceptance reaches the store
- **WHEN** the user chooses to rate from the application's own prompt
- **THEN** the platform's in-app rating dialog SHALL be shown, parented to that prompt
- **AND** if that dialog cannot be shown, the application SHALL open the store's review page for this product instead, through the launching facility a packaged application is permitted to use, never by starting another process

#### Scenario: A permanent decline is permanent
- **WHEN** the user declines permanently
- **THEN** the application SHALL never ask again, regardless of later versions, later usage, or elapsed time
- **AND** the recorded state SHALL be such that a value it does not recognise means "do not ask" rather than "ask again"

#### Scenario: Deferral costs one further ask, by invitation
- **WHEN** the user defers the ask
- **THEN** the application MAY ask once more, and only once, at a materially higher threshold and after a materially longer interval
- **AND** dismissing the prompt without choosing SHALL be read as a deferral, not as a permanent decline

#### Scenario: The ask never lands mid-sentence
- **WHEN** the threshold is crossed while the user is typing
- **THEN** the application SHALL NOT take focus at that moment; it SHALL hold the ask until the user has been idle, and if no such moment arrives it SHALL carry the pending ask into a later session rather than discard it or force it

#### Scenario: The application does not ask right after getting something wrong
- **WHEN** the application has recently failed to rewrite text, or the user has recently undone a conversion
- **THEN** the ask SHALL be suppressed until that is no longer recent, since asking for praise immediately after damaging a sentence is the worst available moment

#### Scenario: The ask is suppressed wherever interrupting would be wrong
- **WHEN** conversion is disabled or paused, first-run setup is unfinished, a password field has focus, the foreground application is one where conversion is suppressed, another of the application's own windows is open, or the settings file failed to load
- **THEN** the ask SHALL be suppressed

#### Scenario: Every decision not to ask is recorded with its reason
- **WHEN** the application evaluates whether to ask and decides not to
- **THEN** it SHALL log the reason by name, because a prompt that is correctly suppressed and a prompt whose code never ran are indistinguishable on screen
- **AND** the logging SHALL NOT repeat the same reason continuously while the condition persists

#### Scenario: A direct-download build does not ask
- **WHEN** the build is the unpackaged direct-download one
- **THEN** no ask SHALL be armed, shown, or offered, since such an installation has no store entitlement and the platform rating call cannot succeed for it

#### Scenario: The ask can be driven without waiting for the threshold
- **WHEN** the application is started with the diagnostic switch for the review prompt
- **THEN** it SHALL show the prompt immediately, bypassing every threshold, so the window, its translations and its outcomes can be verified without months of use
- **AND** a separate switch SHALL invoke the platform rating call directly and log its status, so that a failure of the call is distinguishable from the call never having been made

#### Scenario: The rating dialog is verified in the flavour that ships
- **WHEN** a release containing this feature is prepared
- **THEN** the platform rating dialog SHALL have been seen working in a store-installed build before that release is published, since a sideloaded package has no store licence and cannot exercise it

### Requirement: Distribute as a signed, offline application
The Windows build SHALL be distributed through the Microsoft Store as a packaged application signed
by the Store, and MAY additionally be offered as a direct-download installer. It SHALL operate
entirely offline for detection, validation and conversion. A packaged build SHALL NOT update itself —
the Store services updates — and SHALL register "start with Windows" through its package startup task
rather than a startup-folder shortcut. A direct-download build MAY check for and install updates
itself, and SHALL state plainly what is missing if a runtime it depends on is absent, rather than
failing silently. A packaged build SHALL carry every runtime it needs that its manifest cannot declare
as a dependency, so that installing it from the Store is sufficient to run it.

#### Scenario: Store distribution is signed without a developer certificate
- **WHEN** the app is submitted to the Microsoft Store
- **THEN** the Store SHALL sign the package, so installing it shows no "unknown publisher" warning

#### Scenario: Packaged builds defer updates to the Store
- **WHEN** a packaged build is running
- **THEN** the app SHALL NOT check for, download or install an update itself

#### Scenario: Start with Windows in a packaged build
- **WHEN** the user enables "start with Windows" in a packaged build
- **THEN** the app SHALL enable its package startup task, which stays visible in Windows' startup-apps settings

#### Scenario: A missing runtime is explained
- **WHEN** a direct-download build starts on a PC without the Windows App Runtime it depends on
- **THEN** the app SHALL name the required runtime instead of exiting with no message

#### Scenario: No runtime network dependency
- **WHEN** the application performs detection, validation, or conversion
- **THEN** it SHALL do so without any network access

#### Scenario: A packaged build needs no prerequisite
- **WHEN** a packaged build is installed from the Store onto a PC with no .NET runtime installed
- **THEN** the application SHALL start and function, because the package carries the runtime

#### Scenario: An installed build can open its windows
- **WHEN** any shipped installer or package is installed and the user opens Settings, Help or the
  welcome flow
- **THEN** the window SHALL appear — a build whose interface resources are missing SHALL NOT be
  publishable, and the build SHALL fail rather than produce one

### Requirement: Remain running with no window open
The application SHALL continue running when no window of its own is open, since its normal state is a
notification-area icon with no main window. Closing a window, or finishing the first-run flow, SHALL NOT
end the process; only an explicit Quit SHALL.

#### Scenario: Finishing first-run setup leaves the app running
- **WHEN** the user completes the welcome flow on a fresh install
- **THEN** the application SHALL remain running in the notification area

#### Scenario: Closing Settings does not quit
- **WHEN** the user closes the Settings window
- **THEN** the application SHALL remain running, and its tray icon SHALL stay available

### Requirement: Present the interface in the user's language
Every string the interface displays SHALL be resolved through the localization layer rather than
hard-coded, and SHALL follow the interface language the user has chosen. English, Ukrainian and Russian
— the languages the application converts between — SHALL be translated in full. Where a language is
incomplete the application SHALL fall back to English and SHALL identify that language as incomplete
where it is chosen, rather than presenting a partial translation as a complete one. Names of physical
keys MAY remain untranslated, since they label the keyboard.

#### Scenario: Choosing a fully translated language
- **WHEN** the user selects Ukrainian or Russian as the interface language
- **THEN** every string in Settings and its dialogs, the tray flyout, the welcome flow, the update
  prompt, the rate prompt and the Help window's own text SHALL appear in that language, excluding
  names of physical keys and names Windows itself supplies

#### Scenario: Choosing an incomplete language
- **WHEN** the user opens the interface-language picker
- **THEN** languages that lack translations for some strings SHALL be identified as incomplete, and
  selecting one SHALL show English for the missing strings rather than blank or untranslated keys

#### Scenario: Language change does not clip the layout
- **WHEN** the interface language changes to one whose text is longer than English
- **THEN** the affected text SHALL remain fully readable — wrapped or given more room — rather than
  truncated

#### Scenario: The tray flyout's pause buttons
- **WHEN** the tray flyout is shown in a language other than English
- **THEN** the status line and the pause-duration buttons SHALL be in that language, and each
  button's label SHALL fit its button

### Requirement: Apply settings changes immediately
The Windows build SHALL commit each settings change to persistent storage at the moment the control
changes, without a separate Save or Cancel step. Surfaces that share the settings (tray flyout, status
card, Settings window) SHALL reflect a change made in any one of them without needing to be reopened.
Closing the Settings window SHALL NOT discard or defer any change.

#### Scenario: A toggled setting persists immediately
- **WHEN** the user flips a setting in the Settings window
- **THEN** the system SHALL write it to storage right away, and the change SHALL survive closing the window without any Save action

#### Scenario: Change reflected across surfaces
- **WHEN** the user toggles conversion or auto-fix from the tray flyout while the Settings window is open
- **THEN** the Settings window SHALL show the new value without being reopened, and vice versa

#### Scenario: Interface language applies in place
- **WHEN** the user changes the interface language in Settings
- **THEN** the open window SHALL re-render in the new language without an app restart

### Requirement: Give feedback on a successful conversion
The Windows build SHALL indicate a successful automatic conversion with a transient, non-focus-stealing
indicator shown near the corrected text that presents the original keystrokes and the converted word
and how to undo the fix. The indicator SHALL disappear on its own, SHALL NOT block or steal focus from
typing, and SHALL NOT post a persistent entry to the notification centre. A conversion that changes
nothing SHALL NOT show it.

#### Scenario: Success shows a transient indicator
- **WHEN** an automatic conversion successfully rewrites a word
- **THEN** the system SHALL briefly show, near the caret, the original and converted forms and an undo hint, then dismiss it automatically

#### Scenario: Undo hint follows the configured trigger
- **WHEN** the feedback indicator is shown
- **THEN** the undo hint SHALL name the currently configured trigger (for example the double-tap key when that is selected)

#### Scenario: No indicator when nothing changed
- **WHEN** detection results in no rewrite (kept, or already correct)
- **THEN** the system SHALL NOT show the conversion indicator

### Requirement: Surface errors and prompts as actionable notifications
The Windows build SHALL present the "cannot change text in this window" case as an actionable system
notification that persists in the notification centre and explains the likely elevation cause, replacing
the transient balloon tip. Where the product offers to remember a word after a fix, the notification
SHALL provide actions to undo the fix and to add the word to the never-convert list. The system SHALL
NOT raise a notification for each successful conversion.

#### Scenario: Protected-target error is actionable and persistent
- **WHEN** the foreground window cannot receive synthesized input because it runs at higher integrity
- **THEN** the system SHALL raise a persistent notification stating it cannot change text there and that the app may need to run as administrator

#### Scenario: Remember-word action updates the never-convert list
- **WHEN** the user chooses "Never convert this" on a conversion prompt
- **THEN** the system SHALL add that word to the never-convert list

#### Scenario: Success does not spam the notification centre
- **WHEN** conversions succeed normally
- **THEN** the system SHALL NOT post a notification-centre entry per fix

### Requirement: Guide first-run setup
On first launch the Windows build SHALL show a one-time setup flow that introduces what the app does,
lists the detected keyboard layouts with each language's dictionary readiness, and lets the user choose
the trigger key with a live preview that runs the real detector on what they type. The flow SHALL offer
to start the app with Windows, SHALL require no operating-system permission grants, and SHALL persist a
completion flag so it does not appear on subsequent launches.

#### Scenario: Onboarding appears once
- **WHEN** the app launches and first-run setup has not been completed
- **THEN** the system SHALL show the setup flow, and SHALL NOT show it again after it is completed

#### Scenario: Detected layouts and readiness are shown
- **WHEN** the user reaches the layouts step
- **THEN** the system SHALL list the installed layouts and, for each, whether its dictionary is available

#### Scenario: Trigger preview runs the real detector
- **WHEN** the user types a wrong-layout word in the trigger step's try-it field
- **THEN** the system SHALL show the conversion the real detector would produce

### Requirement: Manage exception apps visually
The Windows build SHALL let users add excluded applications by selecting from currently running
applications or by supplying an executable file, rather than typing an executable name. Each listed app
SHALL be shown with its icon and friendly name alongside its executable file name. Protected apps (the
built-in password managers) SHALL be shown as locked and SHALL NOT be removable. The never-convert and
always-convert word lists SHALL remain editable in place.

#### Scenario: Add an app from the running-apps picker
- **WHEN** the user opens the add-app picker
- **THEN** the system SHALL list currently running apps (excluding already-listed ones) and add the selected ones to the excluded list

#### Scenario: Protected apps cannot be removed
- **WHEN** the user views a protected password-manager entry
- **THEN** it SHALL be shown as locked with no remove action

#### Scenario: Apps show icon and friendly name
- **WHEN** the excluded-apps list is shown
- **THEN** each row SHALL display the app's icon and friendly name in addition to its executable file name

### Requirement: Render release notes and help as formatted content
The Windows build SHALL render update release notes as formatted text (headings and bullet points) and
SHALL NOT display raw markup. The Help window SHALL present a navigable table of contents derived from
the user guide's sections plus an in-app language switch, and SHALL open external links in the default
browser.

#### Scenario: Release notes render formatted
- **WHEN** an update is offered with release notes
- **THEN** the notes SHALL be shown as headings and bullets, not as raw markup characters

#### Scenario: Help has a working table of contents
- **WHEN** the user opens Help and selects a section
- **THEN** the corresponding section of the guide SHALL be shown, and the in-app language switch SHALL change the guide language without leaving the window

### Requirement: Carry the runtime economically
The Windows build carries its own runtime because the Store channel requires it, and that runtime is
the overwhelming majority of what users download. The build SHALL therefore include only what it
needs, insofar as that can be achieved without weakening the application.

Reducing the payload SHALL NOT be traded against correctness. Where a size reduction removes machinery
that a feature depends on — reflection, COM interop, dynamically loaded interface resources — the
feature SHALL be shown to still work before the reduction is adopted, and the reduction SHALL be
abandoned rather than shipped with the feature broken.

#### Scenario: The runtime carries no components the application never uses
- **WHEN** the application is published for distribution
- **THEN** framework components that nothing in the application references SHALL NOT be included, where the build system can establish that safely

#### Scenario: A size reduction that breaks a feature is abandoned, and the finding recorded
- **WHEN** a size reduction is measured to break any application behaviour that cannot then be restored
- **THEN** the reduction SHALL NOT be shipped, and the result SHALL be recorded so that it is a finding which can be re-tested rather than folklore to be rediscovered

#### Scenario: Size is measured as shipped, not as laid out on disk
- **WHEN** the benefit of a size reduction is assessed
- **THEN** it SHALL be measured on the compressed package the user actually downloads, because the payload's components compress at very different ratios and the on-disk figure misstates which of them are worth attention

### Requirement: Use Fluent backdrop materials on app windows
The app's windows SHALL use the system backdrop material Fluent expects for their lifetime: Mica on long-lived windows (Settings, onboarding) and Acrylic on the transient, dismiss-on-deactivate tray flyout. A window that sets a backdrop SHALL NOT also paint an opaque root background that would hide it. On systems where the material is unavailable the window SHALL fall back to a solid base.

#### Scenario: A long-lived window
- **WHEN** the Settings or onboarding window is shown on a system that supports Mica
- **THEN** its background SHALL render as Mica rather than a flat opaque fill

#### Scenario: The transient flyout
- **WHEN** the tray flyout is shown on a system that supports Acrylic
- **THEN** its background SHALL render as Acrylic

#### Scenario: Material unavailable
- **WHEN** the backdrop material is not available on the running system
- **THEN** the window SHALL fall back to a solid background and remain fully legible

### Requirement: Name every control for assistive technology
Every interactive control SHALL expose an accessible name to Narrator, including icon-only buttons and switches whose visible label is a separate element. A toggle switch whose label is a sibling text block SHALL be associated with that label, and a glyph-only button SHALL carry its own name. When the tray flyout opens, it SHALL place keyboard focus on a sensible first control.

#### Scenario: A toggle switch in the flyout
- **WHEN** Narrator focuses a feature toggle in the tray flyout
- **THEN** it SHALL announce the toggle's name together with its on/off state, not only "toggle switch"

#### Scenario: A glyph-only button
- **WHEN** Narrator focuses the remove button in the Settings exceptions list
- **THEN** it SHALL announce a meaningful name rather than the glyph codepoint

#### Scenario: The flyout opens
- **WHEN** the tray flyout is shown
- **THEN** keyboard focus SHALL land on a first control so a keyboard or Narrator user is not left with no focus

### Requirement: Signal state without relying on colour alone
Any UI state the app conveys SHALL be distinguishable without colour, so it reads in high contrast and to assistive technology. The onboarding step indicator and the "try it" result, and the Settings status pill, SHALL each carry a non-colour signal (text, a glyph, or a state-matched system brush) in addition to any colour. No UI colour SHALL be a hard-coded value where a theme brush exists.

#### Scenario: Onboarding progress
- **WHEN** the onboarding window shows the current step
- **THEN** the step SHALL be conveyed by more than the fill colour of a dot, so it is clear in high contrast and to Narrator

#### Scenario: A non-success outcome
- **WHEN** the onboarding "try it" step reports that nothing was converted
- **THEN** it SHALL be visibly distinct from the success outcome by more than colour

#### Scenario: The Settings status pill
- **WHEN** the app is paused or off
- **THEN** the Settings status pill SHALL reflect that state rather than remaining in its active (success) colour

### Requirement: Keep caret feedback legible in high contrast and still under reduced motion
In a high-contrast theme the on-caret conversion chip SHALL take its colours from the system, and SHALL read them again each time it is shown, so that a theme changed while the app runs is followed by the next chip; a chip already on screen MAY keep the colours it was drawn with. Outside high contrast it SHALL keep its own palette. It SHALL honour the system "show animations" setting, showing and hiding without a fade when animations are off. Its existing click-through, non-activating behaviour and its suppression over password fields SHALL be preserved unchanged.

#### Scenario: High contrast is on
- **WHEN** the system is in a high-contrast theme and the conversion chip is shown
- **THEN** the chip's colours SHALL come from the system theme rather than fixed values, so it respects the user's chosen colours

#### Scenario: High contrast is off
- **WHEN** the system is not in a high-contrast theme and the conversion chip is shown
- **THEN** the chip SHALL look as it did before this change

#### Scenario: Animations are off
- **WHEN** the system "show animations" setting is off and the chip is shown or hidden
- **THEN** the chip SHALL appear and disappear without a fade

#### Scenario: The theme changes while running
- **WHEN** high contrast is switched on, off or to another theme while the app is running
- **THEN** the next chip SHALL use the matching colours without an app restart

#### Scenario: Password suppression is preserved
- **WHEN** the focused control is a password field
- **THEN** the chip SHALL NOT be shown, exactly as before this change

### Requirement: Close windows on Esc
The update prompt, the rate prompt, the tray flyout, the Help window and the Settings window SHALL close on Esc. On the two prompts Esc SHALL be the same answer as "Later". In Settings, Esc SHALL first go to an open dialog, drop-down or text box. The first-run setup window SHALL NOT close on Esc.

#### Scenario: Esc on a prompt the app opened
- **WHEN** the update prompt or the rate prompt is open and the user presses Esc
- **THEN** the prompt SHALL close as if "Later" had been chosen: the version SHALL NOT be skipped, and the rate ask SHALL remain eligible to be shown again

#### Scenario: Esc on the flyout, Help or Settings
- **WHEN** the tray flyout, the Help window or the Settings window is open with nothing inside it using Esc, and the user presses Esc
- **THEN** it SHALL close

#### Scenario: Esc inside the Settings app picker
- **WHEN** the app picker is open in Settings and the user presses Esc
- **THEN** the picker SHALL close and the Settings window SHALL stay open

### Requirement: Do not act on a stray Enter
A window that the app brings to the foreground on its own SHALL NOT bind Enter to its default action, because the user is typing when it appears. A button that has keyboard focus SHALL still answer Enter as buttons do. In first-run setup Enter SHALL advance to the next step, except while the try-it text box has focus.

#### Scenario: Enter typed as a prompt appears
- **WHEN** the update prompt or the rate prompt takes the foreground while the user is typing and the next key is Enter, with no button focused
- **THEN** no update SHALL be installed and the Store rating dialog SHALL NOT open

#### Scenario: Enter in first-run setup
- **WHEN** the setup window is open and the user presses Enter outside the try-it text box
- **THEN** it SHALL advance as the Next button does

#### Scenario: Enter in the try-it box
- **WHEN** the try-it text box has focus and the user presses Enter
- **THEN** setup SHALL NOT advance or finish

### Requirement: Follow the system theme in rendered help content
The help window SHALL render its guide in the app's current light or dark theme, so the content does not show as a bright page inside a dark window. When the theme is dark, the rendered content SHALL be dark.

#### Scenario: Help opened in dark mode
- **WHEN** the system is in dark mode and the user opens the help window
- **THEN** the rendered guide SHALL be shown in a dark treatment rather than a bright white page

### Requirement: Record how long the user's keys were held
Under debug logging, each hold SHALL record its duration and the number of keys queued during it, so that the cost of a rewrite to the typist can be read from the log.

#### Scenario: A hold with queued keys
- **WHEN** an automatic rewrite ends and three keys were typed during it
- **THEN** the log has one line giving the hold's length in milliseconds and the count of three

### Requirement: Hold an Enter that ends a word in the keyboard hook
The Windows build SHALL swallow, in its low-level keyboard hook, an Enter pressed while a word is buffered, and SHALL deliver it through the hold that queues keys during an automatic rewrite: the Enter first, with the Shift state recorded when it was pressed, then any keys typed behind it. The hold for an Enter SHALL be released within its own cap even if no rewrite begins.

#### Scenario: Converted and sent in a chat box
- **WHEN** a wrong-layout word is typed in a chat application's message box and Enter is pressed
- **THEN** the converted word SHALL be the text submitted, and exactly one message SHALL be sent

#### Scenario: Keys typed after the Enter
- **WHEN** the user goes on typing while the Enter is held
- **THEN** those keys SHALL arrive after the Enter, in order, none lost and none doubled

#### Scenario: A correct word sent with Enter waits only for the dictionary
- **WHEN** the user types a word that is left alone and presses Enter
- **THEN** the Enter SHALL be delivered once the dictionary has decided, without waiting for the password-field check, which runs after the Enter is delivered

#### Scenario: The read-back of a conversion before a held Enter
- **WHEN** a word is converted while its Enter is held
- **THEN** the read-back SHALL expect the converted word at the caret with no boundary after it

### Requirement: Hold a Tab that ends a word in the keyboard hook
The Windows build SHALL swallow, in its low-level keyboard hook, a Tab pressed while a word is buffered and neither Ctrl nor Alt is down, and SHALL deliver it through the same hold, in the same order and within the same cap as an Enter that ends a word.

#### Scenario: Converted before the focus moves
- **WHEN** a wrong-layout word is typed in a field and Tab is pressed
- **THEN** the converted word SHALL be in that field before the Tab is delivered, and exactly one Tab SHALL be delivered

#### Scenario: Keys typed after the Tab
- **WHEN** the user goes on typing while the Tab is held
- **THEN** those keys SHALL arrive after the Tab, in order, none lost and none doubled

### Requirement: Let the user switch the Enter and Tab holds off
The Windows build SHALL offer two switches in Settings, under Auto-fix: one for correcting a word sent with Enter, on by default, and one for correcting a word ended with Tab, off by default. With a switch off the key SHALL pass straight through and the word it ends SHALL be left as typed. Both switches SHALL be unavailable while Auto-fix is off, and a change SHALL take effect without restarting the app.

#### Scenario: Tab is off until asked for
- **WHEN** the app runs with settings that have never mentioned Tab
- **THEN** a Tab after a wrong-layout word SHALL NOT be held and the word SHALL NOT be converted

#### Scenario: Enter switched off
- **WHEN** the user switches off the correction of a word sent with Enter and sends a wrong-layout word with Enter
- **THEN** the Enter SHALL be delivered at once and the word SHALL be left as typed

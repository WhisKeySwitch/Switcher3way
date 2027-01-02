# Switcher3way — project handover

App that **auto-detects the language of what you type and switches the keyboard layout** across
**three** languages: English (Latin), Ukrainian, Russian. It ships on two platforms from this one
repo:

- **macOS** — menu-bar app, Swift + AppKit, SwiftPM, universal (arm64 + x86_64), macOS 13+, at the
  repo root. Distributed as an unnotarized DMG. This document describes it unless a section says
  otherwise.
- **Windows** — tray app, C# + WinUI 3, under [`windows/`](windows/). Published on the **Microsoft
  Store** (product `9MXFXL7GG3C5`, live since August 2026) plus a lagging direct-download MSI. See
  "Windows build" below; `windows/RELEASING.md` is its handover.

It's a fork of [rashn/RuSwitcher](https://github.com/rashn/RuSwitcher) (MIT) that generalizes the
original two-layout design to N-way.

> Naming: the **product/app is "Switcher3way"** (`com.switcher3way.app`); the **SwiftPM
> target/module is `Switcher3w`** with sources in `Sources/Switcher3w/` (renamed from upstream's
> `RuSwitcher` in July 2026 — all app-owned identifiers use `switcher3w`/`Switcher3w`; mentions
> of the *upstream project* rashn/RuSwitcher in URLs/attribution are intentionally untouched).
> Code comments are in English (the upstream Russian comments were translated in July 2026);
> write new comments in English.

## Windows build (`windows/`)

Its own product on its own terms, not a macOS port — describe and justify its behaviour in
Windows terms (Win32/WinUI constraints, what the user sees), not by what macOS does.

```powershell
pwsh windows/build-msi.ps1 -Version 0.4.0           # direct-download installer (WiX)
pwsh windows/build-msix.ps1 -Version 0.4.0          # Store package → windows/dist/
pwsh windows/build-msix.ps1 -Sideload -Sign         # a package you can actually install locally
dotnet test windows/tests/Switcher3way.Core.Tests   # 413 tests, no app or permissions needed
python windows/tools/verify-typo-guard.py           # drives the installed app, reads its own log
```

**`-Version` does not stamp the package.** It names the output file and sets the *assembly* version;
the MSIX Identity comes from a hardcoded `Version="…"` in `Package.appxmanifest` that the flag never
touches. Since December 2026 `build-msix.ps1` refuses to build when the two disagree (`-Version 0.8.1`
wants `0.8.1.0` in the manifest; the refusal was run on Windows on 11 December 2026, the matching path has not been). Edit both, then check the artifact rather than trusting the filename — a package called
0.3.1 that identifies as 0.3.0.0 is indistinguishable from the shipped build once installed, and that
is how a whole test session once ran against the wrong binary. `windows/RELEASING.md` has the check.

- **Two flavours, one project.** `-p:Packaged=true` builds the MSIX (Store); the default is
  unpackaged (MSI). `PackageInfo.IsPackaged` branches the updater and "start with Windows".
- **`Switcher3way.Core`** is the shared decision core (resolver, soft gates, phrase tracking,
  `TypoGuard`) with the real test suite. `Switcher3way.App` is the platform shell: `KeyboardMonitor`
  (hook + word buffer), `Engine` (auto-fix + manual cycle), `TextRewriter` (erase and retype),
  `Selection`, `SecureField`, `CaretChip`, `Tray`, `Toast`.
- **Precision is the hard constraint, and it is measured, not asserted.** A false conversion moves the
  layout as well as the text, so it costs the user the rest of the sentence; a missed one costs a
  trigger tap. `NWayResolver` therefore does not convert on a dictionary hit alone — it first asks
  whether the language being typed holds a word one edit away (`TypoGuard.NearMiss`), and it refuses
  to decide words under 6 characters on their own, handing them to the phrase (`Outcome.Defer`, then
  `PhraseTracker`'s retro-correction). Both thresholds come from measurement, not taste: see
  `openspec/changes/archive/2026-08-23-stop-converting-typos`. `TypingSimulationTests` scores this over whole paragraphs,
  which is the only way to see it — per-word, deferring short words looks like a 45-point recall loss
  and is actually free.
- **Debug log:** Settings → Advanced → Debug logging, then
  `%APPDATA%\Switcher3way\Logs\switcher3way.log`, or, on a Store install that never had the
  direct-download build, the same path under the package's `LocalCache\Roaming` (see the data-folder
  bullet below; Settings shows the real one). Diagnostics switches: `diaghint`, `diagtoast`,
  `diagtoastoffer`, `diagcaret`, `diagcaretwinui`, `diagpw`, `diagrewrite`, `diagnochip`, `diagui`, `diagenterstall`,
  `diagreview`, `diagreviewstore`, `diagupdate`, `diaglogfolder`, `selftest`. **Every auto decision is logged, including the decision to do nothing** — leaving a word
  alone is the app's most common action and moves nothing on screen, so without a reason line a guard
  that works and a guard that never ran leave identical evidence. That ambiguity has already produced
  one "it does nothing" report that turned out to be correct behaviour.
- **A sideload package replaces the Store one.** They share the package Name and differ only in
  publisher, so `Add-AppxPackage` removes the Store entry rather than installing alongside. To test
  without disturbing an installed Store build, give the test package a distinct `Identity/Name` **and
  its own activator CLSID** (two packages cannot register the same COM class).
- **Where the data folder is depends on what was installed first** (measured 10 December 2026, test
  package 0.8.0.1). If `%APPDATA%\Switcher3way` already exists, because the direct-download build or
  an unpackaged run made it, a packaged build reads and writes that real folder and nothing appears
  under the package. If it does not exist, the first write creates
  `%LOCALAPPDATA%\Packages\<package family>\LocalCache\Roaming\Switcher3way` instead, and the process
  sees it as if it were in `%APPDATA%`. Nothing else does: File Explorer, a script and the other
  flavour of the app all look in the real `%APPDATA%` and find nothing. So on a clean machine the
  Store build and a sideloaded test build do **not** share settings or a log, and a user's "the log
  folder does not exist" is true from where they stand. `Diagnostics.Dir` resolves the real location
  by looking; a script that reads the log must do the same. The development machine has the real
  folder, which is why this went unseen: it was "verified" there and the comment said so.
- **Notifications differ between flavours** and this cost two certification failures — see
  `Toast.cs` and the `windows.comServer` / `windows.toastNotificationActivation` extensions in
  `Package.appxmanifest`. Test notifications on a *packaged* build only.
- **The rewrite is the dangerous code.** Anything buffered is only safe to rewrite while the caret
  hasn't moved since it was typed; `KeyboardMonitor` clears both buffers on mouse click, app switch,
  caret keys, Ctrl/Alt chords and backspace-into-an-earlier-word for that reason. `Result.Ok` used to
  mean only that SendInput accepted the events; since 0.3.0 the rewrite reads back what actually
  landed, and since 0.4.0 it also checks that the text it replaced is *gone* — by position, not just
  content, because a replacement that arrives correctly *beside* the original passes any comparison of
  what was written. `Mismatch` is put back; `Unverified` means the target exposes no readable text
  (Chromium before its accessibility tree exists) and counts as applied. The erase runs at about 15 ms
  per character because that is what the receiving application needs: batching and shorter accurate
  pauses were both measured and both lost events. See the archived `verify-the-old-text-is-gone`.
  **The reader can be behind the screen** (0.8.1): a browser's accessibility tree runs 200 to 500 ms
  late on a page that does work per keystroke, and the read-back then shows the word half typed or
  the rewrite half done. That was being called a mismatch and "repaired", which typed the
  wrong-layout text back over a correct conversion. Where the caret cannot be counted (every real web
  page) the verification now waits up to 1.2 s for a reading it can believe and never repairs on one
  that does not reflect the rewrite. **A browser test of the rewrite needs a page that re-renders on
  input, as well as a plain one**: the plain page passes on every build.
  **The application can change what was typed** (unreleased, December 2026): Word capitalises the
  first word of a sentence and curls an apostrophe when the word ends, so the app's own `привіт `
  read back as `Привіт ` and was called a mismatch. The read-back now takes a word-initial capital
  and a typographic apostrophe as the text that was typed (`ReadBackJudge.TailAsTyped`), and
  nothing else. **A Word test needs the caret both under about 78 characters and well past it**:
  the two fail differently, and only the second is what a real document does.
- Injected input is deliberately *accepted* (only the app's own `dwExtraInfo`-tagged events are
  ignored), so Remote Desktop and remappers work — and so trigger behaviour can be driven end to end
  by a script.
- **The Store review ask** (`openspec/changes/archive/2026-11-13-ask-for-a-store-review`) asks once, at 75 conversions
  across 5 active days on an install at least 14 days old; `StoreReview` in Core decides it and is
  unit-tested, and a permanent "Rate Switcher3way" row (tray + Settings → About) is there regardless,
  packaged builds only. Two things are worth knowing before touching the numbers. **The Windows debug
  log cannot measure usage** — it only exists on days somebody enabled it, and 48 days of it held 25
  applied conversions, all test words; the thresholds were set against eight days of *continuous*
  macOS logging instead (114 fixes, 48 auto + 66 manual, over 8 days). **Manual trigger fixes
  outnumber automatic ones**, which is why both count toward the threshold and only extra taps of the
  same candidate cycle do not. The counters in `settings.json` (`ConversionCount`, `ActiveDays`,
  `FirstRunUtc`) run with debug logging *off* — counts only: no words, no per-conversion timestamps,
  nothing transmitted. `Thresholds.Shipping.Calibrated = false` is the rollback switch: it disables
  the automatic ask and leaves the manual row.

## Quick start (IDE)

- **Xcode:** `File → Open…` → select `Package.swift` (open the *package*, not a folder). Scheme
  `Switcher3w` builds the executable. Note: running from Xcode won't have TCC permissions under
  Xcode's signature — for real testing, build the bundle with the script below and launch the
  installed `.app`.
- **VS Code / Cursor:** open the `~/Switcher-3way` folder; install the Swift extension for
  LSP. Build/run via the terminal script (Xcode's debugger is optional).
- The Claude Code IDE plugin auto-loads this file for context.

## Build · sign · install (the real loop)

```bash
cd ~/Switcher-3way
bash build_app.sh                       # SwiftPM release (universal) → Switcher3way.app, signed
cp -R Switcher3way.app /Applications/    # install
open /Applications/Switcher3way.app
bash build_app.sh --trial               # 14-day trial flavour → dist/trial/Switcher3way.app
```

- **Three flavours from one source**, chosen by an environment flag that `Package.swift` reads
  for the executable only (the core never differs): direct (free, self-updating), `--appstore`
  (`SWITCHER_APPSTORE`, StoreKit, rejected by the Mac App Store) and `--trial`
  (`SWITCHER_TRIAL`). **Check the binary, not the flag**: merge-verifier once got a build
  compiled with the other flavour's flag, most likely SwiftPM's manifest cache. The tell is
  `strings` on the executable: the trial has `directtrial` and no `switcher3way-releases`, the
  App Store build links StoreKit, the direct build has the updater. **`build_app.sh` now checks
  this itself** (step 3b) and packages nothing if the binary is not the flavour asked for, or if
  it trusts the Paddle-sandbox licence key without `SWITCHER_LICENCE_SANDBOX=1`, or lacks it with;
  it also builds with `--manifest-cache none`.

- `version.json` is the **single source of truth** for version/build (stamped into Info.plist by
  the script; the repo Info.plist version is ignored).
- Signing uses a **stable self-signed cert** `Switcher3way Self-Signed` (login keychain; see
  `signing/README.md`). This is what makes macOS permissions survive rebuilds. Falls back to
  ad-hoc if the identity is missing (then permissions reset every rebuild — avoid).
- Drag-install DMG for another Mac: see "Make a drag-install DMG" in `NOTES-3WAY.md`
  (currently `~/Desktop/Switcher3way-<version>.dmg`).

## Permissions (required to function)

The app needs **Accessibility** (read/rewrite text) and **Input Monitoring** (see keystrokes).
Grant once in System Settings → Privacy & Security. The Accessibility grant is one TCC service
under three names: "Accessibility" before macOS 27, "Device Control and Data Access" on 27.0 to
27.2, and **"System & App Protection Override" from 27.3**, where the app must be added with
"Override System Protections", not the default "Choose Apps" (`Permissions.accessibility`). With the stable cert these persist across
rebuilds. Verify from the log (see Debugging):
`Permissions: accessibility=true inputMonitoring=true postEvent=true`. On 27.3 a Choose Apps grant
logs `accessibility=false … postEvent=false — added with Choose Apps`: the app would detect words
and could not rewrite them, so it does not start. `accessibility=true` beside `postEvent=false`
is a full grant made while the app was running (the preflight stays stale in that process).
If accessibility is false, the app can't convert anything — this was the entire cause of an
earlier "it doesn't work".

## What this fork changed vs upstream

Rationale + detail: `NOTES-3WAY.md`. Summary:

1. **N-way detection** — `Sources/Switcher3wCore/NWayResolver.swift` (`evaluate`). Renders the typed
   keystrokes through *every* installed layout that has a macOS dictionary, validates each
   candidate in its own language, switches to the single unambiguous winner. Words valid in
   **both** uk & ru (e.g. `там`, `город`) convert to the preferred ambiguity language
   (Auto-fix setting, default uk; "off" = leave alone); `PhraseTracker.swift` re-converts
   them when a later word locks the phrase to the other language (July 2026).
2. **Rename** to Switcher3way (Info.plist identity, `build_app.sh`, all UI strings, menu header).
3. **Updater rebuilt for the fork** — the upstream updater was deleted at fork time (so
   stock 2-way upstream releases couldn't clobber the fork); July 2026 added a new one
   (`UpdateChecker.swift` + `UpdateInstaller.swift`) whose ONLY source is the fork's own
   releases on the public downloads repo `WhisKeySwitch/switcher3way-releases`. Hosting started
   there, moved to the main repo in August 2026, and moved back with the 1.6.1 bridge, because the main repo
   is going private and the releases API returns 404 to anonymous clients for a private repo.
   **Publish macOS releases to `switcher3way-releases` only, and a trial build only ever as a
   pre-release**: the updater reads `releases/latest`, which skips pre-releases, so a trial
   published as an ordinary release would be offered to every free install, and installing it
   would start a 14-day clock on people who had the app for free. The main repo's `latest` stays
   pinned at the 1.6.1 bridge for installs at 1.5.2 or older; a notarized build there would
   fail their update silently (pin expires 31 Dec 2026 — see `NOTES-3WAY.md`):
   daily background check
   (General-tab toggle, default on) + "Check for Updates…" menu item; notify → one-click
   verified install (manifest sha256 + same-certificate codesign gate — that's what keeps
   TCC permissions across updates) → relaunch via `AppRelauncher`.
4. **Custom icon** — `icon-design/` (S / Э / Є cycling; `generate_icon_3way.swift`).
5. **UI trims** — About tab buttons removed; Advanced tab "Send log" removed; General tab
   "check for updates" checkbox removed (returned in July 2026 with the fork's own updater,
   see 3); note added explaining auto = all layouts.
6. **Stable signing** — `build_app.sh` signs with the self-signed identity instead of ad-hoc.
7. **UI modernization** (`openspec/changes/archive/2026-07-04-modernize-ui`, from the W1–W4 design-review
   wireframes): Settings became toolbar-tab preferences (General / Auto-fix / Advanced / About)
   with grouped forms and switches; the three exception tables merged into one
   filtered/searchable list; the chained permission alerts became a live onboarding checklist
   window; the menu got a status header, quick-toggles group, and Pause-with-durations
   (new `com.switcher3w.pausedUntil` key; "until restart" is session-only by design).
8. **Identifier rename** (July 2026) — all app-owned `ruswitcher` identifiers became
   `switcher3w`: SwiftPM module/target + `Sources/Switcher3w/`, `com.switcher3w.*` defaults
   keys (with one-time migration), `~/Library/Logs/Switcher3w/switcher3w.log`. Upstream
   references (rashn/RuSwitcher URL in README credits, LICENSE, Info.plist attribution)
   intentionally keep the old name.
9. **Dead weight removed** (July 2026 cleanup) — dormant updater pipeline, upstream README
   (rewritten for the fork), Homebrew cask, upstream icon assets/generators, upstream-stats
   script, `nway-3way.patch`. Only LICENSE + attribution reference upstream now.

## Architecture map

### `Sources/Switcher3wCore/` — the testable decision core (August 2026)

Foundation-only library target, extracted so the logic that decides whether to touch the user's
text is assertable without the app, its permissions, or the machine's installed layouts. Platform
services arrive through protocols, named after their Windows counterparts so the two ports stay
legible side by side.

- **`CoreInterfaces.swift`** — `TypedKey`, `Layout`, and the injection points:
  `DictionaryValidating` (Windows `IDictionaryValidator`), `LayoutCatalog` (`ILayoutCatalog`),
  `WordExceptionList`, plus `CoreLog` (the executable wires it to `rslog` at startup).
  `DictionaryValidating.alphabet(_:)` defaults to `""`, which switches the typo guard off rather
  than letting an adapter that cannot answer veto everything.
- **`SoftGates.swift`** — `passes` (length / all-caps / camelCase / mixed-script vetoes) and
  `letterCore` trimming, shared verbatim by the 2-way and N-way paths.
- **`TypoGuard.swift`** — `nearMiss`: does the language being typed hold a word one edit away?
  Port of the Windows `TypoGuard`, and the answer to the same defect — see below.
- **`LanguageProfiles.swift`** — `LanguageProfile`: per-language script, vowels, sentinel canary and
  native name for en/uk/ru/bg, in one table. The adapter's `vowels`, `NWay.dictionary`'s canaries,
  the rescue's tie rule (`shareScript`) and the Settings popup all read it. A language without a
  profile still takes part on the dictionary alone (fail-open) — that is how Bulgarian ran before.
- **`ShortWords.swift`** — the curated short words of en/uk/ru/bg. Below four letters a dictionary hit
  is not believed on its own, on either side of the decision: `NSSpellChecker` calls `wt` an English
  word, which is how a Ukrainian `це` typed on the Latin layout came back "already a word in this
  layout's language" and was left on screen (the September 2026 report). An **allow**-list, because
  the junk is unbounded and the real short words are a small closed set. Omissions are the dangerous
  direction — a word missing from its own language's list can be converted away — so the lists are
  generous and gated by coverage over real prose (`ShortWordPrecisionTests`) and by a review of
  everything the dictionary accepts under four letters (`ShortWordReview`). The Windows
  `ShortWords.cs` is **generated from this file**; edit here and regenerate, never both.
- **`NWayResolver.swift`** — `evaluate` / `manualPlan` / `render`. Instance-based; the executable
  owns one (`NWay.resolver`).
  **Precision is the hard constraint, and it is measured rather than asserted.** A false conversion
  moves the layout as well as the text, so it costs the user the rest of the sentence; a missed one
  costs a trigger tap. `evaluate` therefore does not convert on a dictionary hit alone: it asks
  `TypoGuard.nearMiss` first, and refuses to decide words under 6 characters on their own, handing
  them to the phrase (`Outcome.held`, then `PhraseTracker`'s retro-correction, and `AppDelegate`'s
  held-run settlement when no word is long enough to settle anything). Both thresholds come from
  measurement, not taste — the numbers are in `openspec/changes/archive/2026-08-23-stop-converting-typos`, produced by
  the Windows port, which shares this algorithm.
- **`PhraseTracker.swift`** — phrase memory and retro-corrections; takes a renderer closure.

`Tests/Switcher3wCoreTests/` covers it (242 cases, `swift test`): soft gates, evaluate outcomes,
manual plan, phrase tracking, the typo guard, and a **dictionary-quality** test measuring the real
NSSpellChecker against `WordFixture.swift`. Everything except that last file is Foundation-only and
guarded with `#if canImport(AppKit)`, so the decision core can be built — and its logic exercised —
on a machine that is not a Mac.

### `Sources/Switcher3w/` — the app

- **`AppDelegate.swift`** — lifecycle, menu-bar item + menu (`rebuildMenu`: status header with
  layout badge/trigger hint/version, quick toggles, Pause submenu; "Check Permissions…" appears
  only when permissions are broken), permission checks, status icon (`⏸`-prefixed while
  paused/disabled). **`handleAutoConvert()`** is the auto-switch orchestrator (word boundary →
  `NWayResolver.resolve` → `TextConverter.convertBuffer` + `LayoutSwitcher.switchTo`). Manual
  ⌥-trigger callbacks (`onAltTap`/`onAltReconvert`) also route through N-way; all three gate on
  `SettingsManager.effectivelyEnabled` (master toggle AND not paused); pause timers live in
  `applyEnabledState()`.
- **`AutoSwitch.swift`** — `Dict` (NSSpellChecker), `LayoutDetector.decide`, `AutoSwitchPolicy`
  (exception lists, denied apps, secure-input, remote). The soft gates now live in the core.
- **`CoreAdapters.swift`** — the production conformances (`SystemDictionary`,
  `SystemLayoutCatalog`, `SettingsExceptionList`) and `NWay.resolver`, the app's single resolver.
- **`SecureFieldDetector.swift`** — the password-field guard (August 2026). Three signals on the
  focused AX element: subrole `AXSecureTextField`, a text field *labelled* as a password (12
  languages — catches unmasked "show password" boxes and JS-masked web forms), and the original
  `IsSecureEventInputEnabled()`. 0.05 s messaging timeout, memoized per focused element, raises
  the Electron/Chromium tree via `AXManualAccessibility`. Gates auto, the manual trigger, and the
  feedback badge. Every failure logs and answers "not a password". `Switcher3way diagpw` prints
  the per-signal breakdown for whatever has focus.
- **`ConversionNotifier.swift`** — `UNUserNotificationCenter`: the throttled "couldn't rewrite
  here" error and the learn-from-undo offer (a notification with an action button, replacing the
  modal alert). Guarded on `Bundle.main.bundleIdentifier != nil` so `swift run` never traps;
  a denial degrades to logging.
- **`KeyboardMonitor.swift`** — CGEvent tap, keystroke buffer (`currentWordKeys`/`prevWordKeys`),
  word-boundary logic, `rslog`, `TriggerConfig`. Buffer resets on arrows/mouse/app-switch (guards
  against deleting the wrong text).
- **`DynamicKeyMapping.swift`** — `UCKeyTranslate` keycode↔char per layout; `convertKeys`,
  `layoutDataForSource`, `translateKeycode`.
- **`LayoutSwitcher.swift`** — TIS layout control: `switchTo(layoutID:)`, `switchToOpposite`,
  `installedLayouts`, `currentLayoutID`, `languageCode`, `autoDetectID1/2`.
- **`TextConverter.swift`** — retype engine (backspace + Unicode insert, clipboard fallback):
  **`beginCycle`**/**`cycleStep`** (N-way candidate cycle — records the pre-conversion layout so
  undo restores it exactly), `reconvert` (clipboard/selection path only).
- **`SettingsManager.swift`** — UserDefaults (`layout1ID`/`layout2ID` are **dormant** — the old
  manual-trigger pair, no longer read; retained for rollback;
  exception lists; feature flags; pause state: persisted `pausedUntil` + session-only
  `pausedUntilRestart`, computed `isPaused`/`effectivelyEnabled`). Keys are literal
  `com.switcher3w.*` strings; `migrateLegacyDefaults()` (called from main.swift before any
  settings read) copies old `com.ruswitcher.*` values once — old keys stay as rollback insurance.
- **`SettingsWindowController.swift`** — Settings as `NSTabViewController` toolbar tabs
  (System-Settings style): General / Auto-fix / Exceptions / Advanced / About, grouped forms with
  `NSSwitch`es, Auto Layout throughout (no more hand-placed frames).
- **`FormUI.swift`** — `FormBox` (grouped box with hairline row separators) + row/header/
  footnote/badge factories shared by Settings tabs and the onboarding checklist.
- **`ExceptionsPane.swift`** — unified exceptions list (one table + segmented filter with live
  counts + search + add/remove; protected password-manager rows show an "always off" badge).
- **`OnboardingWindowController.swift`** — permission checklist window: 1 s live polling of
  both grants, inline launch-at-login switch; replaced the chained NSAlert wizard.
- **`HelpWindowController.swift`** — in-app help: WKWebView window rendering
  `Resources/help/user-guide.<lang>.html`, language re-resolved on every open (uk/ru, else en);
  external links go to the browser. The HTML is generated by `build_app.sh` from
  `docs/user-guide*.md` via `scripts/md2html.py` — the manuals are the single source of truth,
  a missing guide fails the build.
- **`Localization.swift`** — `L10n` strings, 16 languages; `s()` falls back to English.
- **`UpdateChecker.swift`** — fork updater: GitHub Releases API of `switcher3way-releases`,
  numeric semver compare, 15 s-after-launch + daily schedule (gated on the setting), the
  notify alert (Install / Later / Skip This Version), busy state for the menu item.
- **`UpdateInstaller.swift`** — verified install: DMG download → sha256 vs the `version.json`
  release asset (release-notes fallback) → mount → codesign identity must equal the running
  app's → move-aside + `ditto` swap with rollback → relaunch.
- **`CaretIndicator.swift`** — two surfaces on one non-activating click-through panel: the beta
  layout-flag badge (off by default) and the **conversion chip** (`conversionApplied`, on by
  default — typed form struck through → converted form → the configured trigger as an undo hint).
  Falls back to a window anchor when no caret resolves; suppressed by the password guard.
- **`MainStallWatch.swift`** — diagnostics for a busy main thread (December 2026, under debug
  logging only). A background thread pings the main thread every 100 ms; after 0.5 s without an
  answer it logs the last step the main thread marked (`MainStallWatch.shared.mark(_:)`, set at
  every stage of the main tap's key handling and of a conversion's completion). `StepTimer` times
  a conversion's completion step by step. The key hold's drain logs its acknowledgement times.
- Others: `PerAppLayoutManager`, `KeyMapping`/`KeyCodes`
  (static fallback tables), `AppRelauncher` (used by onboarding's restart and the updater).

## Debugging

```bash
defaults write com.switcher3way.app com.switcher3w.debugLog -bool true   # enable file log
# restart app, then:
tail -f ~/Library/Logs/Switcher3w/switcher3w.log

swift test                                            # the detection core's suite (no app needed)
/Applications/Switcher3way.app/Contents/MacOS/Switcher3way diagpw   # password-guard breakdown
```

`diagpw` samples after a 3 s countdown, so you can click into the field you want inspected. It
prints the verdict AND each signal, which is the point: a guard that never fires and a guard that
correctly finds nothing produce identical logs otherwise.

`rslog(...)` is gated behind the debug flag; **`logAlways(...)`** writes regardless, for failures
the user could otherwise never report (AX unavailable, notification registration failing). The
log never records a key as it is pressed, only that one was buffered. **It does record words**: once
the password guard has cleared the field, the `nway:` decision lines carry the word as each layout
renders it, so a debug log is a record of what was typed outside password fields. Treat a log
someone sends as their text.
Logging is gated behind that flag (off by default → no log file otherwise). Startup line reports
permission state. `rslog(...)` is the logger; auto-convert decisions log as `auto: …`.

**A busy main thread** (`grep -E "stall:|timing:|timed out|tap found off" …/switcher3w.log`):
`stall: main thread not answering for … — last step "…"` and `… answered again after …` come
from `MainStallWatch`; `timing: after a conversion — layout switch … status icon … chip … phrase …`
times each step of a conversion's completion; `hold: N key event(s) … sent on in … ms, slowest
acknowledgement … ms, K timed out` is the key hold's drain, where a timed-out acknowledgement is
the main thread failing to answer within 0.25 s. A completion past 250 ms and a drain with a
timed-out acknowledgement are written even with debug logging off; the stall lines exist only
when it is on, because the watch starts only if debug logging was on when monitoring started.

## Conventions & gotchas

- **Nothing slow on the main thread.** The main event tap runs on the main run loop; if the main
  thread does not return to it in time, macOS disables the tap and every key typed meanwhile is
  unseen. A word goes unconverted, or the erase count goes wrong and the rewrite damages the text.
  That is how the first conversion after a launch lost keys in December 2026
  (`openspec/changes/archive/2026-12-25-convert-a-word-sent-with-enter`, task 4.2): the main
  thread went quiet for about 2.5 s, in 3 of 4 scripted runs. The one slow step measured there was
  the **layout sound** (the "sound on layout switch" setting), played on the first letter after a
  layout switch: 143 ms on its first play, 8 to 23 ms after. It now plays on its own queue
  (`KeyboardMonitor.playLayoutSoundIfArmed`, `soundQueue`); only the layout lookup that picks it
  stays on the main thread, with TIS. After the move, 2 of 2 first-after-launch runs were clean,
  which is evidence, not proof. If it recurs, `MainStallWatch` names the step. Audio, network and
  disk belong off the main thread; a call into another process that must stay there is bounded,
  as the Accessibility calls are (0.5 s on the system-wide element, set in `main.swift`).

- **Before merging a pull request, run the `merge-verifier` agent on the branch** and give it only
  the branch or PR number, never a summary of the work. It reruns both suites, compares every
  number in the task records with what it measured, and writes `.claude/state/verified-<sha>`.
  It exists because "357 passed" was once written into a task before the run, which failed, and
  because Windows `Engine.cs` was merged uncompiled.
- **Guards live in `.claude/`** (`settings.json`, `hooks/`, `agents/`; `.claude/state/`,
  `settings.local.json` and `worktrees/` are git-ignored). Running `create_dmg.sh` asks first:
  every run rebuilds and notarizes, and the script itself now stops on any argument (`--help`
  prints usage and builds nothing). `gh pr merge` asks when no verification is recorded for the
  pull request's head commit as GitHub holds it. Ticking a task in an OpenSpec `tasks.md` is
  refused while a decision core has changes newer than its last full, passing test run; the task
  guard covers the two cores and the licence library, not either app. **"Full" means every
  total is in the output**: `swift test` runs one bundle per test target (two since December
  2026: licence, then core), each with its own `Test Suite 'All tests' passed` and count, and the
  stamp needs all of them, at least as many as `Package.swift` has `.testTarget(`s, and records
  their sum. So `swift test | head`, `| tail -30` (the first bundle scrolls out) or a `grep -c`
  leaves none; `| grep -E "Test Suite 'All tests'|Executed|error|failed"` does. The first version
  stamped a six-test sub-suite as the whole suite, and the second the 12 licence tests.
  **Every hook fails open, so each leaves a trace**: `.claude/state/ran-<hook>` is rewritten
  whenever it starts, and `.claude/state/hooks.log` holds each decision and each exception. A
  missing `ran-` file means the hook never started (on Windows, usually no `python3` under that
  name). `python3 .claude/hooks/test_hooks.py` runs their 32 tests. The guards read ordinary
  commands and catch a slip; a tick made with `sed`, or a hand-written `verified-` file, gets
  past them, and `merge-verifier` is the check that counts.
- Module/target name is `Switcher3w` (core library: `Switcher3wCore`); product is `Switcher3way`.
  Keep separate.
- Every rebuild re-signs with the same stable cert → permissions persist. If they suddenly reset,
  the keychain identity is missing — re-import per `signing/README.md`.
- **Never commit** `signing/cert.p12` / private key (git-ignored). Don't ship it in the DMG.
- On another Mac the app is unnotarized → first launch needs right-click → **Open**.
- Both auto-conversion AND the manual trigger are N-way over all installed layouts. The manual
  trigger converts to the best N-way target (and still acts on ambiguous words, since it's an
  explicit request); repeated triggers cycle through the candidate layouts and back to the
  original. There is no user-configurable layout pair (the old Layout 1/2 pickers were removed).

## Current state

- **Windows 0.10.2, built and submitted 2 January 2027; in Store certification** (on the
  maintainer's word, not read back from the Store here). The Caps Lock fix (entry below) and
  nothing else over 0.10.1. Store package read back from the artifact as 0.10.2.0, and its main
  binary holds the `GetKeyState` import; 413 tests. What's-new in en/uk/ru/bg says capitals after
  Caps Lock and words typed under it are right; it does not say the after-Shift case is fixed,
  because the reporter has not confirmed it. Not done: this package installed or typed into (the
  cases were run on test package 0.10.1.5, the same two changed lines), the App Certification
  Kit, the uk/ru/bg wording read by anyone else.

- **Windows 0.10.2, in Store certification: Caps Lock is read as a state** (2 January 2027,
  `openspec/changes/read-caps-lock-as-a-toggle`). A user of the Store 0.10.1.0 reported that a word
  typed quickly with Shift gets a second capital when converted (`Ghbdtn` to `ПРивет`) and that the
  two-capitals correction does nothing; their log had a word kept as "Caps Lock is on" with the
  lock off. **The cause is on every machine.** `KeyboardMonitor` read the lock with
  `GetAsyncKeyState(VK_CAPITAL) & 1`, whose low bit means "pressed since the last call": measured
  in a hook over 18 keys, it was set for exactly one key after any Caps Lock press, on or off, and
  never otherwise, while `GetKeyState(VK_CAPITAL) & 1` was right on all 18. A key with the bit is
  rendered as under Caps Lock and puts the whole word under the Caps Lock rules (no second capital
  lowered, capital checks skipped, correction refused). **On the Store 0.10.1.0, scripted keys in
  Notepad, 14 of 15 wrong:** after Caps Lock on and off, `Ghbdtn` gave `привет` and `ПРивет` on the
  Russian layout stayed; with Caps Lock on, `GHBDTN` was rewritten as `Привет` and `NFR GHBDTN` as
  `Так привет`. On the reporter's machine (Windows 11 Home 26H2) the same bit comes up for the key
  after Shift is released; why is not known, and Shift timing here was right 40 of 40 on the Store
  build. **The fix** is the one call. **After, on test package 0.10.1.5:** the Caps Lock cases 15
  of 15, Shift timing 40 of 40, Notepad Enter 27 of 27; 413 tests, none added, since the reading
  is outside the core. **Not done:** the reporter's machine, anything outside Notepad or by hand.
  macOS was not examined. **A Caps Lock test needs a word typed after the lock is
  switched off as well as words typed under it, and more than one word under it**: the old reading
  was right only for a word with no Caps Lock press before it.

- **macOS, released in 1.8.1-trial: a licence key unlocks the trial build** (29 December 2026,
  `openspec/changes/unlock-the-trial-with-a-licence-key`). Paddle sells the Mac licence from
  ironmade.site (one-time $14.99; live since 31 December 2026, `WhisKeySwitch/ironmade-site` PRs #1 and #2),
  and the licence Worker at `licence.ironmade.site` issues `S3W1-<base64url JSON>.<Ed25519 signature>`.
  The trial build takes it from "Enter Licence Key…" beside Buy, checks it **offline** with
  `Switcher3wLicence` (a new library target, Foundation and CryptoKit, kept out of the detection
  core; 12 tests), keeps it in the keychain (`site.ironmade.switcher3way.licence`, defaults
  `com.switcher3w.licenceKey`) and checks it again every launch; a valid key is `.purchased` and
  the menu says "Licensed to …". **Which public keys a build trusts is compile-time**
  (`TrustedLicenceKeys`): every trial build trusts the **live** key (31 December 2026; private half
  `~/.ironmade/licence-signing-live.pem`, held by the live Worker), and `build_app.sh` refuses a
  trial binary without it and a direct or App Store binary with it; the
  Paddle-sandbox key, under which anyone "buys" with a test card, only with
  `SWITCHER_LICENCE_SANDBOX=1 bash build_app.sh --trial`, which marks the version
  `-trial-sandbox`. **Never publish a `-sandbox` build.** The sandbox private key is
  `~/.ironmade/licence-signing-sandbox.pem` on the development Mac, in no repository. `swift test`
  now runs two bundles (licence 12, core 242) and prints an `All tests` line for each. Seen in the
  app: a sandbox build took the user's own sandbox purchase key, converted, kept it across a
  relaunch, and gave the not-a-key and not-valid messages; a build without the flag refused the
  same stored key. The live key is checked only by its bytes (the app's constant, `public-key-live.txt`
  and the private key agree) and by a key the live Worker issued verifying against it; no live key made for a test is entered,
  since one for a made-up purchase would unlock any copy and the repository is public. The first
  real purchase (31 December, the 1.8.1-trial entry below) unlocked the published app. **Not done:**
  entering a key after the trial has expired in
  the app (the path is the same), a wrapped key typed into the app, and the direct and App Store
  builds are unaffected by design.

- **macOS 1.8.1-trial, published 31 December 2026 as a pre-release: the trial a licence unlocks.**
  `v1.8.1-trial` on `switcher3way-releases`, one asset `Switcher3way-1.8.1-trial.dmg` (SHA-256
  `52260364…5138ad`), built from `3051e67` (#207) by hand: `REQUIRE_DEVELOPER_ID=1 bash build_app.sh
  --trial` with `version.json` set to 1.8.1 build 67 for the build only and restored after (the repo's
  file still describes the direct 1.8.0 release), then the app notarized and stapled, a plain image with
  an Applications link, the image signed, notarized and stapled. Checked before upload: 1.8.1-trial
  build 67, x86_64 + arm64, live licence key 2 copies, sandbox key 0, trial clock present, no updater,
  Developer ID (KRLH2MYRS7), the app in the image the same CDHash. Read back anonymously: the checksum
  matches, Gatekeeper `Notarized Developer ID`, `releases/latest` still `v1.8.0`. Published after
  Paddle completed business verification and approved ironmade.site (31 December). The same day
  ironmade-site PRs #1 and #2 were merged and deployed: the Buy button opens a **live** Paddle
  checkout (`public/assets/checkout.js`: live token and price everywhere except a localhost preview, which
  uses the sandbox), and Download links this image. **One real purchase, by the maintainer:** the
  1.8.1 trial downloaded from the site, a licence bought with Google Pay (Paddle charged it in UAH,
  679.99 including 113.33 VAT, not the $14.99 the site shows), the webhook delivered on the first
  attempt through the Paddle address check, the key issued 0.5 s after billing and emailed 1.1 s
  later, valid against the live public key, and the app's menu showing "Licensed to …" (seen by the
  maintainer). Refunded the same day (full, pending Paddle's approval). **Not done:** the key entered
  after the trial has expired, and the price buyers outside the US are shown.

- **macOS 1.8.0-trial, published 27 December 2026 as a pre-release: a 14-day trial build**
  (#201). The maintainer does not want the Mac build handed out free while the App Store has
  refused it and there is no other way to sell it. `bash build_app.sh --trial` builds the
  direct flavour with the updater compiled out (an update from the free releases would end the
  trial) and `DirectTrial.swift` in its place: 14 days from the first launch, then auto and the
  trigger stop, the menu says "Trial over — conversion is off" in red and offers "Buy
  Switcher3Way…", which opens `https://ironmade.site/#switcher3way` (`Purchases.buyURL`).
  **Nothing can be bought or unlocked in this build**; a licence key, a seller or a paid build
  is undecided. The start date is kept in its own keychain item
  (`site.ironmade.switcher3way.directtrial`, plus defaults `com.switcher3w.directTrialStarted`),
  so reinstalling does not reset it; the App Store flavour keeps its own item, since reading
  another app's item makes macOS ask the user. Recounted hourly, capped at 14 days if the clock
  goes back. Same Developer ID signature and bundle identifier as the direct build, so
  permissions carry over; the version shows `-trial` (`RSDevTag`). English strings only, like the
  App Store flavour. **Published** as `v1.8.0-trial` on `switcher3way-releases`, pre-release,
  one asset `Switcher3way-1.8.0-trial.dmg` (SHA-256 `8a900e2f…5e7e41`), app and image both
  notarized and stapled, built from `87451e1` by hand (sign, notarize, staple the app; a plain
  image with an Applications link; sign, notarize, staple the image), because `create_dmg.sh`
  builds only the direct flavour and writes `version.json`. `releases/latest` still read
  `v1.8.0` afterwards. Linked from the studio site, `ironmade.site` (repo
  `WhisKeySwitch/ironmade-site`, a Cloudflare Worker). **Seen** on the development Mac, in a
  local trial build: `trial(daysRemaining: 14)` on first launch, and with the start set 15 days
  back `expired`, an auto conversion and a trigger refused, the red line and Buy in the menu, no
  Check for Updates. **The published image, the same day**: downloaded anonymously (checksum
  as published, Gatekeeper `Notarized Developer ID`) and installed over the local build;
  permissions carried over; first launch `trial clock started`, `trial(daysRemaining: 14)`, the
  menu "Trial — 14 days left" with Buy. With the start set 15 days back: `expired`, the red line,
  **Buy opened `https://ironmade.site/#switcher3way` in the default browser** (Chrome). Typed by
  the maintainer while expired: 9 words refused (`auto: bail — trial over`), 8 ended with a
  space and 1 sent with Enter, whose Enter was sent on in 6 ms; 2 trigger taps suppressed. Then downloaded in Chrome by
  the maintainer and dragged into `/Applications` (Chrome's quarantine flag on the app):
  **Gatekeeper asked once, "downloaded from the Internet… Apple checked it for malicious software
  and none was detected"**, and after Open the app started with both permissions. The clock was
  reset afterwards. **Not seen:** the hourly flip to expired in a running app (only a launch with
  the start date already past was tried), and the published image on a Mac that never had the
  app, where the permission checklist would appear. **The trial can be reset by its user**, by
  design of a local clock: deleting the keychain item and the defaults key (Keychain Access and
  one `defaults delete`, no admin rights) starts 14 new days; so does a second macOS account,
  since nothing ties the trial to the machine; a system date set back holds it at 14 days for as
  long as it stays back; and a patched binary, re-signed by its user, gets its permissions back
  when granted again. Reinstalling does not reset it. Accepted as a known limit (27 December
  2026): a server that remembers machines would make the trial build talk to the network, which
  it does not today. The part that has to hold is the unlock, which does not exist yet; the
  suggestion is a licence key signed by the seller and checked offline with a public key. The free 1.8.0 image is still downloadable from
  the same releases page, and has to stay there for the updater.

- **Windows 0.10.1, live on the Store: the first word of a sentence in Word** (27 December 2026,
  `openspec/changes/accept-word-capitalising-the-rewrite`). A one-star Store review of
  0.10.0 says the app does not work in Word and slows manual layout switching. Both reproduced on
  the Store 0.10.0.0 and on a test package from `main`, by scripted keys in a blank Word document;
  one defect. Word capitalises the first letter of a sentence when the word ends, the app's
  retyped `привіт ` reads back as `Привіт `, and the comparison was exact. **With under about 78
  characters before the caret** (it can be counted): `Mismatch`, the wrong-layout text typed back,
  the "couldn't convert" notice, 20 of 20, hold about 620 ms. **Past that, which is every real
  document:** Word had already capitalised the typed word, so the photograph did not match, the
  reader was taken to be behind, and the verification waited out its 1.2 s; the conversion stayed,
  `Unverified`, with the keys held about 1,570 ms, 20 of 20. A Ctrl+Shift pressed in that time
  took effect 1.2 to 1.5 s late (78 ms when nothing is being rewritten) and then moved the layout
  off the one just set. Mid-sentence words, a word ended with Enter and the trigger with no space
  were fine throughout, which is why earlier Word checks passed. **The gate found a second
  cause:** Word turns the straight apostrophe the app types into U+2019, so `комп'ютер` and
  `don't` were put back anywhere in a sentence, 12 of 12; and day names (`monday` to `Monday`),
  6 of 6. **The fix** (`ReadBackJudge.TailAsTyped`, used in `TextRewriter.Verify` for the
  photograph and for the reading): a lowercase letter at the start of a word read as its capital,
  and a typed U+0027 read as U+2019 or U+2018, stand for what was typed. Nothing else: an interior
  capital, a typed capital read as lowercase and the letter after an apostrophe are still
  differences, which keeps the two-capitals correction verified. The capital and the apostrophe
  stay on screen. **After, on test package 0.10.1.4:** sentence-initial words `Ok` 40 of 40 at
  both lengths, hold about 290 ms; `Monday`, `don’t`, `комп’ютер`, a phrase correction that begins
  a sentence and the trigger undoing a first-word conversion all `Ok`; 413 tests. **The change
  also closes two holes:** on a local page that capitalises like Word, with the caret uncountable,
  the unchanged build reported a replacement landing beside the original as `Ok` and one that never
  arrived as `Unverified`; both are `Mismatch` now. Unchanged: Notepad Enter 27 of 27, the plain
  Edge page 16 of 16, lone letters 3 of 3, sibling pairs 5 of 5. **By hand, 27 December 2026**, on the user's
  word, the same package in Word: all worked (task 3.6; no log kept). **Not done:** Outlook (both Outlooks here open the user's mail), the heavy page (not
  kept), Tab (its switch is off here), the layout after a trigger undo, double quotes inside a
  phrase correction, and Word settings other than this machine's. **Open, found on the way and
  not this change:** in a short rich-text box in Edge, 1 conversion in 10 was put back although
  the text had landed exactly; the photograph was taken before the reader showed the space the
  user typed, so the caret count came out one too many. Its rate on 0.10.0 is not measured. The
  earlier "hangs" review of 0.8.1 may be the 1.5 s hold; nothing ties them together.

- **Both ports, live in Windows 0.10.1, unreleased on macOS: a word real in Ukrainian and Russian follows the phrase** (26 December
  2026, branch `measure-sibling-pairs`, `openspec/changes/ukrainian-on-the-russian-layout`). From a
  field report on 1.8.0: `так, обламала мены прогулянку лысом` (Ukrainian typed on the Russian
  layout) stayed as typed, because `мены` and `лысом` are real Russian words and locked the phrase.
  Now a kept word real in both languages whose readings differ only at the sibling keys (і/ы, є/э,
  ї/ъ) is a **sibling pair** and locks nothing; once the phrase holds a word only the other
  language has and none only the typed one has, the pairs are converted to it in one rewrite and
  the layout switches (`NWayResolver.keptKind` / `KeptKind`, `PhraseTracker.siblingCorrection` /
  `BuildSiblingCorrection`). Both directions: the mirror is Russian on the Ukrainian layout
  (`сіном сегодня` → `сыном сегодня`). **The rule as first written failed its gate in both
  directions**: it fixed 340 of 341 and 382 of 387 target phrases and moved both damage counts
  (30 → 40 and 38 of 87,843; 13 → 18 and 21 of 39,385), by two routes. A writer's own typo that is
  a real word of the sibling (`мого` for `много`, `дивился` for `дивилися`) counted as evidence;
  and pairs and long shared words (`мой`, `ноутбук`) no longer protected the phrase against a typo
  the sibling-letter rule converts (`мой ноутбук уже стрый` → `стрій`). **What ships carries both
  constraints**: a sibling-only word is evidence only when the typed language holds no word one
  edit away (`siblingEvidenceSkipsNearMiss`), and every word that locked before still guards the
  judgement of the next word, without being evidence (`siblingPairsStillProtect`, `guardLang`,
  the shared word filed as `.shared(lang:)` in Swift and `Neutral(Guards)` on Windows). Each alone
  still failed; together, **every line of the Windows suite outside the recovery rows equals the
  baseline**, and the target phrases come out exact 269 → 307 of 341 (Ukrainian on Russian) and
  276 → 340 of 387 (Russian on Ukrainian), risk rows 1 of 387 and 3 of 341 (design decision 7;
  figures in the change's `measurements/`). Four switches, all on in both cores. Two things the
  constraints cost: many common Russian words are one edit from a Ukrainian word in Hunspell
  (`очень`, `спасибо`, `только`, `здесь`) and are no evidence, so the spec's mirror example became
  `сегодня горжусь`; and words under four letters (`да`) never count, so `та да, обламала мены…`
  with the Ukrainian spelling converts. **macOS's NSSpellChecker does not know `обламала`** in
  either language; the field case converts a word later, at `прогулянку`. Typed by the user into
  Mac test build `1.8.0-sibling-test-1` (still in `/Applications` on the development Mac), in
  TextEdit and Telegram: the field case, the mirror, both trigger undos, and the phrases that must
  stay. TextEdit's spelling autocorrect swaps `обламала` for `обломала` on its own; a phrase
  correction whose segment spans a word the system autocorrected would type the original back,
  which is older than this change. **On Windows, 26 December 2026:** `Engine.cs`, written on the Mac,
  compiled as written in both flavours (0 warnings, 0 errors), and the suite is 386 passed. Run by
  scripted keys in Notepad on test package 0.10.1.1 (own identity), 5 of 5: the field case without
  its comma becomes `так обламала мені прогулянку лісом`, `сіном сегодня` becomes `сыном сегодня`,
  and `сегодня мены были`, `та да обломала мены` and `пахло сіном дуже` stay; both rewrites
  logged `Ok` as "sibling pairs", no mismatch. **By hand, 27 December 2026**, on the user's
  word, test package 0.10.1.2 in Notepad and Telegram: the field case with its comma, the mirror,
  one trigger tap undoing each, and the two phrases that must stay (task 5.4; no log kept).
  **Not done:** a browser.

- **Windows 0.10.1, built 26 December 2026 and rebuilt 27 December with the Word fix, live on
  the Store** (on the maintainer's word, 2 January 2027). The development machine held a
  Store-signed 0.10.1.0 from 27 December 2026, 15:48; its `Switcher3way.Core.dll` contains
  `TailAsTyped`, so it carries the Word fix. **Its binaries are not the ones in the package left
  in `windows/dist`** (rebuilt at 13:55 that day from merged `main`): three files compared, three
  differ. The likely source is the build made from the branch before the merge, which was
  overwritten and cannot be compared; the only source difference would be #199, comments only.
  The first Windows build of the sibling-pair rule and of the Word fix (the two
  entries above), and the first whose Help describes Enter and Tab; no other code over 0.10.0. The four guides again give one path, "Settings → Exceptions", and five tabs
  for both platforms (the Windows exception had come back with #182), and the Bulgarian guide's
  Settings reference has an Exceptions entry. Store package of 27 December read back from the artifact as
  0.10.1.0; the 26 December file was overwritten, and is not what is live, since it had no Word fix. On test package 0.10.1.1, beside the sibling cases: lone letters after an English
  word 3 of 3, Enter 27 of 27, in Notepad. Not done: the Store build typed into (its binaries were read, nothing was typed),
  the App Certification Kit, Tab rerun, and the what's-new text in uk/ru/bg read by anyone else.

- **macOS 1.8.0, released 25 December 2026: a word sent with Enter or ended with Tab.** Carries
  the Enter and Tab holds with their two Settings switches and the Exceptions tab (#182, entry
  below), lone letters across a phrase lock (#172, Known issues), the layout sound played off the
  main thread, and diagnostics only: the decision-timing line (#181), the "tap found off" line
  (#183) and `MainStallWatch`. Built by `create_dmg.sh` from `08c735b`; `version.json` merged in
  #191 (`a70aca2`), tagged `v1.8.0` there, published to `switcher3way-releases` only. Checked
  before publishing: Notarized Developer ID (Team KRLH2MYRS7), the app and the image stapled,
  Gatekeeper accepts the image, the bundle reads 1.8.0 build 66 with no test-build tag. Read back
  anonymously after publishing: `latest` is `v1.8.0`, the downloaded image and `version.json`
  agree on `efd36740…a9934111`; the main repo's `latest` is still the 1.6.1 bridge. **The uk and
  ru update notes were corrected by the maintainer after publishing** (#192, `0384165`) and the
  release's `version.json` replaced the same morning; the checksum did not change. The `v1.8.0`
  tag points at the commit before that correction, so the `version.json` at the tag carries the
  old uk and ru notes; the updater reads only the release's assets. **Updated through the
  updater on the development Mac** the same morning, from a 1.7.12 copy: `update: 1.8.0 available`
  at 07:44:34 UTC, signature checked (team KRLH2MYRS7), installed and relaunched at 07:44:48, both
  permissions and the key-hold tap back at 07:44:50; `/Applications` holds 1.8.0 build 66, its
  CDHash the same as the app in the published image. Words were decided under it from 07:45 UTC,
  the first conversion at 07:49 and 2 by 08:08 (from the log; what was typed is not recorded here). The ru notes' example was
  typed into it at 08:18 UTC: `test z c nj,jq` gave `test я с тобой`, the two lone letters taken
  across the English lock in one rewrite (erase 10), the layout moved to Russian, the space after
  `test` kept (seen on screen by the user). **Not done:** a day of ordinary use of 1.8.0.

- **Both ports, macOS 1.8.0 and Windows 0.10.0, both released: a word sent with Enter, or ended
  with Tab, is corrected** (23 December
  2026, PR #182, `openspec/changes/archive/2026-12-25-convert-a-word-sent-with-enter`). A user's mail: one
  wrong-layout word sent with Enter in Viber, Teams or Telegram was never corrected, because the
  Enter had reached the application before the decision and cannot be re-typed (re-issuing it
  would send the message twice). Now the key is **held** while a word is buffered (Mac: the
  `KeyHold` tap watches for it; Windows: the keyboard hook), the word is decided as after a space,
  rewritten alone with no boundary, and the key is delivered **once**, with its Shift, through one
  idempotent release; a 1.5 s limit delivers it with the word as typed. No undo afterwards (the
  message has gone; the trigger answers "Nothing to convert", the chip has no undo hint). Ctrl, Alt
  and Cmd chords are never held. Settings, Auto-fix: **"Fix a word sent with Enter" (on by
  default) and "Fix a word ended with Tab" (off by default**, because form fields hold logins and
  codes; that risk is not measured), read on every key; constants `holdsEnterAfterAWord` /
  `holdsTabAfterAWord` (Windows `HoldsEnterAfterAWord` / `HoldsTabAfterAWord`) are the rollback.
  **Measured before building** (gate 1.3, a day's sample or less): 90th percentile of a word left
  alone, Mac whole decision 15.2 ms (dictionary 11.1), the active tap 0.34 ms per key; Windows
  dictionary 0.8 ms in own typing, whole decision up to 105 to 110 ms on mid-weight pages because
  of the password check, so **Windows decides before the password check for a held key and checks
  it only for a conversion; the Mac keeps today's order.** **Run:** Windows test packages 0.9.0.31
  to 0.9.0.34 scripted (Notepad 27 of 27 and 13 of 13, Edge pages 16 of 16 and 12 of 12, typing on
  0 to 300 ms behind with nothing lost or doubled, the 1.5 s limit at 1,496 ms, the constant off)
  and by the user in Telegram, Viber and Teams, a web form and an editor; Mac test builds
  `1.7.12-enter-hold-1` and `-enter-tab-1` typed by the user in TextEdit, Telegram, Viber and a
  browser form, both switches. A held key waits a few ms for a word left alone, about 250 to 375 ms
  for a Windows conversion, 75 to 116 ms for a Mac one. **Next to a suggestion popup the held key
  goes to the popup if it is already open**: Telegram `:smile` converted and the Enter picked the
  emoji, sending nothing; a username converted and sent as a mention, one message. The user chose
  not to add a wait. **On the Mac the first conversion after a launch froze the main thread for
  about 2.5 s** in 3 of 4 scripted runs (24 December), long enough for macOS to switch the main
  tap off and a word to go unseen; the layout sound, played on the main thread on the first held
  letter sent back, measured 143 ms there and now plays on its own queue, after which 2 of 2 such
  runs were clean. Not proven to be the cause; `MainStallWatch` (debug logging) names the step
  if it recurs. Both Mac constants off restore the reset (task 4.6, 25 December). Not done: Teams
  @mention, a rich-text box, a heavy page, the Windows Tab constant off on its own. A short word sent alone still stays as typed (Known
  issues). The Mac Settings gained an **Exceptions tab** for the list, which no longer fits on
  Auto-fix (Windows keeps it on Auto-fix). One wrong-layout word in the Mac test was missed while
  the main event tap was off (the `log-why-the-tap-was-off` entry below), not attributed to this.

- **macOS, released in 1.8.0: the circumstances of a disabled tap are logged** (23 December 2026, #183,
  `openspec/changes/log-why-the-tap-was-off`). Diagnostics only; nothing the app does changed. The
  2 s health check sometimes finds the main event tap disabled, and while it is off no keys are
  seen and words go undecided: a wrong-layout word was missed that way on 23 December 2026 at
  15:41:37 UTC. Before this change the log held five episodes (24 September, 13 November, 3, 7 and
  23 December 15:41); one carries the callback's timeout line, the other four say only that the
  tap was off. **No cause is known and none is recorded.** Now each check that finds it off writes one `logAlways` line
  before the re-enable: `health: tap found off — secureInput=… front=… lastKey=…s ago timer=…s since
  last check (+…s late) hold=…`. The secure-input holder comes from the undocumented
  `kCGSSessionSecureInputPID`; measured on 27.3 it is present only while secure input is on and
  names the *responsible* application (a program run from VS Code's terminal reads as VS Code),
  else `pid=unknown`. `lastKey` is a time only, never the key. Installed on the development Mac as
  test build `1.7.12-tapdiag-test-1`, which also carries #181's decision-timing line. **One
  reading so far**, the sixth episode, the same day at 16:59:18 UTC: `secureInput=false
  front=com.viber.osx lastKey=0.0s ago timer=2.86s since last check (+0.86s late) hold=off`, and
  the first re-enable took. One reading is not a pattern; collect more before drawing anything
  from it (`grep "tap found off" ~/Library/Logs/Switcher3w/switcher3w.log`).

- **macOS 1.7.12, released 17 December 2026: lone letters, and the UI against Apple's guidelines.**
  The first Mac build of the lone-letter rule (#166, Windows 0.9.0 entry below) and of the
  guidelines change (#162, entry below). No other code since 1.7.11. Built from `87c839b`, tagged
  `v1.7.12` at `df8c911` (#170), published to `switcher3way-releases` only; the release read back
  anonymously gives the image and `version.json` with matching checksums
  (`7ae54df6…6220b`), Notarized Developer ID. Test build `1.7.11-main-test-1` on the development
  Mac found it, checked the signature, installed it and came back with both permissions and the
  key-hold tap (`update: installed 1.7.12 … relaunching`), driven by clicks, not by hand.
  Before the release the user typed the rule's cases into that test build, in TextEdit and a
  Gmail compose box (task 3.4 of `carry-lone-letters-with-the-word-after`). **Not done:** the
  published 1.7.12 has not been typed into, the rule had no day of ordinary use first, and the
  uk and ru release notes were read by nobody else. The notes name the open gap (lone letters
  after an opening English word, Known issues).

- **macOS 1.7.11, released 15 December 2026: the 27.3 permission split**
  (`openspec/changes/archive/2026-12-19-follow-the-27-3-permission-split`). macOS 27.3 split the Accessibility list in
  two: "System & App Protection Override", where this app lands, and an "Accessibility" list for
  apps with an Accessibility designation only. Adding an app offers two buttons and **the default
  one, Choose Apps, does not work for this app.** Measured in the installed app, TextEdit chosen
  and Notes not: the word was detected and the layout switched in both, the corrected word
  arrived in neither (macOS drops posted keys), the focused field was unreadable in Notes
  (`AXError -25211`, so the password guard was blind), the key-hold tap could not be created,
  and `AXIsProcessTrusted()` said true throughout while the chip showed a conversion. With
  **Override System Protections** everything works; macOS wants an OK on each of five lines
  ("Read, Change, Delete, and Export All Your Data"…) and a password, and then shows a permanent
  menu-bar indicator, "Accessing keyboard and mouse". **The reading that tells the two apart is
  `CGPreflightPostEventAccess()`**: false under Choose Apps, true under the override. So on 27.3
  `Permissions.accessibility` is trusted *and* able to post, a Choose Apps grant is reported as
  not granted, and the checklist says why and which button to press, in Apple's translations of
  the list and both buttons.
  **The app no longer resets its own grant.** The first launch after the update read both
  permissions as false three minutes after boot; the app took that as "reset after update" and ran
  `tccutil reset`. Now a missing reading on an install that had its permissions is watched for 15
  seconds (a judgement, not a measurement), the checklist appears only if it is still missing,
  and Reset is a button that clears only what reads as missing and relaunches.
  **Three older faults came out of the same session.** A tap that could not be created was retried
  by every caller at once (852 failed creates in a minute, 2.6 MB of log): one retry at a time
  now, with a fault after three. `CGPreflightListenEventAccess()` is cached per process and went
  on saying "granted" after a reset. And the Input Monitoring button only asked for the system
  prompt, which did not appear; it opens the list as well.
  **A permission reading is not evidence the app can work**, on either side: trusted did not mean
  able to type, and granted did not mean the tap exists.
  Seen on screen: the wait, the checklist, Reset, both grants, conversions in TextEdit and Notes.
  The Choose Apps message was then seen, and a grant made while the app runs is noticed without a
  relaunch; the check behind it must be the key-hold tap (HID level), because a session-level tap
  can be created under Choose Apps and `CGPreflightPostEventAccess()` stays false in the running
  process after the override is granted. Two restarts as a login item read everything as granted
  at once, so the wait has not been exercised by a real boot. **Not seen:** the new Reset,
  "Ask First", and any language but English. be/bg/hy/ka sentences were not checked by a native speaker. The
  self-signed to Developer ID migration now needs the user to press Reset.
  Published to `switcher3way-releases` as `v1.7.11`; the published 1.7.10 image, installed on the
  development Mac, found it, checked its signature, installed it and came back with both
  permissions and the key-hold tap.

- **macOS, released in 1.7.12: the UI against Apple's guidelines** (15 December 2026, #162,
  `openspec/changes/archive/2026-12-15-conform-the-macos-ui-to-apple-guidelines`). No decision code
  changed. The status item has a spoken name and a tooltip ("Switcher3Way is On — <layout>"); the
  menu has "About Switcher3Way" before Quit, which opens Settings on the About tab; the Settings
  title follows the tab; switches and popups carry their row titles for VoiceOver. Esc and Cmd+W
  close Settings, Help, the checklist and the purchase window (`KeyClosableWindow` in `FormUI.swift`).
  **Cmd+W is matched on `event.characters`, not `charactersIgnoringModifiers`**: the second is ц or
  ш on a Cyrillic layout, and the first hand check passed only because the English layout was
  active. The exceptions list takes Delete, a right-click menu and multiple selection, and
  protected rows are never removed. Help remembers its frame and its place in the guide (it used to
  reload on every open). The badge's backdrop is darker (82%, opaque under Reduce Transparency) and
  it does not fade under Reduce Motion. Fonts are text styles (`AppFont`), not fixed sizes; the
  badge and the menu header keep fixed sizes.
  Seen in test builds, by the user: VoiceOver, the exceptions list, Esc and Cmd+W (under a
  Cyrillic layout too), Help's place and frame, the badge, the tooltip. **Not seen:** the purchase
  window (App Store flavour: built, never opened), the paused and fault wordings of the status
  item, Help reloading after a failed load, the 22 pt About title, any language but English, and
  whether any system setting resizes the app's text (macOS has no Bold Text setting; the Text size
  slider was not tried). `menu.about` and `common.remove` are new in all 16 languages and unread by
  a native speaker in be/bg/hy/ka. The published 1.7.12 was installed on the development Mac by its
  own updater on 17 December 2026.

- **Windows, unreleased: the UI against the Fluent guidelines** (17 December 2026,
  `openspec/changes/archive/2026-12-17-conform-the-windows-ui-to-fluent-guidelines`). No decision code changed; the
  Core suite is 359 as before. Settings and first-run setup sit on Mica and the tray flyout on
  Acrylic. Every switch, combo and glyph button has a name for a screen reader (the switches are
  tied to their label text, the exceptions row's button is "Remove <name>"), setup shows
  "Step 1 of 3", and the flyout puts focus on its first switch. The status pill is green, amber or
  neutral by state. Esc is "Later" on the update and rate prompts, hides the flyout and closes
  Help and Settings; Enter is Next in setup, not while typing in the try-it box. **Neither prompt
  binds Enter, and both park focus off their buttons when they appear**: they take the foreground
  on their own while the user is typing. The caret chip takes a contrast theme's colours
  (`GetSysColor`, with an outline) and does not fade when Windows animations are off; both are read
  each time it is shown, through Win32, because it is a Win32 window. Ten new strings, complete
  in en/uk/ru/bg/de/fr.
  **Four things only the installed build showed.** The flyout's first opening refused the focus
  request, because its contents do not exist until it has been shown once. The step dots vanished
  in high contrast, where the ordinary fill brushes are the window's colour. Two row titles were
  clipped in French and Ukrainian. And **the Help window's contents rail had always been blank**:
  its buttons bound to a tuple's fields, which a binding cannot see (`HelpSection` is a record
  now). Read from the source for 0.8.1, not looked at on a Store build.
  Checked by script on Developer-signed test packages 0.8.1.1 to 0.8.1.4, dark mode: names and
  focus through UI Automation, keys by SendInput, the chip's alpha sampled every 15 ms, high
  contrast and animations switched for the session. **Not seen:** Narrator by ear, light mode,
  the update prompt with release notes (the Store flavour never offers one), the "Off" pill, the
  MSI installed. The uk/ru/bg/de/fr wording is unread by a native speaker. The App Certification
  Kit was not run; the maintainer left that to the Store. A state shown by colour is one element
  per state with its brushes in XAML, switched by visibility: a brush fetched in code does not
  follow a theme change while the window is open.

- **Windows, unreleased: the hold is logged, and the read-back wait is not what holds the typist**
  (19 December 2026, `openspec/changes/archive/2026-12-19-release-held-keys-before-the-read-back`, closed at its gate).
  A one-star Store review of 0.8.1 says the app "hangs". The proposal supposed the cause was the
  0.8.1 wait for a lagging reader (up to 1.2 s) running inside the key hold, and measured before
  changing anything. `KeyboardMonitor.EndHold` now logs `hold: N ms, K key(s) queued` under debug
  logging, N being the time until the first held key is sent on; that line is the only code kept.
  Measured on test package 0.9.0.11 (own Identity/Name, beside the Store build), 20 conversions per
  target, each followed 150 ms later by the next word: the hold's 90th percentile is 349 ms in
  Notepad, 354 to 380 in plain and rich-text boxes in Edge and Chrome, 491 and 593 on a heavy page
  (200 elements rebuilt per key), and 369 over 12 conversions typed by hand in Gmail. **The
  verification went past its second reading 0 times in those 152**, so the wait cost nothing; the
  hold is the erase, the retype and two readings. The wait ran only on pages three times heavier
  (at a 600 ms pause 10 of 20 went past the second reading, 9 of them catching up 50 to 200 ms
  later in a hold of about 650) and once per browser start, where a single read-back
  call took 1.5 s. A late, believed, wrong reading: 0 of 199. **Two costs it did show, both open:**
  every conversion holds the next keys for 300 to 400 ms, and on a heavy page the decision arrives
  after the next word has begun, so the word is left as typed (9 of 10 at a 150 ms pause, 600
  rebuilt per key, Edge). The review's "hangs" is not explained. **In a field with under about 80
  characters before the caret the count is usable and the wait cannot engage**: a browser test of
  the wait needs a field that already holds a paragraph. The 0.8.1 heavy page was not kept and was
  rebuilt from its description; it may be lighter than the original, which logged catch-ups up to
  1,122 ms. The development machine held a Store-signed 0.9.0.0 on this day.

- **Windows 0.10.0, built 23 December 2026, live on the Store by 25 December 2026** (on the
  maintainer's word, not read back from the Store here). Four things over 0.9.0. **A word
  ended with Enter or Tab is converted before the key goes through**
  (`openspec/changes/archive/2026-12-25-convert-a-word-sent-with-enter`). The key is swallowed in the
  keyboard hook when a word is buffered and put at the head of the hold queue; the word is decided
  and rewritten with no boundary; then the key is sent on once. For a held word the dictionary is
  asked before the password check, and the key is released early when nothing can be rewritten
  (1 to 8 ms). A 1.5 s limit delivers an undecided key and forbids the late rewrite, as do a click
  and a change of window. There is no undo after it: no cycle is seeded and the chip has no
  trigger hint. Two switches on the Auto-fix tab, `ConvertOnEnter` (on by default) and
  `ConvertOnTab` (off by default, because form fields often hold logins and codes); the constants
  `HoldsEnterAfterAWord` and `HoldsTabAfterAWord` in `KeyboardMonitor` are the build's rollback.
  `diagenterstall` stalls the decision for 3 s to force the limit. Scripted: Enter in Notepad 27
  of 27 and on a local page in Edge 16 of 16, Tab 13 of 13 and 12 of 12, every held key sent on
  once, every rewrite `Ok`. By hand, on the maintainer's word: Telegram, Viber, Teams, a web
  form, an editor's completion list. **Beside a suggestion popup the key picks the suggestion**
  and sends nothing; a username typed on the Ukrainian layout was converted and sent as a mention
  once, and the timing was left as it is. Open: after the limit the log says "the user typed on
  before the rewrite could start", which is not what happened; Tab in a rich-text box, a form
  that validates on leaving the field, a spreadsheet cell. The four new strings are unread by a
  native speaker in 15 languages. Rerun on test package 0.10.0.1, built from the merged release
  branch: Enter 27 of 27, Tab 13 of 13, in Notepad. **The Mac sources merged with this were not
  compiled together:** `AppDelegate.swift`, `KeyHold.swift` and `KeyboardMonitor.swift` combine
  the Enter work with #183 (the tap log), git merged them without conflict, `swift test` does not
  run on the Windows machine, and the maintainer chose to merge without it. Built and tested on the
  Mac before 1.8.0: the merge check of #182 ran `swift test` (225, 0 failures) on the combined
  sources, and the Mac test builds of them were typed into. **The Store
  build has no update check:** "Check for Updates…" is gone from the tray flyout and the fallback
  menu, and "Check for updates automatically" from Settings → Advanced, packaged builds only; the
  direct-download build keeps all three. The 0.8.1 window that pointed to the Store page is still
  in the code and only `diagupdate` opens it. **Exceptions is its own Settings tab**, the third of
  five, where it used to be the lower half of Auto-fix. Five tabs did not fit in 620 px (the last
  was cut off in Ukrainian), so the window is 720 wide, and the search box is on its own line: beside
  the three segments it had always covered the third. The Mac moved its list to a tab of its own on the same day (task 6.11 of the Enter change), so
  the guides give one path, "Settings → Exceptions", for both. **Lone letters across a lock** (#172,
  Known issues) is in a Windows build for the first time and its two `Engine.cs` lines are now
  compiled. The main spec was edited directly for the first two; there is no OpenSpec change.
  Checked on test packages with their own identity, by element names through UI Automation and by
  captures I looked at: the flyout and the Advanced page without the update controls; the five
  tabs in English, Ukrainian, Russian and Greek; scripted keys in Notepad, `test z p nj,j.` gives
  `test я з тобою`, `test a nj,j.` keeps the `a`, 3 of 3. **Not done:** the direct-download build
  run with any of this, the fallback menu, adding and removing an exception on the new tab, light
  mode, Narrator, and the what's-new text in uk/ru/bg read by anyone else. In Greek "Added by you"
  and "Add app…" on that tab are in English; they were before.

- **Windows 0.9.0, built and submitted 17 December 2026; in Store certification** (on the
  maintainer's word, not read back from the Store here). The first Windows build of the Fluent
  UI change above and of the two "unreleased, both ports" entries below (a word's length, held
  words following an ambiguous conversion; `Engine.cs` for the second is now compiled and was run:
  `,enb p nj,j.` gives `бути з тобою`, `[jxe` gives `хочу`, `he[[` is kept, by scripted keys into a
  plain test window that exposes no text, so no rewrite was read back). It also carries
  **lone letters following the word after them**
  (`openspec/changes/carry-lone-letters-with-the-word-after`): `я з тобою` typed on the English
  layout came out as `z p тобою`, because a single letter is filed as unrecognised and an
  unrecognised word never starts a correction. Now a conversion also takes the single letters
  typed straight before it, when each becomes a one-letter word of the target language and is not
  one where it was typed (`PhraseTracker.TakeLoneLetters`, switch `CarriesLoneLetters`). `a` and
  `x` before a Ukrainian word stay; `z plan` before one stays. The rule only follows a conversion
  that is happening anyway. Measured by `TypingSimulationTests.Lone_letters_follow_the_word_after_them`,
  the one measurement that keeps one-letter words: six-word phrases holding one come out exact
  171 of 171 instead of 137 (uk on en), 219 of 251 instead of 173 (ru on en), 155 of 157 instead
  of 123 (en on uk, en on ru), 121 of 171 instead of 115 (uk on ru), 170 of 251 unchanged (ru on
  uk); a writer fumbling their own language has 13 of 39,385 phrases changed with the rule off and
  on, and the rule took a letter 0 times there. 361 tests. **Those are the 0.9.0 build's figures.
  On `main` since #172** (lone letters across a lock, Known issues) the same measurement reads 122
  of 171 for uk on ru and 3 letters taken in the damage runs, each putting back a letter an
  earlier wrong conversion had displaced; 13 of 39,385 is unchanged, and the suite is 363. Store and sideload packages read back
  as 0.9.0.0; the sideload one was run with scripted keys into a plain test window. Not done: the
  trigger undoing such a conversion, Notepad, a browser rich-text box, and anything by hand.
  The Swift port (`takeLoneLetters`, `LoneLetterTests.swift`) was written on Windows; on the Mac
  it built and passed as written on 17 December 2026 (212 tests, 1 skipped, 0 failures, the five
  new ones among them). Typed by the user into a Mac test build the same day, in TextEdit and a
  Gmail compose box: `123 z p nj,j.` gives `123 я з тобою`, `a` and `x` stay, `a p` takes only
  the `p`, and one tap of the trigger undoes it (task 3.4 has the lines). A scripted typing test should put a sentinel word first: the first key
  after taking focus can be lost, and a wrong erase count would otherwise look the same.

- **Both ports, macOS 1.7.10 and Windows 0.9.0: a word's length is the letters it becomes** (December 2026,
  `openspec/changes/short-words-that-open-a-phrase`). `хочу` typed on the English layout is `[jxe`:
  three letters as typed, so it was held as too short and a one-word message of it needed the
  trigger. Every Cyrillic word with х, ъ, ж, э, б or ю did this: 15 of the 180 corpus words of four
  and five letters typed alone on English. The short-word band is now entered on the winner's
  letter count (`LengthByWinner` / `lengthByWinner`); `рухх` → `he[[` is still held, because the
  winner has two. Measured by `TypingSimulationTests.Words_typed_alone`, which **asserts that no
  four- or five-letter word typed alone across scripts waits**: 81 of 81 and 99 of 99 act at once
  (74 and 91 before), typo rows unchanged; on this Mac's NSSpellChecker 13 of 13 against 0.
  Counting every typed symbol was measured and converts typos (uk 4 of 1,399 against 1). One corpus
  phrase changes: an ambiguous word (`было`/`біло`) now acts at once on the preference where it
  used to wait for the next word. Run in the Windows app on 17 December 2026 (0.9.0 entry above).
  On macOS it is in the `v1.7.10` and `v1.7.11` tags (#146, merged 11 December; read from the
  tags, not from the published images) and has not been looked at in the Mac app.

- **Both ports, macOS 1.7.10 and Windows 0.9.0: held words follow an ambiguous conversion** (December 2026,
  `openspec/changes/carry-held-words-with-an-ambiguous-conversion`). `бути з тобою` typed on the
  English layout came out as `,enb p тобою`: the last word, valid in Ukrainian and Russian, was
  converted on the preference, and only a single-winner word went back for held words. Now a held
  word remembers what it read as (`heldReads` / `HeldReads`), and a word converted on the preference
  or the lock takes the held words before it that read as the chosen language
  (`heldCorrection` / `BuildHeldCorrection`). A held word that reads as something else is a barrier;
  nothing is locked. Measured by `TypingSimulationTests.Held_words_follow_an_ambiguous_conversion`,
  switch `CarriesHeldWordsWithAmbiguous`: six-word phrases of Ukrainian typed on English come out
  exact 340 of 341 instead of 318, Russian on English 345 of 387 instead of 340; the rule fired 0
  times in 87,843 phrases of a writer fumbling their own language. **Those are the figures from
  the day the rule was measured. On `main` the same run reads** 340 instead of 319, and 344
  instead of 339 (rerun 18 December 2026). The Russian phrase lost is the length change's, entry
  above: `было хорошо хотя совсем не так`. What moved the two "before" figures by one was not
  traced. **That damage run is wider than
  the older gate** (one fumble anywhere, three letters and up) **and shows 30 phrases changed today,
  rule off or on**: `пшиу` → `gibe`, `ifne` → `шату`, and one that takes the rest of the sentence.
  Open. Windows `Engine.cs` was compiled and run on 17 December 2026 (0.9.0 entry above). On
  macOS it is in the `v1.7.10` and `v1.7.11` tags (#146; read from the tags, not from the
  published images) and has not been looked at in the Mac app.

- **macOS, unreleased: the winning word is logged, and a trigger step that changes nothing goes
  last** (December 2026, `openspec/changes/explain-wins-and-skip-unchanged-cycle-steps`). From three
  days of the 1.7.9 candidate's log. A single-winner conversion was the one outcome with no `nway:`
  line, so a conversion the user undid could not be explained; it now writes
  `nway: win → <lang> [renderings]`. And with the Ukrainian layout active, the trigger on a token no
  dictionary knows (`п1`) offered Russian first, the same characters, so the first tap showed
  nothing (5 of 17 triggers). Same-text steps now follow the ones that change the screen
  (`NWayResolver.visibleChangesFirst`, keystroke and selection paths), unless the evidence points at
  them. They are moved, never dropped. Windows needs neither: it logs the word and de-duplicates
  the cycle by text. Released in 1.7.10. The `nway: win` line is in the installed app's log (20 of them by 15
  December 2026); the reordered trigger step has not been looked at there.

- **macOS — 1.7.10, released 11 December 2026** (1.7.12 above is the current one; 1.7.9 was built twice as a candidate
  and never published, so its number is not reused): one build carrying everything since
  1.7.4, namely the key hold, the dictionary warm-up and the redrawn installer window (the 1.7.5 and
  1.7.6 entries below), the two-capitals fix and its optional setting, the four- and five-letter
  rule against the phrase, and the uk/ru sibling-letter rule. 1.7.5 to 1.7.8 were test builds or an
  unpublished candidate and were never released; their numbers are not reused.
- **Windows 0.8.0, not on macOS: a word kept as a typo is revisited** (December 2026,
  `openspec/changes/revisit-words-kept-as-typos`). `привіт` typed on the Russian layout lands as
  `привыт` and is kept, because Russian has `привык` one ordinary letter away; the next word moved
  the layout and the greeting stayed. Now such a word remembers the one language it reads as
  (`Outcome.Keep.WouldBe`, `WordKind.KeptAsTypo`): a phrase correction toward that language goes
  back for it, and a second kept word reading as the same language converts both (a same-text word
  such as `дякую` counts as one of the two, two same-text words alone do not). Measured by
  `TypingSimulationTests.A_word_kept_as_a_typo_is_revisited_when_the_phrase_settles`, switch
  `PhraseTracker.RevisitsKeptTypos`: six-word phrases begun on the wrong layout come out exact 269
  of 341 instead of 247 (uk on ru) and 276 of 387 instead of 230 (ru on uk); fumble-first phrases
  changed 0 of 8,516 before and after; the 22 existing corpus lines identical. Not fixed:
  `привіт це нова версія`, because `нова` is a real Russian word and locks the phrase first.
  **Three older defects came out of testing it in Notepad, all fixed in the same change.** A
  multi-word rewrite sometimes lost or replaced the letter typed straight after a space (8 of 21
  phrase corrections; the read-back caught each one), fixed by a 30 ms pause after an interior
  space (0 of 26 since). The repair after such a mismatch erased the full count when the text had
  landed short, and twice ate the line break above. And Enter or Tab straight after a space did
  not end the phrase, so its language and words carried onto the next line. **A scripted test that
  types one case per line was being helped by the previous line's phrase without showing it**; the
  first `привыт це нова версія` run in this file's history passed its last three words that way.
  Windows 11 Notepad autocorrects typed words itself (`програмаа` became `програма` with the app
  logging "kept"), so a Notepad result that differs from the log is not always the app.
- **Both ports, macOS 1.7.10 and Windows 0.8.0: the typo guard and the uk/ru sibling letters** (December 2026,
  `openspec/changes/guard-sibling-layout-typos`). Ukrainian typed on the Russian layout differs from
  what was meant only at the keys the two layouts type differently (і/ы, є/э, ї/ъ), and a word
  with one of those is the only evidence that the layout is wrong. The typo guard discarded it:
  Russian holds a cognate one substitution away at that very letter (`версыя` beside `версия`), so a
  user's whole Gmail sentence stayed on the Russian layout. Now, for a single same-script winner, a
  substitution at a position where the two renderings differ is not counted
  (`siblingLayoutPositions`); dropped, doubled, swapped and inserted letters still are. Measured
  (`PrecisionRecallTests.Sibling_layout_letters`): Ukrainian on the Russian layout 33 → 43 of 53
  fixed; typos converted 0 of 3,373 Ukrainian and 0 of 3,944 Russian, before and after.
  **It does nothing for the other direction**: Russian on the Ukrainian layout stays at 11 of 31,
  17 kept as typos, because there the Ukrainian neighbour differs at an ordinary letter
  (`клавиатурі` beside `клавіатурі`: и for і, the same key on both layouts), which is spelling, not
  layout. That is open. A Russian corpus (`PrecisionRecallCorpus.Ru`) now exists; before this
  change nothing in the suite measured a Russian writer.
- **Both ports, macOS 1.7.10 and Windows 0.8.0: four- and five-letter words against the phrase** (December 2026). A
  word under six letters whose only reading is another language was refused outright once the
  phrase had settled in the active layout's language, so `hello` typed after a Ukrainian word
  stayed `руддщ`: 0 of 63 corpus words of that length were fixed. Lowering the band to under four
  letters, the obvious change, fixed 50 of 63 and **failed the paragraph gate**: `рукую` became
  `here.` mid-paragraph and took the layout, and 2 of 665 typos converted. What shipped instead:
  such a word converts unless it reads as a fumble of the phrase's own language, meaning
  word-shaped there **and** one edit from a real word (`looksLikeAFumbleOfThePhrase`). 35 of 63
  fixed, 0 of 665 typos converted, every other number unchanged. Either half alone is worse: the
  near miss alone fixes 31, the shape alone 15. Measured by
  `PrecisionRecallTests.Against_the_phrase_four_and_five_letters`; rerun it before touching this.
- **Both ports, macOS 1.7.10 and Windows 0.8.0: two capitals at the start of a word** (December 2026). A
  Windows 0.7.3 field log had one user type every greeting with Shift held a letter too long
  (`ВІтаю`, 16 of 16). The five in the wrong layout were vetoed as camelCase and reported as "not a
  word in any installed language". Now (#134) a word of five letters or more that starts with two
  capitals and has no further capital passes the soft gates (`SoftGates.isShiftSlip`), and a
  conversion lowers the second capital (`ВЫтаю!` → `Вітаю!`); `IDs`, `URLs`, `МВт` stay vetoed,
  because `IDs` on a Russian layout is `ШВы`. The other ten were in the right layout:
  `openspec/changes/correct-two-initial-capitals` adds an **optional setting, off by default**
  (`fixTwoCapitals` / `FixTwoCapitals`, Auto-fix tab) that corrects those too, through
  `CapitalCorrection` in each core. The apps ask it only where the resolver has just said
  "a real word of this language", and the rewrite is the ordinary one with no layout switch.
  Two things measured: **the macOS spelling service accepts `ВІтаю` and `ПРивет` as typed** (Hunspell
  rejects them), so the rule asks the dictionary about the lowercase word and never about case; and
  only six dictionary words of five letters or more are really written this way (`ВКонтакте`,
  `XEmacs`…), kept in `TwoCapitalWords` and checked by `scripts/two-capital-sweep.py --check`.
  An undone correction is remembered for the session only, not added to never-convert, which would
  also stop that word being converted from the wrong layout. **Windows was built and
  run with all three unreleased changes on 2026-12-07** (packaged test build, Notepad, scripted keys;
  results in each change's `tasks.md`): the correction, its undo and its refusals behave as written,
  `версыя` converts and `hello` after a Ukrainian word converts. Still untested: Word/Outlook (which
  fix capitals themselves and may trip the Windows read-back), browsers, Viber and Telegram. The
  macOS app has had one run in Word only. One gap that run showed: `привіт` typed first on the
  Russian layout stays `привыт`, because Russian holds `привык` one ordinary letter away, and a word
  kept as a typo is not revisited once the phrase settles.
- **macOS — 1.7.6, never released under that number; shipped in 1.7.10** (December 2026): 1.7.5 below, plus a dictionary warm-up, from
  checking the four Windows 0.7.3 fixes against the Mac. Three cannot occur here: the Mac never reads
  the text back after a rewrite, so there is no verification to be fooled by a no-break space or by a
  reader looking at the wrong element; and macOS has one current layout, read through TIS, not one per
  thread. The fourth does, in miniature: the first lookup after the spelling service starts (as after
  a login) took 217 ms in English against about 1 ms later, and a decision that late meets a user who
  has typed on. `NWay.warmUpDictionaries()` asks one word per installed language when monitoring
  starts, through the raw dictionary so a slow first answer cannot start a quarantine
  (`dict: warmed en,ru,uk in N ms`). **1.7.5 exists only as a test build** (the hold, on the work
  Mac); the release is 1.7.6 so that two different binaries never share a version.
- **macOS — 1.7.5, a test build only** (December 2026,
  `openspec/changes/hold-keys-during-rewrite`): keys typed during a rewrite are held, not left to
  land inside it. The retype could only *notice* a key (listen-only tap) and abort, by which time the
  key was in the document: 1 in 184 rewrites in a two-week log. Now a second, **active** tap
  (`KeyHold.swift`), at the head of the stream on its own thread, is enabled only while a rewrite runs
  (4 s cap) and swallows the user's keys; they are re-posted after the layout switch with
  `kSwitcher3wReplayMarker`, which the main tap treats as real typing. Rules in the core
  (`HeldKeys`, 10 tests): nothing is delivered while a rewrite runs, a rewrite started by a replayed
  space pauses the drain, the hold ends only when the queue is found empty. Each replayed key press
  waits for a main-thread acknowledgement queued behind the word-boundary handler, so a burst cannot
  run into the next word's rewrite. A key that got past the tap before the hold means no rewrite at
  all. `KeyHold.enabled = false` restores abort-and-restore. Tap ordering verified with
  `scripts/hold-tap-spike.swift`. Measured with `scripts/type-during-rewrite.swift` in TextEdit, nine
  gaps between the space and the next letter: **1.7.4 damaged 7 of 9 lines** (at 0–60 ms the first
  backspace erased the letter just typed), **1.7.5 damaged none** — 80–250 ms converted with the
  letter after the word, 0–60 ms left as typed, because the letter was in the document before the
  rewrite was scheduled, about 90 ms after the space (password check + dictionary lookups). That
  decision window, not the 50 ms rewrite, is the larger exposure on the Mac. Holding from the word
  boundary would convert those too, at the cost of an active tap at every space: not done. Open:
  a day of normal typing (task 3.2) before release.
- **macOS — 1.7.4** (December 2026): no main-thread stalls on a slow app. Found while checking the
  Windows 0.7.2 hang on the Mac: the password guard, caret chip and deaf-typing check ask the frontmost
  app about its focused element on the main thread (where the event tap lives), and the 0.05 s/0.25 s
  timeouts were set on the *application* element only. A timeout does not carry to the elements it
  returns — measured with the target paused: app element 0.25 s, its window 1.50 s (the system
  default). `main.swift` now sets 0.5 s on the system-wide element, which bounds every element
  (0.50 s in the same test) while explicit per-element timeouts still win (0.06 s). Tap disables
  (`tapDisabledByTimeout`) are now logged with `logAlways`; they were re-enabled silently, so a stall
  left no trace. Keys typed during a rewrite landing in the gap are 1.7.5's subject, above.
- **macOS — 1.7.3** (November 2026, `openspec/changes/convert-words-left-behind`): words are no
  longer stranded inside a phrase correction. A field log showed `Це все, xbv z …`: Ukrainian typed on
  the English layout, the held words around `чим я` converted, `чим` and `я` left in Latin. 4 of 15
  corrections in a fortnight did this. Two causes: a phrase correction reproduced *every* kept word
  verbatim, including ones that are no word where they were typed (now `WordKind.unrecognised` —
  converted when a correction already spans it, never starting one); and the short-word lists missed
  `він`, `чим`, `от`, `же`… The lists are now checked against **every** 1–3 letter string the
  dictionary accepts (`ShortWordReview`: 4,676 strings classified, uk/ru/bg). The suite fails on an
  unclassified one, and on a listed word whose keys spell a listed English word on US (`еру`/the).
  The combination measurement is unchanged row for row: it cannot see phrases, and
  `WordsLeftBehindTests` replays the field episodes instead. Windows carries the same rule;
  `ShortWords.cs` now has a Bulgarian list.
- **macOS — 1.6.0** (September 2026, `openspec/changes/stop-missing-wrong-layout-words`): the
  recall release. A twelve-day field log (5,731 auto decisions, 121 manual triggers) showed the app
  leaving wrong-layout words alone for six reasons, all now fixed or measured: the typo guard ran on
  4–5 letter words two letters below its documented band (all 26 of its keeps were real words, 0
  typos); the phrase was locked by tokens with no evidence ("10", ".", "e", "wt" — 35 of 48
  phrase-disagree keeps); an uk/ru ambiguity was dropped when the lock was English; contractions and
  hyphenated words failed the letters-only gate; a Russian word typed on the Ukrainian layout never
  switched the layout (now it does, without retyping, once the phrase reads as ru — unconditional it
  flipped 15/1399 uk typos into ru); and a lone vowel-less held word ("щт"/on) still waits, because
  the rule measured 8/76 false conversions on real abbreviations and ships OFF behind
  `NWayResolver.vowelLessHeldWordEnabled`. Measured on the Windows corpus: recall 51.7→57.5% and
  51.8→69.9%, paragraph damage 0→0, per-word typo precision 0→1/1399 and 0→1/1049. Windows core
  carries the same edits and rides the next `windows-v*` tag.
  Then the sixth cause, reported from the field as "it keeps converting це into wt": it converted
  nothing — Ukrainian typed with the English layout active lands as `wt`, the dictionary calls that
  an English word, and the app kept it. `ShortWords.swift` now requires a short hit to be a word
  people type (see the architecture map). Coverage over real prose 100% in all three languages; the
  same change took the dormant vowel-less rule's false conversions from 8/76 to 2/76 on macOS and
  0/76 on Windows.
  **Unreleased on `main` (2026-10-14): Bulgarian on macOS** — the Bulgarian slice of
  `openspec/changes/detect-chosen-language-combinations` (German/French there are not done):
  profile + short-word list + canary `здравей`; same-script rescue ties go to the preference;
  `ambiguousLang` accepts `bg` (popup shows Български when a Bulgarian layout is enabled); 🇧🇬 badge;
  and **transliterating layouts** (`Layout.transliterates`, detected from the `a e i o u` keys) are
  not auto-fix targets unless current — Bulgarian Phonetic types `reda` as `реда`. Russian Phonetic
  and Ukrainian QWERTY are exempt (`NWayResolver.transliterationExempt`), pending their own decision.
  An excluded phonetic layout still *witnesses*: a word on it keeps rather than going to another
  language (`claimedByTransliteratingLayout`). English apostrophe words are judged by grammar
  (`Contractions.swift`) — BDS puts `ч` on the apostrophe key and NSSpellChecker accepts `fr'd`.
  Measured numbers and the one open gate failure (en+ru+bg typos 0.33% vs 0.28% bar) are in that
  change's `tasks.md`. `ShortWords.cs` not regenerated yet; not yet verified in the installed app.
  **Unreleased on `main` (2026-09-24): a quarantined dictionary no longer hands the word to its
  sibling.** The field log showed `Вітаю` → `Вытаю` and unopposed ru wins on uk/ru shared words,
  every one inside a uk quarantine window: `isAvailable == false` dropped uk from the candidate set,
  so the preference was never asked. Quarantined languages now stay in `byLang` as untrusted
  candidates (`DictionaryValidating.isQuarantined`); a word-shaped untrusted rendering contests a
  sibling win unless the phrase backs it, and the rescue weighs it by shape. `QuarantinedCandidateTests`.
  1.5.2: the manual cycle lists the winning layout once, not twice.
  Promotion matched the winner into the candidate list by rendered text alone, so for a word built
  from letters uk and ru place identically it evicted the *other* language — one ⌥ tap changed
  nothing on screen and the third language was unreachable; on the auto path the cycle collapsed to
  a single step. Found in a field log as `manual: 2 candidate(s): RussianWin→RussianWin`.
  1.5.1 carried the gibberish rescue of 1.5.0 plus the two defects it surfaced — a word may not END
  in four consonants (`Шкудфтв`/Ireland read as plausible Russian), and the resolver no longer
  trusts a dictionary that answers wrong (see `openspec/changes/quarantine-a-lying-dictionary`:
  one verdict per decision, canary probes, verify-before-act). 1.4.0 was the typo-guard release.
  Feature-complete: 3-way auto + manual switching, custom icon, in-app updates from the fork's own
  releases (`switcher3way-releases`), modernized UI (toolbar-tab
  Settings, onboarding checklist, status-first menu with Pause), stable signing, abort-safe
  retype with phrase-aware ambiguity resolution.
- **Windows — 0.8.1 live on the Store** (built 10 December 2026; live by 11 December, on the
  maintainer's word, not read back from the Store here;
  `openspec/changes/windows-field-fixes-after-0-8-0`). Six defects from one user's mail thread of 8
  and 9 December, with logs from two machines; five fixed, one not reproduced.
  **`шт` was being converted to `in`,** with the layout: 22 of the vowel-less rule's 27 firings in
  his logs. The rule had been admitted on a fixture of 76 abbreviations reading 0, and the fixture
  did not hold `шт`. The fixture's tokens are now a production table (`VowelLessAbbreviations`, both
  cores, `scripts/vowel-less-tables.py --check`) that the rule consults, with `шт`, `гл`, `фт`
  added. "0 of 76" is now true by construction and proves nothing. The evidence is
  `VowelLessEnumerationTests`: the strings the rule can convert are a closed set, 117 per Cyrillic
  layout, and each is classified there as an abbreviation or as noise. **A fixture of examples
  cannot admit a rule; an enumeration of what the rule can touch can.**
  **The exception list was not asked when held words settled;** it is now asked for every word a
  phrase correction would re-render (`PhraseTracker` takes the check like its renderer).
  **A rescued name was un-rescued:** `Microsoft`, filed as defaulted, was re-rendered to `Ьшскщіщае`
  by the next phrase correction. Reproduced on the Store 0.8.0 (`Microsoft 365 dthcsz` gives
  `Ьшскщіщае 365 версія`). A rescued word is now its own kind and is re-rendered only into a real
  word (`WordKind.Rescued`, `NWayResolver.IsWord`); the Swift core carries the same and is still to
  be run on the Mac. Typed literally, `Microsoft Store була` ends `Microsoft Store ,ekf` on every
  build: the rescue moves the layout, `Store` locks the phrase English, and `,ekf` is three letters.
  That is open and is not this defect.
  **The multi-line mismatch was a lagging reader,** not a line break: see the rewrite bullet above.
  Before, 5 of 6 rewrites on the heavy test page were undone; after, 0 of 8, and the two real
  failures (replacement beside the original, replacement never arriving) are still mismatches. The
  second of those is now reported and **not repaired**, because the old repair erased text that had
  never landed out of the line before it.
  **"Check for updates" on the Store build** said "You're up to date" without knowing. It now says
  updates come from the Store and offers the Store page. Asking the Store was built and removed:
  the listing and `docs/privacy.html` promise the Store build makes no network connections.
  **"Open log folder"** opened a path that does not exist on a clean Store install; see the
  data-folder bullet in the Windows section.
  Not fixed: the trigger ignoring a mouse selection in his Roundcube. On a current Roundcube in Edge
  the selection is found in both editors; the app now logs which element said nothing was selected.
  Built 2026-12-10: 352 tests, store and sideload packages read back as 0.8.1.0, 8 Notepad and 10
  browser cases on the sideload package (352 was the suite that day; it is 359 now). The App
  Certification Kit, run by the maintainer the same day: overall PASS, 23 of 24, the one failure the
  optional "Blocked executables" test (`windows/RELEASING.md` says what to expect from it). Not
  done: Gmail by hand, and the installed Mac app (the Swift side builds and its suite passed there).
- **Windows — 0.8.0, on the Store before 0.8.1** (submitted 7 December 2026; the development machine held a
  Store-signed 0.8.0.0 by 10 December). The first Windows
  build of the three "unreleased, both ports" entries above: the two-capitals conversion and its
  optional correction (`FixTwoCapitals`, off by default, the reason for the minor version), four- and
  five-letter words against the phrase, and the uk/ru sibling-letter rule. It also carries the
  Windows-only entry above, a word kept as a typo being revisited, with its three rewrite and phrase
  fixes. Plus one fix found while
  checking the new switch: the "Language for ambiguous words" box had always shown empty, because its
  items came from one `AmbLangs()` list and its selection from another and WinUI does not match equal
  records. Built 2026-12-07 (325 tests; store and sideload packages read back as 0.8.0.0). Fifteen
  scripted Notepad cases on the sideload package, fourteen as wanted; the fifteenth is the `привыт`
  gap described above. By hand on a test build: Word, Telegram, Gmail compose. Not run: Outlook,
  Viber, and nothing has shown that a capital correction leaves `ConversionCount` alone, since the
  counter reaches `settings.json` once a day (the skip in `ReviewPrompt.NoteConverted` was read).
  **Three capitals (`ВЫТаю`) are outside the rule and stay as typed**; a user test hit that and it
  looked like a failure. A Ctrl or Alt chord mid-word drops the buffer, so that word gets no
  decision and no log line beyond `buf: cleared (command chord)`.
- **Windows — 0.7.3 live on the Store** (December 2026). Four fixes, the first from a two-day field
  log off a 0.7.2 machine: 72 `Mismatch` results against 59 `Ok`, and in 51 of them the text had landed
  exactly as wanted. A browser rich-text box (Gmail compose, the Teams message box — any
  `contenteditable`) stores a space at the end of a line as U+00A0; every rewrite ends in the boundary
  the user typed, the read-back compared exactly, so the app called its own correct conversion a
  mismatch, put the wrong-layout text back and showed "couldn't convert that word here". The trigger
  failed the same way (37 abandoned cycles). Not new in 0.7.2 — the verification has done this since it
  was written, and it was only ever exercised in plain text boxes. `TextRewriter.ReadBack` now reads a
  no-break space as a space. Reproduced on the Store 0.7.2 and fixed on the packaged 0.7.3 with a local
  `contenteditable` page in Edge and with a real Roundcube (both its plain-text and HTML editors, run
  from Docker with a dummy mail server); then confirmed by hand in Gmail on the test build; Teams confirmed after the layout fix below. **A browser test of
  the rewrite needs a rich-text box as well as a plain one — they do not store the same characters.**
  The other 20 mismatches in that log were Roundcube, and were something else: the focused element was
  the whole document (`type=50030`) and the read-back returned the compose form's header labels, the
  same string before and after every rewrite. That exact page state was not reproduced — a stock
  Roundcube in Edge focuses the editor properly — but its signature was, by typing with the caret
  parked in a page's static text. `Verify` now answers `Unverified` instead of `Mismatch` when the
  photograph never showed the typed word and the rewrite changed nothing the reader can see: a reader
  that is not looking at the caret is not evidence the rewrite failed.
  **And Teams, which was neither.** The new Teams keeps its top-level window in `ms-teams.exe` and its
  message box in a WebView2 process, each thread with its own keyboard layout. A layout request posted
  to the top-level window does change the layout the user types in — on the WebView2 thread; the
  top-level thread never moves (measured: uk requested, top thread stayed 0x04090409, focus thread went
  to 0xF0A80422). The app read the top-level thread, so a switch that had worked was logged `via None`
  and every later word was judged against a layout the user was no longer typing in: `ghbdsn` read as
  `привіт`, "already a word", left alone. `LayoutSwitcher.InputThreadOf` now resolves the thread that
  holds keyboard focus; the current-layout read, the switch confirmation, the tray badge and the
  per-app memory all use it. Confirmed by hand in Teams: en→uk, en→ru and uk→en all `via Primary : Ok`.
  **The layout that matters is the focus window's thread, not the foreground window's.** A `via None`
  beside an `Ok` rewrite is the tell.
  **And the first word of every session.** The Hunspell dictionaries loaded on first use — about 2–3 s
  for en + uk + ru, `uk.dic` alone being 8.9 MB — which put the load inside the first decision after
  every launch. By the time it arrived the user had typed on, and since 0.7.2 that means "nothing
  touched": three fresh launches, three first words decided 2.7 s late and left alone. `Engine.Start`
  now warms them on a below-normal background thread (`dict: loaded en,uk,ru in 2154 ms`), and the
  loader is a `Lazy` so the warm-up and an early first word share one load. After: first word
  converted, three of three. This was found chasing a single 6 s `ui: … not responded` on the first
  chip after a fresh launch on a loaded machine; that stall did not recur in nine further launches,
  six before the warm-up and three after, so whether the load caused it is a guess, not a finding.
- **Windows — 0.7.2 live on the Store** (December 2026). The fix for a Store review
  and the email behind it: after boot the app sat in the tray not responding, or with no icon, until
  ended in Task Manager (Windows 11 26H2). `Win32Tray` added its icon once, never checked the result,
  marked it added anyway, and from then on only *modified* an icon that did not exist — and it ignored
  `TaskbarCreated`, so an Explorer restart lost the icon for good. Now the add is checked and retried
  every 3 s, and `TaskbarCreated` re-adds it. Also: the single-instance redirect no longer waits on
  the STA main thread (bounded at 10 s), and `UiWatchdog` logs any UI-thread stall over 5 s with
  debug logging off — Partner Center files this app's crashes and hangs as "Uncategorized" (about
  3–6 devices a day, so each spike in its chart is one machine), which gave nothing to go on.
  **0.7.2 also carries the typing-during-a-rewrite fix**, from a user's Telegram screenshot
  (`lLj,hbqдень` for "Добрий день"): a key typed while a word was being rewritten landed inside the
  rewrite, the abort put the original back *after* it, and the next word was then converted against a
  screen the buffer no longer described — reported `Ok`. Reproduced in Notepad at any gap under about
  150 ms after the space. Now `KeyboardMonitor` holds the user's keys for the length of an automatic
  rewrite and sends them on afterwards, after the layout switch (`TryBeginHold`/`EndHold`, 4 s cap);
  if the user typed on before the rewrite could start, nothing is touched. Clean at 0–300 ms gaps and
  in continuous typing, on the packaged build, Notepad only. The manual trigger path is unchanged
  and unexamined.
  Built on Windows 2026-12-03 (247 tests; store and sideload packages read back as 0.7.2.0); the
  icon showed after a reboot and two `TaskbarCreated` re-adds were logged.
  **And the hang itself, which the taskbar fix was not.** 18 and 20 minutes into two sessions
  `UiWatchdog` logged a stall that never recovered: the tray window answered sent messages, a click
  opened the flyout as a black window, nothing queued ran. The native stack of the frozen UI thread
  was an incoming COM cleanup call → oleacc → an outgoing release into another process → a wait with
  no end. Since 0.7.0 `ReviewPrompt.Evaluate` ran `SecureField.IsFocusedPassword` on the UI thread
  every 400 ms — a call into whichever application had focus, leaving cross-process proxies for the
  collector to release back on the UI thread later. Very likely the 0.7.1 "ended in Task Manager"
  reports. Now the probe runs only once every other condition says "ask"; anything the UI thread asks
  another process goes through `OtherProcess.Ask` (pool thread, 250 ms, fallback); proxies are
  released at once. Reproducible on demand: suspend the focused application and watch the log —
  before, `not responded for 5 s … responding again after 15 s`; after, nothing. **Never call into
  another process from the UI thread, and never leave a cross-process COM object to the collector.**
  The delayed-release path cannot be triggered on demand; only hours of use confirm it.
- **Windows — 0.7.1 live on the Store** (November 2026). 0.7.0 before it carries the rating feature
  (`openspec/changes/archive/2026-11-13-ask-for-a-store-review`) — an in-app "Rate Switcher3way" entry plus a once-ever
  ask gated on 75 conversions / 5 active days / 14 days installed — and the **vowel-less held-word
  rule switched on**, which had been waiting since 1.6.0 for its fixture to read zero and now does
  (0/76 on Hunspell; macOS stayed off at 2/76, a deliberate divergence recorded on the constant;
  see "Lone short messages" under Known issues for what that number is now).
  **0.7.1** is the Windows half of macOS 1.7.3's `convert-words-left-behind` (#120): a word no
  dictionary knows, a single letter included, now converts when a phrase correction already spans
  it, and `ShortWords.cs` was regenerated with a Bulgarian list for the first time. Corpora identical
  before and after: recall 57.5% / 69.9%, 0 mangled paragraphs, uk typos 1/1399, en typos 1/1049,
  short typos 0/403, vowel-less 0/76 (247 tests). The package is
  `windows/dist/Switcher3way-0.7.1-x64-store.msix`, identity verified as 0.7.1.0 by reading the
  manifest out of the artifact, and is live on the Store since November 2026. The MSI channel still sits at 0.6.1 and is a separate decision.
  Earlier: 0.4.0 (August 2026), the typo-guard release, reached the Store only after three
  certification failures on 10.1.2.10 Functionality — silent trigger, then injected input being
  discarded, then notifications dropped entirely in the packaged build. The lesson from all three:
  **verify in the flavour that ships.** The MSI keeps a `windows-v*` pre-release tag so
  `/releases/latest` stays the macOS DMG for the macOS updater.
- **Both ports now refuse to convert a typo** (August 2026). The resolver used to reason "not a word
  here, a word there, therefore wrong keyboard", which cannot express the likelier explanation — you
  mistyped your own language — so it converted typos and took the layout with them. A user left over
  it. Measured typo-conversion went 2.9% → 0% with paragraph recall unchanged.
- **Gibberish rescue** (August 2026, `openspec/changes/rescue-wrong-layout-gibberish`): words no
  dictionary knows (jargon `апка`/`айді`, names `Kyiv`) now convert when the typed rendering is
  gibberish in the typed language and word-shaped in exactly one other (`WordShape` +
  `NWayResolver.rescued`; ru/uk pair → ambiguity preference). Measured: 0 keep-side false
  conversions, recall 0.80 latin→cyrillic / 1.00 reverse (`RescueQualityTests`).
- **Unreleased on `main`: Bulgarian and Serbian, Windows only** (`windows/src/…/dict/`, with the
  licence trail and the syllabic-R shape rule). Nothing in it touches the macOS sources, so it rides
  the next `windows-v*` tag, not the macOS one. The settings-preservation fix this bullet used to
  track shipped in Windows 0.5.0.
- **macOS visual pass done** (2026-08-25): W1/W2/W4 verified against the wireframes and approved
  (`openspec/changes/archive/2026-07-04-modernize-ui/tasks.md`, task 7.1). Still open there:
  the localization smoke test (task 7.2, switch interface language to uk/ru) and W3, which only
  shows on first launch or after a permission reset — check it when it naturally appears.

## Known issues / next steps

- **A four- or five-letter fumble at the start of a phrase can take the layout.** With one fumble
  anywhere in a six-word phrase of the writer's own language, 30 of 87,843 phrases are changed
  (`пшиу` → `gibe`, `ifne` → `шату`, `міта` → `мыта`, and `day my nmae is helen and` loses the rest
  of the sentence). The older gate fumbles only the first word at six letters and up and reads 0.
  **A fix was measured and rejected on 11 December 2026**: holding such a word when it looks like a
  fumble of the typed language cut the 30 to 14 or to 1, and made 29 of 89 English words typed
  alone on the Ukrainian layout wait for a second word (`that`, `this`, `when`). The user ruled
  that out, and `Words_typed_alone` now fails the suite if a rule does it again. Unmeasured idea:
  decide by how common the winning word is (the rule was right about `gibe` and `шату` and wrong
  about `that`); it needs a common-word list the project does not have.

- **Short-word lists are curated, so they are never finished** — `ShortWords.swift` decides which
  short dictionary hits are believed. A word missing from its own language's list can be converted
  away when the phrase is already settled the other way, so treat an "it converted a word I meant"
  report as a missing entry first, and add it with a coverage case. Serbian has no list at all and
  falls through to the dictionary alone, which is the pre-fix behaviour.
- **Lone short messages** ("Hi", "no", "так" as the whole message) still need the trigger: the held
  run wants two short words. The **vowel-less** slice of this is now fixed on Windows — a lone word
  with no vowel of the typed language (`щт`/on) settles on its own since 0.7.0, admitted at the 0/76
  the rule was always gated behind. Words with vowels still wait. **macOS keeps it off**, so the two
  ports deliberately differ here. Its fixture read 2/76 in September 2026 and reads 0/76 now
  (rerun on the Mac, 17 December 2026), and **that zero is not a reason to switch it on**: since
  the 0.8.1 change the fixture's tokens are the production table the rule consults, so the number
  is true by construction, and the same fixture read 0 on Windows while the rule was converting
  `шт`. What the macOS constant waits for is the enumeration of every string the rule can convert
  (`VowelLessEnumerationTests` on Windows), run against this port's dictionary. That has not been
  done.
- **Package size** — 94% of the 46.7 MB Windows package is the bundled .NET + WinUI runtime;
  dictionaries are 5%. Trimming measures at **68% off** (45.9 → 14.5 MB compressed) and breaks three
  things, two of them silently — most seriously browser password-field detection, because
  `SecureField` fails open and a broken guard looks exactly like a working one. Gated proposal with
  the measurements and an abandon condition: `openspec/changes/trim-the-bundled-runtime`. Shipping
  English-only dictionaries and downloading the rest was measured at 2.2 MB and rejected; it becomes
  the right design at a fourth or fifth language, not at three.
- **Not code-signed on the MSI channel** — SmartScreen warns. Needs an OV/EV certificate from a CA;
  self-signed does not satisfy SmartScreen. x64 only, no arm64 build.
- **Release hosting needs a decision by 31 December 2026.** `switcher3way-releases` is the live
  update source and must stay public and unarchived. The main repo's `latest` is pinned at the
  1.6.1 bridge for old installs; that pin expires at year end (`NOTES-3WAY.md`).
- **Lone letters across a lock: fixed in macOS 1.8.0 and Windows 0.10.0** (17 December 2026, section 4 of
  `openspec/changes/carry-lone-letters-with-the-word-after`). `test z p nj,j.` gave
  `test z p тобою` in 1.7.12 and Windows 0.9.0: both correction builders return nothing when the
  phrase is locked to another language, and the lone-letter step sat after that return. It
  happened before a single-winner word too, not only before one valid in Ukrainian and Russian,
  which is what the 1.7.12 notes say. Now `BuildLoneLetterCorrection` / `loneLetterCorrection`
  returns the letters alone in that case (switch `LoneLettersCrossALock`); held and defaulted
  words still stop at the lock, and the held-run settlement does not call it. Measured by
  `Lone_letters_follow_a_conversion_across_a_lock`: after an English opener, uk phrases exact 826
  of 1,026 instead of 701, ru 1,270 of 1,506 instead of 1,045; phrases changed for a writer in
  their own language unchanged in all five damage rows. `Engine.cs`'s two changed lines, written on
  the Mac, were first compiled for Windows 0.10.0, where `test z p nj,j.` gives `test я з тобою`. Typed by the user into Mac test build
  `1.7.12-lock-test-1`:
  `test я з тобою`, `a` and `x` kept, one trigger tap back to `test z p nj,j.` with the layout
  restored. Not tried: a single-winner word after the opener, a browser, the Windows app by hand
  (0.10.0 was checked by scripted keys in Notepad).
- **Icon optical balance** — S/Э/Є are fine; could optically size-match if desired.
- **Git:** work happens on feature branches merged into `main` via PRs on
  `WhisKeySwitch/Switcher3way` (origin; the old `yaremenko2205/switcher3w` URL redirects there).
  `signing/cert.p12` is git-ignored — keep it that way. Don't commit `Switcher3way.app`.

## Reference docs

- `docs/user-guide.md` (+ `.uk.md`, `.ru.md`) — end-user manual (EN/UK/RU); keep in sync with
  UI/behavior changes — it documents trigger semantics, auto-fix gates, exceptions, pause.
  Also compiled into the app's Help window on every build (`scripts/md2html.py`).
- `NOTES-3WAY.md` — fork rationale, rebuild/DMG commands, detection policy, icon, updates.
- `signing/README.md` — the stable code-signing identity (setup, re-import, backup).
- `openspec/` — OpenSpec capability specs back-filled from the code (`CAPABILITIES.md` is the
  overview; validate with `openspec validate --specs`). Software updates are a first-class
  capability (`specs/software-updates/`) since July 2026 — the updater targets only the fork's
  own releases, hosted on `switcher3way-releases`.

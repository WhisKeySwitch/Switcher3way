import AppKit
import ApplicationServices
import Switcher3wCore
import UserNotifications

@MainActor
// `UNUserNotificationCenterDelegate` is not annotated for the main actor even though the system
// delivers on it, so the conformance needs @preconcurrency — same treatment AppKit's own delegates
// get. Both callbacks below only hop into main-actor state, which is where they already run.
final class AppDelegate: NSObject, NSApplicationDelegate, @preconcurrency UNUserNotificationCenterDelegate {
    private var statusItem: NSStatusItem!
    private let keyboardMonitor = KeyboardMonitor()
    private let textConverter = TextConverter()
    /// A run of consecutive short words that were all held (see `NWayResolver.Outcome.held`) and all
    /// read as the same other language. No single one of them is evidence of anything. Several in a
    /// row are: words only pile up here while nothing in the phrase validates in the layout being
    /// typed in, which is precisely what typing in the wrong layout looks like. Two is enough, and
    /// without this a short message — "як ти?" — would never be fixed at all, because no word in it
    /// is long enough to settle the phrase by itself.
    private var heldLang: String?
    private var heldRun = 0
    /// The language a run of held words settled on, standing in for a phrase lock.
    private var settledLang: String?
    private static let heldRunSettles = 2

    private let phraseTracker = PhraseTracker(
        render: { keys, layoutID in NWay.resolver.render(keys: keys, layoutID: layoutID) },
        isWord: { text, lang in NWay.resolver.isWord(text, lang: lang) })

    private func forgetHeldRun() { heldLang = nil; heldRun = 0; settledLang = nil }

    /// Drop the phrase and everything derived from it. The held run is part of the phrase's state,
    /// so the two must never be reset apart.
    private func resetPhrase() { phraseTracker.reset(); forgetHeldRun() }
    private let settingsController = SettingsWindowController()
    private let onboardingController = OnboardingWindowController()
    private let helpController = HelpWindowController()
#if SWITCHER_APPSTORE
    private let purchaseWindow = PurchaseWindowController()
#endif
#if SWITCHER_TRIAL
    private let licenceWindow = LicenceWindowController()
#endif
    private let perAppLayoutManager = PerAppLayoutManager()
    private var iconRefreshTimer: Timer?
    private var pauseTimer: Timer?         // auto-resume when the timed pause expires (W4)
    private var lastPermissionsOK: Bool?   // to rebuild the menu when permissions state changes
    private var monitoringActive = false
    /// Why monitoring stopped, when it stopped through a fault rather than a user's choice.
    /// Pause and the master toggle are deliberate; these are not, and must not look the same.
    enum MonitoringFault {
        case accessibility, inputMonitoring, bothPermissions, tap
    }
    private var monitoringFault: MonitoringFault?
    /// Consecutive health checks that found the tap dead and could not revive it.
    private var tapFailStrikes = 0
    private static let tapFailStrikesBeforeActing = 2
    /// How often `checkMonitoringHealth` runs; also the baseline its "how late" reading is against.
    private static let healthCheckInterval: TimeInterval = 2.0
    /// `systemUptime` of the previous health check, for the main-thread lag in the "tap found off" line.
    private var lastHealthCheckUptime: TimeInterval?
    /// Consecutive failures to *create* the tap, and whether a retry is already scheduled.
    /// See the failure branch of `startMonitoring`.
    private var tapCreateFailures = 0
    private var tapRetryPending = false
    /// Watches for a permission grant that arrives while no onboarding window is open.
    ///
    /// The checklist polls, but it stops the moment its window closes — and the window itself
    /// says closing loses nothing. So a user who closes it, grants Accessibility in System
    /// Settings and comes back finds an app that never noticed and never starts working, with a
    /// relaunch as the only cure nobody tells them about. This runs only while monitoring is off,
    /// and stops itself the moment it starts.
    private var permissionWatchTimer: Timer?
    private var caretIndicator: CaretIndicator?   // issue #10: caret flag (beta, OFF by default)
    private var secureFieldFocusObserver: NSObjectProtocol?   // invalidates the password-guard cache
    private var deafWatch: (element: AXUIElement, count: Int)?  // typing seen while secure input hides keys
    private var lastDeafNotice = Date.distantPast

    // References to the live labels of the menu status header (updated by icon polling)
    private weak var headerBadgeLabel: NSTextField?
    private weak var headerNameLabel: NSTextField?
    private weak var menuHeaderView: NSView?
    private weak var menuHeaderHintLabel: NSTextField?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NWay.installLogSink()   // the core logs through rslog; wire it before anything evaluates
        ConversionNotifier.onNeverConvert = { [weak self] word in self?.addNeverConvertWord(word) }
        ConversionNotifier.configure(delegate: self)
        setupStatusItem()
        setupSettingsCallbacks()
        setupOnboardingCallbacks()
        syncLoginItem()
        applyEnabledState()   // arms the timer if the persistent pause hasn't expired yet
        runPermissionWizard()

        // Software updates: menu state follows the checker; first background check ~15 s
        // after launch, then daily (gated on the setting inside startSchedule).
#if SWITCHER_APPSTORE
        Purchases.shared.onChange = { [weak self] in
            self?.rebuildMenu()
            self?.updateStatusIcon()
            self?.purchaseWindow.refreshContents()
        }
        Purchases.shared.start()
#elseif SWITCHER_TRIAL
        // The trial build has no updater: an update from the free releases would end the trial.
        Purchases.shared.onChange = { [weak self] in
            self?.rebuildMenu()
            self?.updateStatusIcon()
        }
        Purchases.shared.start()
#else
        UpdateChecker.shared.onStateChange = { [weak self] in self?.rebuildMenu() }
        UpdateChecker.shared.startSchedule()
#endif
    }

    private func setupSettingsCallbacks() {
        settingsController.onAutoSwitchChanged = { [weak self] _ in
            self?.applyEnabledState()   // icon + menu (Pause/Resume) follow the master toggle
        }
        settingsController.onPerAppLayoutChanged = { [weak self] enabled in
            guard let self else { return }
            if enabled {
                self.startPerAppLayout()
            } else {
                self.perAppLayoutManager.stop()
            }
        }
        settingsController.onLanguageChanged = { [weak self] in
            self?.rebuildMenu()
        }
        settingsController.onTriggerChanged = { [weak self] in
            self?.reconfigureTap()
        }
        settingsController.onAutoConvertChanged = { [weak self] _ in
            self?.rebuildMenu()  // sync the menu checkmark
        }
        settingsController.onRemoteDesktopChanged = { [weak self] _ in
            self?.reconfigureTap()  // tap level depends on the mode
            self?.rebuildMenu()
        }
        settingsController.onCaretFlagChanged = { [weak self] _ in
            self?.rebuildMenu()          // sync the menu checkmark
            self?.syncCaretIndicator()   // create/tear down the indicator + update the onUserInput gate
        }
    }

    private func setupOnboardingCallbacks() {
        onboardingController.onAllGranted = { [weak self] in
            guard let self else { return }
            SettingsManager.shared.permissionsWereGranted = true
            if !self.monitoringActive { self.startMonitoring() }
            self.rebuildMenu()   // remove "Check Permissions…" from the menu
        }
        onboardingController.monitoringIsRunning = { [weak self] in self?.monitoringActive ?? false }
        onboardingController.onRequestReset = { [weak self] in
            self?.resetPermissions()
        }
        onboardingController.onRequestRestart = { [weak self] in
            self?.restartApp()
        }
    }

    // MARK: - Pause / master toggle (W4)

    /// Single point for applying "active/not": master toggle AND pause. We don't tear down
    /// the event tap itself (like the former Enable checkbox) — callbacks are gated by effectivelyEnabled.
    private func applyEnabledState() {
        let settings = SettingsManager.shared

        // Auto-resume timer for the timed pause (survives restart too:
        // pausedUntil is persistent, so we arm it on app start as well).
        pauseTimer?.invalidate()
        pauseTimer = nil
        if let until = settings.pausedUntil, until > Date() {
            pauseTimer = Timer.scheduledTimer(withTimeInterval: until.timeIntervalSinceNow + 0.5,
                                              repeats: false) { [weak self] _ in
                Task { @MainActor in
                    SettingsManager.shared.clearPause()
                    rslog("pause: expired — auto-resume")
                    self?.applyEnabledState()
                }
            }
        }

        settingsController.updateAutoSwitchState(settings.autoSwitchEnabled)
        updateStatusIcon()
        rebuildMenu()
    }

    // MARK: - Learn-from-undo (offer to add the word to never-convert)

    /// Last auto-conversion: word (as typed) + time. If the user
    /// immediately undoes it with the manual trigger — we offer to add the word to the exceptions.
    private var lastAutoConverted: (word: String, at: Date)?
    /// The word being decided was ended by an Enter (or a Tab) the hold tap is keeping back
    /// (openspec/changes/archive/2026-12-25-convert-a-word-sent-with-enter; a held Tab takes every Enter path). Set for the length of `handleAutoConvert`.
    private var decidingEnterHeld = false
    /// Last capital correction (`ВІтаю` → `Вітаю`): the word as typed + time. Undone with the
    /// trigger straight away, the word joins `capitalsLeftAlone`.
    private var lastCapitalCorrection: (word: String, at: Date)?
    /// Words whose capital correction the user undid, exactly as typed. Not corrected again this
    /// session. Deliberately not the never-convert list: an entry there would also stop the word
    /// being converted from the wrong layout, which is not what undoing a capital says.
    private var capitalsLeftAlone: Set<String> = []

    private func rememberUndoneCapitalCorrection() {
        guard let last = lastCapitalCorrection, Date().timeIntervalSince(last.at) < 8 else { return }
        lastCapitalCorrection = nil
        capitalsLeftAlone.insert(last.word)
        rslog("caps: undone — not correcting that word again this session")
    }

    /// Anti-nag: we ask about a given word once per session.
    private var offeredExceptionWords: Set<String> = []

    private func offerExceptionAfterUndo() {
        guard let last = lastAutoConverted, Date().timeIntervalSince(last.at) < 8 else { return }
        lastAutoConverted = nil
        let word = last.word
        let key = word.lowercased()
        guard !offeredExceptionWords.contains(key) else { return }
        offeredExceptionWords.insert(key)
        guard !SettingsManager.shared.deniedWordsSet.contains(key) else { return }

        // A notification, not a modal alert: this fires in the middle of typing, right after the
        // app already interrupted the user by rewriting their word. A dialog that steals focus
        // there is the worst place in the app for one.
        ConversionNotifier.offerNeverConvert(word: word)
    }

    /// Appends a word to the never-convert list — the notification action's landing point.
    private func addNeverConvertWord(_ word: String) {
        var list = SettingsManager.shared.deniedWords
        guard !list.contains(where: { $0.caseInsensitiveCompare(word) == .orderedSame }) else { return }
        list.append(word)
        SettingsManager.shared.deniedWords = list
        rslog("learn: added word (len=\(word.count)) to never-convert")
        settingsController.reloadExceptions()
    }

    private func startPerAppLayout() {
        perAppLayoutManager.onLayoutRestored = { [weak self] in
            self?.keyboardMonitor.markConverted()
            self?.textConverter.clearState()
            self?.updateStatusIcon()
        }
        perAppLayoutManager.start()
    }

    // MARK: - Login Item Sync

    /// Syncs the launch-at-login state with the system on start.
    /// If the checkbox is on but the Login Item is lost (reinstall/update) — re-registers it.
    /// If the checkbox is off but the Login Item exists — removes it.
    private func syncLoginItem() {
        let settings = SettingsManager.shared
        let wanted = settings.launchAtLogin
        let status = settings.loginItemStatus

        rslog("Login item sync: wanted=\(wanted) status=\(status.rawValue)")

        if wanted && status != .enabled {
            // Checkbox is on but the Login Item is not active — re-register
            rslog("Re-registering login item...")
            settings.launchAtLogin = true  // setter will call doUpdateLoginItem
        } else if !wanted && status == .enabled {
            // Checkbox is off but the Login Item is active — remove it
            rslog("Unregistering stale login item...")
            settings.launchAtLogin = false
        }
    }

    // MARK: - Permission Wizard

    /// Onboarding checklist (W3) instead of a chain of modal alerts: one window with a live
    /// status of both permissions; closing loses nothing.
    private func runPermissionWizard(interactive: Bool = false) {
        let acc = Permissions.accessibility
        let inp = Permissions.inputMonitoring
        rslog(Permissions.logLine)

        if acc && inp {
            // Remember that permissions were granted
            SettingsManager.shared.permissionsWereGranted = true
            if !monitoringActive { startMonitoring() }
            // A manual check from the menu should give a visible response: window in the "all granted" state.
            // With the monitor still not running, the window needs its notice and Reset button.
            if interactive { onboardingController.show(lostNotice: !monitoringActive) }
            return
        }

        // Something is missing. Keep watching for it to appear, regardless of whether the user
        // leaves the checklist window open.
        startWatchingForPermissions()

        // An install that had its permissions and now reads one as missing. This used to be taken
        // as "macOS reset them after an update": the app ran `tccutil reset` on its own entries
        // at once and showed the checklist. On the first launch after macOS 27.3 (15 December
        // 2026) that turned one false reading, three minutes after boot, into a certain loss, and
        // from 27.3 a new grant costs the user a warning about bypassing system protections and
        // an admin password. Apple says grants survive that update. So: nothing is reset here.
        // The watcher above starts monitoring if the reading changes; the checklist appears only
        // if it has not after a short wait, and the reset is a button on it.
        if SettingsManager.shared.permissionsWereGranted {
            if interactive {
                onboardingController.show(lostNotice: true)
                return
            }
            let readAt = Date()
            logAlways("permissions: read as missing on an install that had them"
                      + " (accessibility=\(acc) inputMonitoring=\(inp)) — waiting"
                      + " \(Int(Self.lostPermissionWait)) s before asking, nothing reset")
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.lostPermissionWait) { [weak self] in
                guard let self else { return }
                if self.monitoringActive || Permissions.allGranted {
                    logAlways("permissions: granted within"
                              + " \(Int(Date().timeIntervalSince(readAt))) s of a missing reading"
                              + " — the first reading was early, nothing was shown or reset")
                    return
                }
                logAlways("permissions: still missing after \(Int(Self.lostPermissionWait)) s"
                          + " (accessibility=\(Permissions.accessibility)"
                          + " inputMonitoring=\(Permissions.inputMonitoring)) — showing the checklist")
                self.onboardingController.show(lostNotice: true)
            }
            return
        }

        // First launch — onboarding checklist
        onboardingController.show()
    }

    /// How long a missing reading is given to correct itself before the checklist is shown. A
    /// judgement, not a measurement: the one observation of an early false reading was cut short
    /// by the reset this replaced. The log lines above are there to measure it.
    private static let lostPermissionWait: TimeInterval = 15

    /// Removes this app's permission entries, so that a stale one (System Settings shows the
    /// switch on, the grant does not count — what a changed code signature leaves behind) can be
    /// granted afresh. Only ever run because the user pressed Reset on the checklist.
    private func resetPermissions() {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.switcher3way.app"
        logAlways("permissions: reset requested by the user — clearing TCC entries for \(bundleID)")

        // Reset what reads as missing, and leave a grant that reads as held alone: the first run
        // of this button cleared an Input Monitoring grant that was fine, because only
        // Accessibility had been switched off. If nothing reads as missing the button was
        // pressed for the tap fault, where the readings are the thing in doubt: reset both.
        // The Store build never asked for Input Monitoring, so there is no entry of its to reset.
        var services: [String] = []
        if !Permissions.accessibility { services.append("Accessibility") }
        if Permissions.asksForInputMonitoring && !CGPreflightListenEventAccess() { services.append("ListenEvent") }
        if services.isEmpty {
            services = Permissions.asksForInputMonitoring ? ["Accessibility", "ListenEvent"] : ["Accessibility"]
        }
        for service in services {
            let reset = Process()
            reset.launchPath = "/usr/bin/tccutil"
            reset.arguments = ["reset", service, bundleID]
            try? reset.run()
            reset.waitUntilExit()
            logAlways("permissions: tccutil reset \(service) exited \(reset.terminationStatus)")
        }
        SettingsManager.shared.permissionsWereGranted = false
        // A fresh process, because this one's answers are now stale: the Input Monitoring
        // preflight is cached per process and went on saying "granted" after the reset, so the
        // checklist showed a tick the user could not act on. It also makes the press visible;
        // the first version did nothing the user could see and was pressed twice.
        logAlways("permissions: relaunching so the checklist reads the reset state")
        restartApp()
    }

    private func restartApp() {
        rslog("Restarting from: \(Bundle.main.bundlePath)")
        AppRelauncher.relaunch()
    }

    // MARK: - Start Monitoring

    /// Failed tap creates, each a scheduled retry apart, before the menu shows a fault.
    private static let tapCreateFailuresBeforeFault = 3

    /// Poll for both grants while monitoring is off. Two cheap calls every two seconds, running
    /// only in the state where the app is doing nothing anyway, and cancelled as soon as it works.
    private func startWatchingForPermissions() {
        guard permissionWatchTimer == nil, !monitoringActive else { return }
        rslog("permissions: watching for a grant (checklist may be closed)")
        permissionWatchTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.monitoringActive else { return }
                guard Permissions.allGranted else { return }
                // A start that failed has its own retry scheduled; do not add another.
                guard !self.tapRetryPending else { return }
                rslog("permissions: granted while running — starting without a relaunch")
                SettingsManager.shared.permissionsWereGranted = true
                self.startMonitoring()
                self.rebuildMenu()
                self.updateStatusIcon()
            }
        }
    }

    private func stopWatchingForPermissions() {
        guard permissionWatchTimer != nil else { return }
        permissionWatchTimer?.invalidate()
        permissionWatchTimer = nil
        rslog("permissions: watcher stopped — monitoring is running")
    }

    /// Secure input held by another application — Chrome keeps it after you leave a focused
    /// password field — makes the event tap deaf everywhere: auto-conversion never sees a word, so
    /// it has no failure to report. Arriving in a text field is the one moment left to say so.
    private func noticeSecureInputOnArrival() {
        guard SettingsManager.shared.effectivelyEnabled, SettingsManager.shared.autoConvert,
              AutoSwitchPolicy.secureInputActive else { return }
        let secure = SecureFieldDetector.verdict()
        guard secure.focusIsTextEntry, SecureFieldDetector.secureInputBlocksOnly(secure) else { return }
        rslog("auto: deaf — \(secure.describe)")
        lastDeafNotice = Date()
        noticeSecureInputElsewhere()
    }

    /// The same failure, caught while it happens: the arrival notice fades after a moment, and a
    /// user who goes on typing a wrong-layout word otherwise sees auto-fix do nothing at all. The
    /// keystrokes never reach the tap, so the focused field's character count is watched instead.
    /// Free while secure input is off — the first guard is all that runs.
    private func checkDeafTyping() {
        guard AutoSwitchPolicy.secureInputActive, SettingsManager.shared.effectivelyEnabled,
              SettingsManager.shared.autoConvert,
              let (element, count) = SecureFieldDetector.focusedCharacterCount() else {
            deafWatch = nil
            return
        }
        defer { deafWatch = (element, count) }
        guard let prev = deafWatch, CFEqual(prev.element, element), prev.count != count,
              Date().timeIntervalSince(lastDeafNotice) >= 20 else { return }
        let secure = SecureFieldDetector.verdict()
        guard secure.focusIsTextEntry, SecureFieldDetector.secureInputBlocksOnly(secure) else { return }
        rslog("auto: deaf — typing seen, keys withheld — \(secure.describe)")
        lastDeafNotice = Date()
        noticeSecureInputElsewhere()
    }

    private func noticeSecureInputElsewhere() {
        let holder = SecureFieldDetector.secureInputHolderNameIfElsewhere()
        caretIndicator?.notice(holder.map(L10n.triggerSecureInputElsewhere) ?? L10n.triggerSecureInputUnknown,
                               overSecureInputElsewhere: true)
    }

    private func startMonitoring() {
        if !keyboardMonitor.start(
            onAltTap: { [weak self] in
                guard let self else { return }
                guard SettingsManager.shared.effectivelyEnabled else { return }
#if SWITCHER_APPSTORE || SWITCHER_TRIAL
                guard Purchases.shared.entitlement.allowsConversion else {
                    rslog("trigger: suppressed — trial over, nothing purchased")
                    return
                }
#endif
                // Manual control invalidates the phrase memory (its conversions/undos
                // aren't tracked, so later corrections would erase the wrong segment).
                self.resetPhrase()
                // The trigger is an explicit user action, which is why it converts words auto
                // declines — but that does not make it safe to read a password field through the
                // clipboard fallback, or to retype its contents. Checked before anything reads text.
                let secure = SecureFieldDetector.verdict()
                guard !secure.isPassword else {
                    rslog("trigger: suppressed — \(secure.describe)")
                    if SecureFieldDetector.secureInputBlocksOnly(secure) { self.noticeSecureInputElsewhere() }
                    return
                }
                if AutoSwitchPolicy.shouldDeferToRemoteClient {
                    // Remote desktop: the office instance converts the text using the real forwarded characters
                    // (Fix #6). Here we change OUR layout — so further input goes in
                    // the correct layout and we don't have to convert each word.
                    LayoutSwitcher.switchToNextInstalled()
                    self.updateStatusIcon()
                    rslog("trigger: local layout switched, conversion handled by controlled instance")
                    return
                }
                let keys = self.keyboardMonitor.currentWordKeys
                let prevKeys = self.keyboardMonitor.prevWordKeys
                let bc = self.keyboardMonitor.boundaryCount
                let mkeys = keys.isEmpty ? prevKeys : keys
                let mtrailing = keys.isEmpty ? bc : 0
                let mcaps = mkeys.contains { $0.caps }
                // N-way manual cycle: iterate over every layout that renders the typed text differently.
                // Explicit user action ⇒ convert even when ambiguous; a repeated
                // trigger (RECONVERT) pages through candidates and cycles back to the original.
                if !mkeys.isEmpty, let plan = NWay.resolver.manualPlan(keys: mkeys, capsLock: mcaps,
                                                          ambiguousLang: SettingsManager.shared.ambiguousLang),
                   let firstTarget = plan.candidates.first?.targetLayoutID {
                    let spaces = String(repeating: " ", count: mtrailing)
                    let steps = plan.candidates.map { (text: $0.converted + spaces, layoutID: $0.targetLayoutID) }
                    // Bookkeeping only if the injection wasn't aborted by concurrent typing.
                    _ = self.textConverter.beginCycle(home: plan.original + spaces, steps: steps,
                                                      eraseCount: mkeys.count + mtrailing,
                                                      previousLayoutID: plan.originalLayoutID) { [weak self] success in
                        guard let self, success else { return }
                        self.keyboardMonitor.markConverted()
                        LayoutSwitcher.switchTo(layoutID: firstTarget)
                        self.updateStatusIcon()
                        self.lastAutoConverted = nil
                        if let first = plan.candidates.first {
                            self.caretIndicator?.conversionApplied(original: plan.original,
                                                                   converted: first.converted)
                        }
                    }
                } else if let target = self.textConverter.convertViaClipboard(wordLength: keys.count,
                                                                              prevWordLength: prevKeys.count,
                                                                              boundaryCount: bc) {
                    // No keystroke buffer (text selected with the mouse): rendering by keycode is
                    // impossible, so the clipboard path maps the selection into each layout and
                    // switches to the chosen candidate (N-way, dictionary winner first).
                    self.keyboardMonitor.markConverted()
                    LayoutSwitcher.switchTo(layoutID: target)
                    self.updateStatusIcon()
                    self.lastAutoConverted = nil
                } else if !mkeys.isEmpty {
                    // There WAS something to convert and neither path could apply it — a window
                    // that rejects synthetic input, a non-editable focus. Until now this was a
                    // silent no-op that reads exactly like the app being broken.
                    rslog("trigger: nothing could be applied")
                    ConversionNotifier.reportRewriteFailure()
                } else {
                    // Nothing buffered at all. The usual cause is a mouse click, which clears the
                    // buffer on purpose so a retype cannot erase text at a cursor that has since
                    // moved — but from the user's side the trigger simply did nothing, five times
                    // in a row, with no way to tell that from a broken app.
                    rslog("trigger: nothing buffered — click or focus change cleared it")
                    self.caretIndicator?.notice(L10n.triggerNothingBuffered)
                }
            },
            onAltReconvert: { [weak self] in
                guard let self else { return }
                guard SettingsManager.shared.effectivelyEnabled else { return }
#if SWITCHER_APPSTORE || SWITCHER_TRIAL
                guard Purchases.shared.entitlement.allowsConversion else {
                    rslog("trigger: suppressed — trial over, nothing purchased")
                    return
                }
#endif
                self.resetPhrase()   // manual control — see onAltTap
                let secure = SecureFieldDetector.verdict()
                guard !secure.isPassword else {
                    rslog("trigger: suppressed — \(secure.describe)")
                    if SecureFieldDetector.secureInputBlocksOnly(secure) { self.noticeSecureInputElsewhere() }
                    return
                }
                if AutoSwitchPolicy.shouldDeferToRemoteClient {
                    LayoutSwitcher.switchToNextInstalled()
                    self.updateStatusIcon()
                    rslog("trigger: local layout switched, conversion handled by controlled instance")
                    return
                }
                // Buffer cycle: next candidate, or a return to the original text AND the exact
                // layout active before conversion (3-way undo fix). Selection — via the clipboard.
                // The layout switch runs in the completion — only if the retype wasn't aborted
                // by concurrent typing.
                let cycled = self.textConverter.cycleStep { [weak self] layoutID, restored in
                    guard let self else { return }
                    self.keyboardMonitor.markConverted()
                    LayoutSwitcher.switchTo(layoutID: layoutID)
                    self.updateStatusIcon()
                    if restored {
                        self.rememberUndoneCapitalCorrection()
                        self.offerExceptionAfterUndo()   // no chip: this step UNDOES a conversion
                    } else if let step = self.textConverter.currentCycleText {
                        self.caretIndicator?.conversionApplied(original: step.home,
                                                               converted: step.shown)
                    }
                }
                if cycled {
                    // Scheduled (or aborted inside) — never fall through to the clipboard path.
                } else if let step = self.textConverter.reconvert() {
                    self.keyboardMonitor.markConverted()
                    LayoutSwitcher.switchTo(layoutID: step.layoutID)
                    self.updateStatusIcon()
                    if step.restored { self.rememberUndoneCapitalCorrection(); self.offerExceptionAfterUndo() }
                }
            }
        ) {
            // The tap could not be created although the permission checks pass. Measured on
            // macOS 27.3, 15 December 2026: after Input Monitoring was reset under a running
            // process, `CGPreflightListenEventAccess()` went on answering true (it is cached per
            // process) and every create failed.
            //
            // One retry at a time, backing off. This used to schedule a retry on every failure
            // while the permission watcher, seeing "granted" and "not running", called in again
            // every two seconds, and each of those calls scheduled its own retry: 852 failed
            // creates in one minute and a 2.6 MB log, on the first machine to reach this state.
            // A call that arrives while a retry is waiting is not another attempt to count.
            guard !tapRetryPending else { return }
            tapCreateFailures += 1
            if tapCreateFailures == Self.tapCreateFailuresBeforeFault {
                logAlways("monitoring: the event tap cannot be created although the permissions"
                          + " read as granted (accessibility=\(Permissions.accessibility)"
                          + " listenEvent=\(CGPreflightListenEventAccess())) — shown as a fault")
                monitoringFault = .tap
                rebuildMenu()
                updateStatusIcon()
            }
            tapRetryPending = true
            let delay = min(5.0 * pow(2.0, Double(min(tapCreateFailures - 1, 4))), 60.0)
            rslog("Event tap failed (attempt \(tapCreateFailures)) - will retry in \(Int(delay))s")
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.tapRetryPending = false
                if !self.monitoringActive { self.startMonitoring() }
            }
            return
        }

        monitoringActive = true
        monitoringFault = nil
        tapFailStrikes = 0
        tapCreateFailures = 0
        stopWatchingForPermissions()
        keyboardMonitor.onWordBoundary = { [weak self] in
            self?.handleAutoConvert()
        }
        // Synchronous abort signal for the retype engine: any real keydown/click while an
        // injection is in flight stops it before it can erase the user's fresh characters.
        keyboardMonitor.onRealUserEvent = { [textConverter] in textConverter.noteRealUserEvent() }
        textConverter.keyHoldProvider = { [keyboardMonitor] in keyboardMonitor.keyHold }
        // Phrase memory (phrase-aware-ambiguity): resets with the word buffer, tracks multi-space
        // runs. Async main hop like onWordBoundary — order among these dispatches follows event
        // order; races against retype completions are caught by the tracker's generation guard.
        keyboardMonitor.onPhraseReset = { [weak self] in
            DispatchQueue.main.async {
                self?.resetPhrase()
                // Same events that reset the word buffer (Enter/Tab/arrows/click/Esc) are the ones
                // that move focus between fields — a tab from a username box to the password beside
                // it must never be answered from the cache.
                SecureFieldDetector.invalidate()
            }
        }
        // App switches likewise change what has focus.
        secureFieldFocusObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { SecureFieldDetector.invalidate() }
            // After the switch has settled: an app that does release secure input when it loses
            // focus does so after we hear about the activation.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                MainActor.assumeIsolated { self?.noticeSecureInputOnArrival() }
            }
        }
        keyboardMonitor.onExtraSpace = { [weak self] in
            DispatchQueue.main.async { self?.phraseTracker.noteExtraSpace() }
        }
        keyboardMonitor.onUserInput = { [weak self] in self?.caretIndicator?.userTyped() }  // issue #10
        updateStatusIcon()        // first set the menu bar flag while the indicator isn't there yet
        syncCaretIndicator()      // then create the indicator — without a false startup "pop"
        // Safety net for issue #9: the system notification about a layout change is unreliable
        // (especially over remote desktop — on that machine it often doesn't arrive), so
        // the flag "gets stuck". A constant light poll keeps the icon in sync with the system.
        // The same poll is where the app checks that it still works at all — permissions still
        // held, event tap still enabled (notice-revoked-permissions). One timer, one place where
        // "is this app actually working" is decided; two would eventually disagree.
        iconRefreshTimer?.invalidate()
        lastHealthCheckUptime = nil   // a new timer: no previous check to measure lag against
        iconRefreshTimer = Timer.scheduledTimer(withTimeInterval: Self.healthCheckInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateStatusIcon()
                self?.checkMonitoringHealth()
                self?.checkDeafTyping()
            }
        }
        rslog("Monitoring started successfully")
        // After this turn of the run loop, so launch is not held up by it.
        DispatchQueue.main.async { NWay.warmUpDictionaries() }
        MainStallWatch.shared.start()

        if SettingsManager.shared.perAppLayout {
            startPerAppLayout()
        }

        // Offer auto-fix on first launch (once). Launch-at-login is now
        // offered by a switch in the onboarding window (W3), there's no separate alert anymore.
        offerAutoConvertIfNeeded()
    }

    /// The circumstances in which the health check found the main tap disabled
    /// (log-why-the-tap-was-off). Five episodes in the log said only that it was off; this line
    /// is there so the next one says what was going on. It names no cause and holds no typed text.
    private func tapFoundOffLine(now: TimeInterval, previousCheck: TimeInterval?) -> String {
        let secureOn = AutoSwitchPolicy.secureInputActive   // IsSecureEventInputEnabled()
        let secure = "secureInput=\(secureOn)" + (secureOn ? " " + Self.secureInputHolder() : "")
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none"
        let lastKey = keyboardMonitor.lastKeyDownUptime
            .map { String(format: "%.1fs ago", now - $0) } ?? "never"
        let timer = previousCheck.map {
            String(format: "%.2fs since last check (+%.2fs late)",
                   now - $0, max(0, now - $0 - Self.healthCheckInterval))
        } ?? "first check"
        let hold = keyboardMonitor.keyHold.map { $0.isTapEnabled ? "on" : "off" } ?? "none"
        return "health: tap found off — \(secure) front=\(front) lastKey=\(lastKey) timer=\(timer) hold=\(hold)"
    }

    /// The process holding secure event input, as the session dictionary reports it. The key is
    /// undocumented; measured on macOS 27.3 it names the responsible application (a program run
    /// from VS Code's terminal was reported as VS Code). "pid=unknown" when it is absent.
    private static func secureInputHolder() -> String {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        guard let pid = (session?["kCGSSessionSecureInputPID"] as? NSNumber)?.int32Value else {
            return "pid=unknown"
        }
        let bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
        return "pid=\(pid)" + (bundle.map { " (\($0))" } ?? "")
    }

    /// Confirms the app can still do its job, rather than assuming the launch-time answer holds.
    ///
    /// Permissions are continuing preconditions: macOS withdraws Accessibility and Input
    /// Monitoring on its own (a changed signature is enough), and users turn them off while
    /// debugging something else. Both happened here. Until this existed, `monitoringActive`
    /// stayed true, the tap was dead, and the app reported itself as working — which in an app
    /// whose successful state is invisible is indistinguishable from having nothing to do.
    ///
    /// Three synchronous calls, no locks, no conversion state: it cannot delay a conversion. Only
    /// when the tap is found off does it take `KeyHold`'s lock, for one read, to log the state.
    private func checkMonitoringHealth() {
        let now = ProcessInfo.processInfo.systemUptime
        let previousCheck = lastHealthCheckUptime
        lastHealthCheckUptime = now
        let acc = Permissions.accessibility
        let inp = Permissions.inputMonitoring
        let ok = acc && inp

        if ok != lastPermissionsOK {
            lastPermissionsOK = ok
            rebuildMenu()
        }

        // Nothing to verify while monitoring isn't supposed to be running: the grant watcher
        // owns that state.
        guard monitoringActive else { return }

        if !ok {
            let missing: MonitoringFault = !acc && !inp ? .bothPermissions : (!acc ? .accessibility : .inputMonitoring)
            logAlways("health: permission revoked while running (accessibility=\(acc) inputMonitoring=\(inp)) — monitoring stopped")
            stopMonitoring(fault: missing)
            return
        }

        // Permissions held — but a tap the system disabled delivers no events, so the
        // in-callback re-enable can never fire for it.
        guard !keyboardMonitor.isTapEnabled else { tapFailStrikes = 0; return }

        // Before the re-enable, so it describes the state the tap was found in. Readings only.
        logAlways(tapFoundOffLine(now: now, previousCheck: previousCheck))

        if keyboardMonitor.reenableTap() {
            // Routine and recoverable. Logged, not announced: an app that reports every
            // transient hiccup teaches its user to ignore the reports that matter.
            tapFailStrikes = 0
            rslog("health: event tap was disabled — re-enabled, monitoring continues")
            return
        }

        // Two consecutive failing checks before acting. One reading cannot distinguish a dead
        // tap from a reading that raced the enable, and the two call for opposite responses:
        // tearing down a working tap is a self-inflicted outage, and a fault the user can see
        // is worth two more seconds of certainty. Costs ~2 s of an outage that has already
        // happened; buys a fault state that cannot fire on a momentary false reading.
        tapFailStrikes += 1
        guard tapFailStrikes >= Self.tapFailStrikesBeforeActing else {
            rslog("health: event tap re-enable failed (strike \(tapFailStrikes)) — rechecking before acting")
            return
        }

        logAlways("health: event tap disabled and could not be re-enabled after \(tapFailStrikes) checks — monitoring stopped")
        tapFailStrikes = 0
        stopMonitoring(fault: .tap)
    }

    /// Leaves the app in the state it uses when permissions were never granted — including the
    /// watcher — so that recovery runs through a path that is exercised on every first launch,
    /// instead of one that only runs in a rare case and therefore only fails in a rare case.
    private func stopMonitoring(fault: MonitoringFault) {
        monitoringActive = false
        monitoringFault = fault
        keyboardMonitor.stop()
        startWatchingForPermissions()
        rebuildMenu()
        updateStatusIcon()
    }

    /// How long a word's decision took, for `convert-a-word-sent-with-enter` task 1.1: an Enter held
    /// until the decision would wait this long. `total` runs from the key that ended the word to the
    /// end of the dictionary evaluation; `queued` is the main-thread wait before the auto path began.
    /// Times only, no text.
    private func logDecisionTiming(boundaryAt: UInt64, startedAt: UInt64, passwordNs: UInt64, dictionaryNs: UInt64) {
        let now = DispatchTime.now().uptimeNanoseconds
        func ms(_ ns: UInt64) -> String { String(format: "%.1f", Double(ns) / 1_000_000) }
        let queued = boundaryAt > 0 && boundaryAt <= startedAt ? startedAt - boundaryAt : 0
        let total = boundaryAt > 0 && boundaryAt <= now ? now - boundaryAt : now &- startedAt
        rslog("auto: decided in \(ms(total)) ms (queued \(ms(queued)), password \(ms(passwordNs)), dictionary \(ms(dictionaryNs)))")
    }

    /// Auto-conversion at the word boundary: detect the wrong layout → convert + switch.
    /// Precision-first: on any uncertainty we do nothing. We don't touch the manual trigger.
    private func handleAutoConvert() {
        MainStallWatch.shared.mark("deciding a word")
        let startedAt = DispatchTime.now().uptimeNanoseconds
        // Taken first, before any guard can return: a held Enter is released on every path out of
        // here. A rewrite started below has already joined the hold by then, so the Enter still
        // goes after it.
        let enterHeld = keyboardMonitor.takeHeldEnter()
        decidingEnterHeld = enterHeld
        defer {
            if enterHeld {
                decidingEnterHeld = false
                keyboardMonitor.keyHold?.releaseHeldEnter()
            }
        }
        rslog("auto: fired" + (enterHeld ? (keyboardMonitor.prevWordHeldKeyIsTab ? " (Tab held)" : " (Enter held)") : ""))
        guard SettingsManager.shared.effectivelyEnabled else { rslog("auto: bail master-off"); return }
#if SWITCHER_APPSTORE || SWITCHER_TRIAL
        guard Purchases.shared.entitlement.allowsConversion else {
            rslog("auto: bail — trial over, nothing purchased")
            return
        }
#endif
        guard SettingsManager.shared.autoConvert else { rslog("auto: bail flag-off"); return }
        // Contexts where words go unevaluated make the phrase memory incomplete —
        // reset it so a later correction can't be computed over a gap.
        //
        // The guard verdict is logged on EVERY word, not only when it fires: "no suppression" and
        // "guard broken" are otherwise the same log, which is how the equivalent Windows guard went
        // four releases without firing once.
        let passwordFrom = DispatchTime.now().uptimeNanoseconds
        let secure = SecureFieldDetector.verdict()
        let passwordNs = DispatchTime.now().uptimeNanoseconds &- passwordFrom
        rslog("  secure: \(secure.describe)")
        guard !secure.isPassword else {
            resetPhrase()
            rslog("auto: bail — password field")
            return
        }
        let frontID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        // Remote desktop: do NOT bail immediately — run the detector over our own (clean) buffer, and on
        // "wrong layout" switch OUR layout (the instance on the other side does the conversion).
        let deferToRemote = SettingsManager.shared.remoteDesktopMode && AutoSwitchPolicy.isRemoteDesktopClient(frontID)
        if AutoSwitchPolicy.isDeniedApp(frontID) { resetPhrase(); rslog("auto: bail denied-app \(frontID ?? "?")"); return }
        if let captured = keyboardMonitor.prevWordBundleID, captured != frontID {
            resetPhrase()
            rslog("auto: bail focus-changed"); return  // focus moved away between the space and now
        }

        let keys = keyboardMonitor.prevWordKeys
        let bc = keyboardMonitor.boundaryCount
        guard !keys.isEmpty else { resetPhrase(); rslog("auto: bail empty-keys"); return }  // cursor moved away — unsafe
        let capsLock = keys.contains { $0.caps }

        // --- Text forwarded over remote desktop (all symbols are char): N-way is inapplicable,
        // since every layout would yield the same character. We keep the former 2-way path by SCRIPT
        // (RU↔EN), where the direction is decided by KeyMapping.convert, not the office layout. ---
        if keys.allSatisfy({ $0.char != nil }) {
            resetPhrase()   // phrase tracking is local-input only
            guard let pair = DynamicKeyMapping.convertKeys(keys) else { rslog("auto: bail convertKeys-nil"); return }
            if AutoSwitchPolicy.isDeniedWord(pair.original, pair.converted) { rslog("auto: bail denied-word"); return }
            let typedIsCyrillic = pair.original.unicodeScalars.contains { $0.value >= 0x0400 && $0.value <= 0x04FF }
            let verdict = LayoutDetector.decide(typed: pair.original, converted: pair.converted,
                                                currentLang: typedIsCyrillic ? "ru" : "en",
                                                otherLang: typedIsCyrillic ? "en" : "ru",
                                                capsLock: capsLock)
            guard verdict == .switchToConverted else { return }
            // Remote desktop: the instance on the other side does the conversion, here only our own layout.
            LayoutSwitcher.switchToNextInstalled()
            updateStatusIcon()
            rslog("auto: remote — local layout switched")
            return
        }

        // --- Local input: N-way detection across all installed layouts (EN/UK/RU/…). ---
        // Ambiguity (valid in several other languages, the uk/ru shared vocabulary) is resolved
        // by the phrase lock, then the preference setting; "off" keeps the old precision-first keep.
        let gen = phraseTracker.generation
        var decision: NWayResolver.Decision?
        var wordKind = PhraseTracker.WordKind.neutral
        // How an unconverted word is remembered. A word already valid in the layout it was typed in
        // settles what language this phrase is — nothing else the app sees is stronger — and filing
        // it as neutral, as this used to, threw that away and left short words undecidable.
        var keepKind = PhraseTracker.WordKind.neutral
        // A capital correction: a decision whose target is the layout already active. It takes the
        // ordinary rewrite below, with every protection that has, and moves no layout.
        var capitalOnly = false
        // The phrase's language goes in, because words too short to decide alone are decided by it.
        let dictionaryFrom = DispatchTime.now().uptimeNanoseconds
        let outcome = NWay.resolver.evaluate(keys: keys, capsLock: capsLock,
                                             phraseLang: phraseTracker.guardLang ?? settledLang)
        logDecisionTiming(boundaryAt: keyboardMonitor.wordBoundaryAt, startedAt: startedAt,
                          passwordNs: passwordNs,
                          dictionaryNs: DispatchTime.now().uptimeNanoseconds &- dictionaryFrom)
        switch outcome {
        case .keep(let reason):
            forgetHeldRun()
            // Say why. Leaving a word alone is this app's most common decision and its least visible
            // one: nothing moves on screen either way, so without the reason a guard that is working
            // and a guard that never ran leave identical evidence.
            rslog("auto: keep — \(Self.explain(reason))")
            // What the kept word means for the phrase, decided in the core (`keptKind`): a real word
            // long enough to mean something locks it ("10", "e", "wt" used to, and then the real words
            // after them were refused for disagreeing), a word of no language is unrecognised, and
            // since ukrainian-on-the-russian-layout a word real in Ukrainian and Russian alike is
            // evidence for neither (`мены`/`мені` is a sibling pair, `ноутбук` is shared).
            if let lang = currentLanguageCode(), let shown = NWay.resolver.renderCurrent(keys: keys) {
                keepKind = NWay.resolver.keptKind(keys: keys, reason: reason, shown: shown, typedLang: lang)
            }
            // Two capitals at the start of a word in the right layout (`ВІтаю`). Optional, off by
            // default (openspec/changes/correct-two-initial-capitals). Asked only where the resolver
            // has just said "a real word of this language": that is the evidence the rule needs.
            if SettingsManager.shared.fixTwoCapitals, !deferToRemote,
               let shown = NWay.resolver.renderCurrent(keys: keys), let lang = currentLanguageCode() {
                switch CapitalCorrection.decide(typed: shown, isWordOfCurrentLanguage: reason == .validInCurrent,
                                                capsLock: capsLock) {
                case .notApplicable:
                    break
                case .keep(let why):
                    rslog("caps: kept — \(Self.explain(why))")
                case .correct(let repaired):
                    if capitalsLeftAlone.contains(shown) {
                        rslog("caps: kept — the user undid this correction earlier")
                    } else {
                        decision = NWayResolver.Decision(targetLayoutID: LayoutSwitcher.currentLayoutID(),
                                                         lang: lang, original: shown, converted: repaired)
                        wordKind = keepKind
                        capitalOnly = true
                    }
                }
            }
            // Not a word where it was typed (single letters land here too) is filed as unrecognised by
            // `keptKind` above: left alone now, but a phrase correction that spans it converts it with
            // its neighbours instead of stranding it.
        case .held(let original, let winners):
            // Reads as another language, but it is two or three letters long, so that reading is
            // worth very little. Leave the screen alone and remember the keystrokes as defaulted to
            // the current language: if a later word settles the phrase the other way, the correction
            // machinery converts this word along with it, and if none does, nothing was disturbed.
            handleHeldWord(keys: keys, original: original, winners: winners, spacesAfter: bc, gen: gen)
            return
        case .convert(let d):
            forgetHeldRun()
            decision = d
            wordKind = .locked(lang: d.lang)
        case .rescued(let d):
            forgetHeldRun()
            // No dictionary vouches for this word — only its shape does. Convert, but file it as
            // rescued rather than locked: evidence this weak must not settle what language the
            // phrase is in, and must stay retro-correctable if the phrase proves otherwise. Only
            // toward a real word, though: filed as defaulted, a rescued name was turned back into
            // keyboard mash by the next phrase correction.
            decision = d
            wordKind = .rescued(lang: d.lang)
            rslog("auto: rescue → \(d.lang) — no dictionary knows it, but only \(d.lang) fits its shape")
        case .ambiguous(let original, let winners):
            forgetHeldRun()
            // The lock decides only when it is one of the candidates. Locked to English and the word
            // is uk/ru, the lock knows nothing about which; the preference does (печально, 2026-09).
            let lock = phraseTracker.lockedLang
            if let (w, byLock) = NWayResolver.resolveAmbiguity(
                    winners: winners, lockedLang: lock,
                    preference: SettingsManager.shared.ambiguousLang) {
                decision = NWayResolver.Decision(targetLayoutID: w.layoutID, lang: w.lang,
                                                 original: original, converted: w.converted)
                wordKind = .defaulted(lang: w.lang)
                let how = byLock ? "phrase lock"
                    : (lock.map { "preference; lock \($0) not a candidate" } ?? "preference")
                rslog("auto: ambiguous → \(w.lang) (\(how))")
            } else {
                // Valid in several languages with nothing to choose between them. Left alone, and
                // said out loud: this is a decision like any other, and an unlogged decision is
                // indistinguishable from the detection never having run.
                rslog("auto: keep — valid in \(winners.map(\.lang).sorted().joined(separator: "/")),"
                      + " nothing to choose between them")
            }
        }

        // Remembers an unconverted word so phrase corrections can reproduce the segment verbatim.
        func recordAsNeutral() {
            if let shown = NWay.resolver.renderCurrent(keys: keys) {
                phraseTracker.record(keys: keys, shownText: shown, spacesAfter: bc, kind: keepKind)
            } else {
                resetPhrase()   // can't account for the on-screen text exactly
            }
        }

        guard let decision else {
            recordAsNeutral()
            followSiblingPairs(gen: gen)
            return
        }
        if AutoSwitchPolicy.isDeniedWord(decision.original, decision.converted) {
            recordAsNeutral()
            rslog("auto: bail denied-word")
            return
        }

        if deferToRemote {
            // Remote desktop (controller): the instance on the other side converts the text, here — our own layout.
            resetPhrase()   // phrase tracking is local-input only
            LayoutSwitcher.switchTo(layoutID: decision.targetLayoutID)
            updateStatusIcon()
            rslog("auto: local layout switched, conversion handled by controlled instance")
            return
        }

        // Phrase correction: a word valid in exactly one language re-converts the phrase's
        // earlier ambiguity-defaulted words of OTHER languages together with itself — one
        // replacement, one layout switch, one ⌥-undo for the whole segment.
        var correction: PhraseTracker.Correction?
        var heldCarried = false
        // A capital correction is not news about the phrase's language: a kept word never starts
        // a phrase correction, and neither does this one.
        if !capitalOnly, case .locked(let lang) = wordKind {
            // Against a lock to another language there is no correction, but the lone letters
            // straight before this word still follow it. This word is evidence for `lang` itself, so
            // the sibling pairs before it that read as `lang` go with it (`currentLocks`).
            correction = phraseTracker.correction(toLang: lang, layoutID: decision.targetLayoutID,
                                                  currentLocks: true)
                ?? phraseTracker.loneLetterCorrection(toLang: lang, layoutID: decision.targetLayoutID)
        } else if !capitalOnly, case .defaulted(let lang) = wordKind {
            // A word converted on the preference or the lock takes the held words before it that
            // read as the same language; without this `бути з тобою` came out as `,enb p тобою`.
            // Against a lock to another language no held word is taken, only the lone letters
            // straight before this word (`test z p nj,j.`).
            correction = phraseTracker.heldCorrection(toLang: lang, layoutID: decision.targetLayoutID)
                ?? phraseTracker.loneLetterCorrection(toLang: lang, layoutID: decision.targetLayoutID)
            heldCarried = correction != nil
        }

        // The same text in a sibling language (a Russian word typed on the Ukrainian layout): there
        // is nothing to erase or retype, only a layout to move — so the rewrite, the dangerous code,
        // is not run at all. The word buffer is left as it is: nothing on screen changed, and an
        // ⌥ tap afterwards still cycles the word through the other layouts. A pending phrase
        // correction does change earlier words' text, so that case takes the retype path below.
        if decision.isLayoutOnly, correction == nil {
            LayoutSwitcher.switchTo(layoutID: decision.targetLayoutID)
            updateStatusIcon()
            lastAutoConverted = (decision.original, Date())
            rslog("auto: layout only → \(decision.targetLayoutID) — same text in \(decision.lang)")
            caretIndicator?.conversionApplied(original: decision.original, converted: decision.converted,
                                              undoable: !enterHeld)
            phraseTracker.record(keys: keys, shownText: decision.converted, spacesAfter: bc,
                                 kind: wordKind, ifGeneration: gen)
            return
        }

        // Single-step cycle: record the layout BEFORE switching, so ⌥-undo restores
        // exactly it (and not "the opposite of the pair" — the former 3-way undo bug).
        let prevLayout = LayoutSwitcher.currentLayoutID()
        let spaces = String(repeating: " ", count: bc)
        let home: String
        let insert: String
        if let correction {
            home = correction.oldSegment + decision.original + spaces
            insert = correction.newSegment + decision.converted + spaces
            rslog("auto: convert \(keys.count) keys (+\(bc) sp) → \(decision.targetLayoutID)"
                  + (heldCarried ? " + held words" : " + phrase correction")
                  + " (\(correction.correctedWords.count) word(s), erase \(home.count))")
        } else {
            home = decision.original + spaces
            insert = decision.converted + spaces
            // A count, never the word: this log must not be able to reconstruct what was typed.
            rslog(capitalOnly ? "caps: correcting the second capital (\(keys.count) keys, +\(bc) sp)"
                              : "auto: convert \(keys.count) keys (+\(bc) sp) → \(decision.targetLayoutID)")
        }

        // The cycle continues through the REMAINING layouts, not just back to the original.
        // Seeding one step meant that after an auto-fix the trigger could only toggle between the
        // converted text and what you typed: for "dblyj" → "видно" (uk), Russian was unreachable,
        // even though uk and ru are both real candidates. A phrase correction keeps the single
        // step — its `home` is a whole segment, and the other layouts' renderings of that segment
        // are not what these candidates describe.
        var steps = [(text: insert, layoutID: decision.targetLayoutID)]
        // A capital correction has one step: the trigger puts the word back as typed. Offering
        // the other layouts' renderings of a word that is in the right layout would be noise.
        // After an Enter there is nothing to cycle: the text may have been sent.
        if correction == nil, !capitalOnly, !enterHeld,
           let plan = NWay.resolver.manualPlan(keys: keys, capsLock: capsLock,
                                               ambiguousLang: SettingsManager.shared.ambiguousLang) {
            steps += plan.candidates
                .filter { $0.targetLayoutID != decision.targetLayoutID }
                .map { (text: $0.converted + spaces, layoutID: $0.targetLayoutID) }
            rslog("auto: cycle seeded with \(steps.count) step(s): " +
                  steps.map { $0.layoutID.components(separatedBy: ".").last ?? "?" }.joined(separator: "→"))
        }
        let kind = wordKind
        guard enterAllowsRewrite() else { resetPhrase(); return }
        // Layout switch + bookkeeping only after the replacement really happened: if the user
        // kept typing, the injection aborts and both the text and the layout must stay theirs.
        _ = textConverter.beginCycle(home: home, steps: steps,
                                     eraseCount: home.count, previousLayoutID: prevLayout) { [weak self] success in
            guard let self else { return }
            guard success else {
                // Aborted mid-injection: the erased tail was put back, but a keystroke may have
                // interleaved — the exact on-screen segment is no longer certain. Precision-first.
                self.resetPhrase()
                return
            }
            // Each step is timed: a main thread busy here for long enough gets the main tap
            // disabled by macOS (convert-a-word-sent-with-enter task 4.2). Diagnostics only.
            var timer = StepTimer(label: enterHeld ? "after a held-key conversion" : "after a conversion")
            self.keyboardMonitor.markConverted()
            timer.run("layout switch") { LayoutSwitcher.switchTo(layoutID: decision.targetLayoutID) }
            timer.run("status icon") { self.updateStatusIcon() }
            defer { timer.finish() }
            if enterHeld {
                // No undo after an Enter: the trigger must not erase a message that has gone, and
                // what it would learn from an undo cannot happen.
                self.lastAutoConverted = nil
                self.lastCapitalCorrection = nil
                let key = keyboardMonitor.prevWordHeldKeyIsTab ? "Tab" : "Enter"
                rslog(capitalOnly ? "caps: corrected (\(key) held, no undo)" : "auto: converted before the \(key) (no undo)")
            } else if capitalOnly {
                self.lastCapitalCorrection = (decision.original, Date())
                self.lastAutoConverted = nil   // an undo now is about this word, not an earlier conversion
                rslog("caps: corrected")
            } else {
                self.lastAutoConverted = (decision.original, Date())
                self.lastCapitalCorrection = nil
            }
            // Show what changed. Without this a successful fix is invisible: the text simply
            // becomes different under the user, with no hint that the app did it or how to undo.
            timer.run("chip") {
                self.caretIndicator?.conversionApplied(original: decision.original,
                                                       converted: decision.converted,
                                                       undoable: !enterHeld)
            }
            timer.run("phrase") {
                if let correction { self.phraseTracker.confirm(correction, ifGeneration: gen) }
                self.phraseTracker.record(keys: keys, shownText: decision.converted,
                                          spacesAfter: bc, kind: kind, ifGeneration: gen)
            }
        }
    }

    /// A rewrite of a word whose Enter is held may go ahead only while the Enter is still held: if
    /// its limit has already delivered it, the line break is in the document after the word, and
    /// erasing the word's length would erase the line break instead. True for a word ended by a
    /// space. Claiming also stops the Enter's limit from delivering it into the rewrite.
    private func enterAllowsRewrite() -> Bool {
        guard decidingEnterHeld else { return true }
        if keyboardMonitor.keyHold?.claimHeldEnter() == true { return true }
        logAlways(keyboardMonitor.prevWordHeldKeyIsTab
                  ? "tab: the Tab went before the decision (limit passed) — word left as typed"
                  : "enter: the Enter went before the decision (limit passed) — word left as typed")
        return false
    }

    private static func explain(_ reason: CapitalCorrection.KeepReason) -> String {
        switch reason {
        case .tooShort:       return "shorter than \(SoftGates.shiftSlipFloor) letters, an abbreviation's shape"
        case .capsLock:       return "Caps Lock is on"
        case .notAWord:       return "not a word of this layout's language"
        case .writtenThisWay: return "a word correctly written with two capitals"
        }
    }

    /// Plain-language reason for a word being left alone, for the debug log.
    private static func explain(_ reason: NWayResolver.KeepReason) -> String {
        switch reason {
        case .validInCurrent:    return "already a word in this layout's language"
        case .notAWordAnywhere:  return "not a word in any installed language"
        case .noCurrentLanguage: return "current layout has no usable language"
        case .looksLikeATypo:    return "reads as another language, but this one has a word one key "
                                      + "away — treating it as a typo"
        case .phraseDisagrees:   return "too short to decide, and the phrase reads as another language"
        case .dictionaryUntrusted:
            return "the dictionary that matched failed its self-check just now — not acting on it"
        case .sameTextUncorroborated:
            return "spelled the same in the other language, but the phrase does not read as it — "
                 + "leaving the layout alone"
        case .claimedByTransliteratingLayout:
            return "a word on a phonetic layout Auto-fix does not convert into — not handing it to "
                 + "another language either"
        }
    }

    /// The 2-letter language of the layout being typed in, or nil if it cannot be determined.
    private func currentLanguageCode() -> String? {
        let id = LayoutSwitcher.currentLayoutID()
        return SystemLayoutCatalog().installedLayouts().first { $0.id == id }
            .map { String($0.lang.prefix(2)) }
    }

    /// A word too short to decide on its own. Record it unconverted but retro-correctable, then count
    /// the run: enough short words agreeing on the same language is evidence in a way that no single
    /// one of them is, and it is the only thing that can rescue a message where every word is short.
    private func handleHeldWord(keys: [TypedKey], original: String,
                                winners: [NWayResolver.Winner], spacesAfter: Int, gen: Int) {
        guard let currentLang = currentLanguageCode() else { resetPhrase(); return }
        rslog("auto: held — \(original) reads as "
              + winners.map { "\($0.converted) [\($0.lang)]" }.joined(separator: "/")
              + " — too short to act on, waiting for the phrase")
        phraseTracker.record(keys: keys, shownText: original, spacesAfter: spacesAfter,
                             kind: .defaulted(lang: currentLang), ifGeneration: gen,
                             heldReads: Set(winners.map(\.lang)))

        // Only an unambiguous reading counts: a word that could be two languages says nothing about
        // which one this phrase is in.
        let only = winners.count == 1 ? winners[0] : nil
        if let only, only.lang == heldLang {
            heldRun += 1
        } else {
            heldLang = only?.lang
            heldRun = only == nil ? 0 : 1
        }
        guard let only else { return }
        // A held word with no vowel at all in the language it landed in — "щт", "тщ", "Рш" — is
        // keyboard noise there, and that would let one-word chat messages ("on", "no", "Hi") settle
        // without the second held word the run waits for: 46 were held in a twelve-day log and 5
        // runs ever settled. Measured first, against a fixture of legitimate vowel-less abbreviations
        // (хз, смс, msg, pwd…), and it did not reach zero false conversions — so the switch behind
        // `heldWordSettlesAlone` is off and this branch does not run. See the constant's comment.
        if NWayResolver.heldWordSettlesAlone(original: original, winners: winners,
                                             typedLang: currentLang,
                                             typedVowels: SystemDictionary().vowels(currentLang)) {
            rslog("auto: held word has no vowel in \(currentLang), settling → \(only.lang)")
            settleHeldRun(toLang: only.lang, layoutID: only.layoutID, gen: gen)
            return
        }
        guard heldRun >= Self.heldRunSettles else { return }
        settleHeldRun(toLang: only.lang, layoutID: only.layoutID, gen: gen)
    }

    /// Enough held words have agreed on the same language to act on them together: convert the whole
    /// held run in one replacement and treat the phrase as settled, so the words after it convert
    /// directly instead of piling up too.
    private func settleHeldRun(toLang lang: String, layoutID: String, gen: Int) {
        guard let correction = phraseTracker.correction(toLang: lang, layoutID: layoutID) else { return }
        guard enterAllowsRewrite() else { resetPhrase(); return }
        let enterHeld = decidingEnterHeld
        let prevLayout = LayoutSwitcher.currentLayoutID()
        rslog("auto: \(heldRun) short words agree → \(lang), converting the run "
              + "(\(correction.correctedWords.count) word(s), erase \(correction.oldSegment.count))")
        heldLang = nil
        heldRun = 0
        _ = textConverter.beginCycle(home: correction.oldSegment,
                                     steps: [(text: correction.newSegment, layoutID: layoutID)],
                                     eraseCount: correction.oldSegment.count,
                                     previousLayoutID: prevLayout) { [weak self] success in
            guard let self else { return }
            guard success else { self.resetPhrase(); return }
            self.keyboardMonitor.markConverted()
            LayoutSwitcher.switchTo(layoutID: layoutID)
            self.updateStatusIcon()
            self.caretIndicator?.conversionApplied(original: correction.oldSegment.trimmingCharacters(in: .whitespaces),
                                                   converted: correction.newSegment.trimmingCharacters(in: .whitespaces),
                                                   undoable: !enterHeld)
            self.phraseTracker.confirm(correction, ifGeneration: gen)
            self.settledLang = lang
        }
    }

    /// After a kept word: the words real in Ukrainian and Russian alike whose other spelling the phrase
    /// now reads as (`мены` → `мені` once `прогулянку` says Ukrainian and nothing says Russian), in one
    /// replacement, then the layout. Modelled on `settleHeldRun`: the layout moves only after the
    /// rewrite really happened, and the trigger undoes it like any conversion.
    /// openspec/changes/ukrainian-on-the-russian-layout.
    private func followSiblingPairs(gen: Int) {
        for lang in ["uk", "ru"] {
            guard let layout = NWay.resolver.siblingLayout(of: lang),
                  let correction = phraseTracker.siblingCorrection(toLang: lang, layoutID: layout.id) else { continue }
            guard enterAllowsRewrite() else { resetPhrase(); return }
            let enterHeld = decidingEnterHeld
            let prevLayout = LayoutSwitcher.currentLayoutID()
            rslog("auto: the phrase reads as \(lang) alone — converting its sibling pairs "
                  + "(\(correction.correctedWords.count) word(s), erase \(correction.oldSegment.count))")
            _ = textConverter.beginCycle(home: correction.oldSegment,
                                         steps: [(text: correction.newSegment, layoutID: layout.id)],
                                         eraseCount: correction.oldSegment.count,
                                         previousLayoutID: prevLayout) { [weak self] success in
                guard let self else { return }
                guard success else { self.resetPhrase(); return }
                self.keyboardMonitor.markConverted()
                LayoutSwitcher.switchTo(layoutID: layout.id)
                self.updateStatusIcon()
                self.caretIndicator?.conversionApplied(
                    original: correction.oldSegment.trimmingCharacters(in: .whitespaces),
                    converted: correction.newSegment.trimmingCharacters(in: .whitespaces),
                    undoable: !enterHeld)
                self.phraseTracker.confirm(correction, ifGeneration: gen)
            }
            return
        }
    }

    /// Offers to enable auto-fix on first launch (once). The feature is OFF by default,
    /// so without an explicit offer the user won't learn about it.
    private func offerAutoConvertIfNeeded() {
        let settings = SettingsManager.shared
        guard !settings.autoConvertOffered else { return }
        settings.autoConvertOffered = true

        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L10n.onboardAutoConvertTitle
        alert.informativeText = L10n.onboardAutoConvertText
        alert.addButton(withTitle: L10n.wizardYes)
        alert.addButton(withTitle: L10n.wizardNo)

        if alert.runModal() == .alertFirstButtonReturn {
            settings.autoConvert = true
            rebuildMenu()  // sync the "Automatic conversion" checkmark in the menu
            rslog("User enabled auto-convert at onboarding")
        } else {
            rslog("User declined auto-convert at onboarding")
        }
    }

    // MARK: - Status Item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        rebuildMenu()
        // issue #9: the icon must reflect the layout even on a SYSTEM change (standard/
        // overridden hotkey), not only on our own conversion. We listen for the system
        // distributed notification about an input source change.
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(systemInputSourceChanged),
            name: NSNotification.Name("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"),
            object: nil
        )
    }

    @objc private func systemInputSourceChanged() {
        MainStallWatch.shared.mark("layout-change notification")
        updateStatusIcon()
        keyboardMonitor.soundArmed = true  // issue #7: the next letter will play the layout sound
    }

    /// Builds the status bar menu (W4: status first, toggles grouped).
    /// Called again when the interface language, pause state, and permissions change.
    private func rebuildMenu() {
        let menu = NSMenu()

        // Status header: current layout + trigger hint + version.
        // The version moved here from a separate disabled line.
        let headerItem = NSMenuItem()
        headerItem.view = makeMenuHeaderView()
        menu.addItem(headerItem)
        menu.addItem(NSMenuItem.separator())

        // "Quick toggles" — without "(beta)": badges stay in the settings.
        if #available(macOS 14.0, *) {
            menu.addItem(NSMenuItem.sectionHeader(title: L10n.menuQuickToggles))
        } else {
            let header = NSMenuItem(title: L10n.menuQuickToggles, action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)
        }

        let autoConvertItem = NSMenuItem(title: L10n.menuAutofix, action: #selector(toggleAutoConvert), keyEquivalent: "")
        autoConvertItem.target = self
        autoConvertItem.state = SettingsManager.shared.autoConvert ? .on : .off
        menu.addItem(autoConvertItem)

        let keySoundItem = NSMenuItem(title: L10n.menuSound, action: #selector(toggleKeySound), keyEquivalent: "")
        keySoundItem.target = self
        keySoundItem.state = SettingsManager.shared.keySound ? .on : .off
        menu.addItem(keySoundItem)

        let caretFlagItem = NSMenuItem(title: L10n.menuFlag, action: #selector(toggleCaretFlag), keyEquivalent: "")
        caretFlagItem.target = self
        caretFlagItem.state = SettingsManager.shared.caretFlag ? .on : .off
        menu.addItem(caretFlagItem)

        // Remote desktop mode is deferred to 2.5 — the toggle is hidden behind a flag (for testing).
        if SettingsManager.shared.showRemoteDesktopBeta {
            let remoteDesktopItem = NSMenuItem(title: L10n.menuRemoteDesktop, action: #selector(toggleRemoteDesktop), keyEquivalent: "")
            remoteDesktopItem.target = self
            remoteDesktopItem.state = SettingsManager.shared.remoteDesktopMode ? .on : .off
            menu.addItem(remoteDesktopItem)
        }

#if SWITCHER_APPSTORE || SWITCHER_TRIAL
        menu.addItem(NSMenuItem.separator())
        switch Purchases.shared.entitlement {
        case .trial(let daysRemaining):
            let item = NSMenuItem(title: L10n.purchaseTrialDaysLeft(daysRemaining), action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
            addPurchaseItems(to: menu)
        case .expired:
            // Red, not the default disabled grey. This line is the only thing telling the user why
            // the app has stopped doing its job, and a greyed-out sentence reads as decoration —
            // which leaves an expired licence indistinguishable from the app being broken.
            let item = NSMenuItem(title: "", action: nil, keyEquivalent: "")
            item.attributedTitle = NSAttributedString(
                string: L10n.purchaseExpired,
                attributes: [.foregroundColor: NSColor.systemRed,
                             .font: NSFont.menuFont(ofSize: 0)])
            menu.addItem(item)
            addPurchaseItems(to: menu)
        case .purchased:
#if SWITCHER_TRIAL
            let licensed = Purchases.shared.licence?.email.map { "Licensed to \($0)" } ?? "Licensed"
            let item = NSMenuItem(title: licensed, action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
#endif
        case .unknown:
            break
        }
#endif

        menu.addItem(NSMenuItem.separator())

        // Pause with durations instead of the "Enable" checkbox (W4): a disabled
        // switcher shouldn't look enabled — the icon shows the pause.
        if SettingsManager.shared.effectivelyEnabled {
            let pauseItem = NSMenuItem(title: L10n.menuPause, action: nil, keyEquivalent: "")
            let sub = NSMenu()
            let p30 = NSMenuItem(title: L10n.menuPause30m, action: #selector(pause30m), keyEquivalent: "")
            p30.target = self
            sub.addItem(p30)
            let p1h = NSMenuItem(title: L10n.menuPause1h, action: #selector(pause1h), keyEquivalent: "")
            p1h.target = self
            sub.addItem(p1h)
            let pRestart = NSMenuItem(title: L10n.menuPauseUntilRestart, action: #selector(pauseUntilRestartTapped), keyEquivalent: "")
            pRestart.target = self
            sub.addItem(pRestart)
            pauseItem.submenu = sub
            menu.addItem(pauseItem)
        } else {
            let resumeItem = NSMenuItem(title: L10n.menuResume, action: #selector(resumeTapped), keyEquivalent: "")
            resumeItem.target = self
            menu.addItem(resumeItem)
        }

        // Why the app stopped. Red and clickable, not the default disabled grey: this line is
        // the only thing distinguishing "cannot work" from "had nothing to convert", and in the
        // menu of an app whose successful state is invisible, a greyed-out sentence reads as
        // decoration. Same mistake the expired-licence line above already made once.
        if let fault = monitoringFault {
            let item = NSMenuItem(title: "", action: #selector(recheckPermissions), keyEquivalent: "")
            item.target = self
            item.attributedTitle = NSAttributedString(
                string: L10n.menuMonitoringStopped(faultName(fault)),
                attributes: [.foregroundColor: NSColor.systemRed,
                             .font: NSFont.menuFont(ofSize: 0)])
            menu.addItem(item)
        }

        // "Check Permissions…" — only when permissions are broken (W4);
        // in a healthy state the item isn't needed in the everyday menu.
        if !Permissions.allGranted {
            let permItem = NSMenuItem(title: L10n.menuCheckPermissions, action: #selector(recheckPermissions), keyEquivalent: "")
            permItem.target = self
            menu.addItem(permItem)
        }

        let settingsItem = NSMenuItem(title: L10n.menuSettings, action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        // Help: built-in guide (⌘? — the standard macOS help shortcut)
        let helpItem = NSMenuItem(title: L10n.menuHelp, action: #selector(openHelp), keyEquivalent: "?")
        helpItem.target = self
        menu.addItem(helpItem)

#if !SWITCHER_APPSTORE && !SWITCHER_TRIAL
        // Updates: the fork's own updater (source = this repo's own releases).
        // Disabled with a busy title while a check or install is in progress.
        // Absent from the App Store flavour, which is updated by the store itself.
        let checker = UpdateChecker.shared
        let updatesTitle = checker.isInstalling ? L10n.menuInstallingUpdate
                         : checker.isBusy ? L10n.menuCheckingUpdates
                         : L10n.menuCheckUpdates
        let updatesItem = NSMenuItem(title: updatesTitle,
                                     action: checker.isBusy ? nil : #selector(checkForUpdatesTapped),
                                     keyEquivalent: "")
        updatesItem.target = self
        menu.addItem(updatesItem)
#endif

        // "Support Development", "Star on GitHub" removed in the Switcher3way fork.
        menu.addItem(NSMenuItem.separator())

        // About: the status menu is this app's only command surface.
        let aboutItem = NSMenuItem(title: L10n.menuAbout, action: #selector(openAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        let quitItem = NSMenuItem(title: L10n.menuQuit, action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        rslog("Menu (re)built with \(menu.items.count) items")
    }

    /// Menu status header (W4): badge with the language code, layout name,
    /// line "trigger converts the last word · version".
    private func makeMenuHeaderView() -> NSView {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 48))

        let badge = NSView(frame: NSRect(x: 14, y: 10, width: 28, height: 28))
        badge.wantsLayer = true
        badge.layer?.cornerRadius = 6
        badge.layer?.borderWidth = 1.5
        badge.layer?.borderColor = NSColor.tertiaryLabelColor.cgColor
        let badgeLabel = NSTextField(labelWithString: currentLayoutBadge())
        badgeLabel.font = AppFont.smallBold
        badgeLabel.alignment = .center
        badgeLabel.frame = NSRect(x: 0, y: 7, width: 28, height: 14)
        badge.addSubview(badgeLabel)
        container.addSubview(badge)
        headerBadgeLabel = badgeLabel

        let nameLabel = NSTextField(labelWithString: LayoutSwitcher.currentLayoutName())
        nameLabel.font = AppFont.headline
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.frame = NSRect(x: 52, y: 25, width: 196, height: 17)
        container.addSubview(nameLabel)
        headerNameLabel = nameLabel

        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let devTag = Bundle.main.infoDictionary?["RSDevTag"] as? String ?? ""
        let hintLabel = NSTextField(labelWithString: "\(L10n.menuHeaderHint(triggerSymbol())) · v\(ver)\(devTag)")
        hintLabel.font = AppFont.small
        hintLabel.textColor = .secondaryLabelColor
        hintLabel.lineBreakMode = .byTruncatingTail
        hintLabel.frame = NSRect(x: 52, y: 8, width: 196, height: 14)
        container.addSubview(hintLabel)

        // One element for assistive technology; the three labels inside are its parts.
        for part in [badgeLabel, nameLabel, hintLabel] { part.setAccessibilityElement(false) }
        container.setAccessibilityElement(true)
        container.setAccessibilityRole(.staticText)
        menuHeaderView = container
        menuHeaderHintLabel = hintLabel
        updateMenuHeaderAccessibility()

        return container
    }

    /// Two-letter language code of the current layout for the header badge (W4: "EN" chip).
    private func currentLayoutBadge() -> String {
        guard let lang = LayoutSwitcher.currentLanguageCode()?.lowercased(), !lang.isEmpty else {
            return "?"
        }
        return String(lang.prefix(2)).uppercased()
    }

    /// Trigger key symbol for the hint in the menu header.
    private func triggerSymbol() -> String {
        switch SettingsManager.shared.triggerKey {
        case "command": return "⌘"
        case "control": return "⌃"
        case "shift": return "⇧"
        case "command+shift": return "⌘⇧"
        case "control+shift": return "⌃⇧"
        case "command+option": return "⌘⌥"
        case "control+option": return "⌃⌥"
        default: return "⌥"
        }
    }

    func updateStatusIcon() {
        let flag = flagForCurrentLayout()
        // W4: while paused (or with the master toggle off) the icon is clearly different —
        // a disabled switcher shouldn't look enabled.
        // A fault takes precedence over a pause: both stop conversion, but only one of them
        // needs the user to do something, and only one of them they didn't choose.
        let title: String
        if monitoringFault != nil {
            title = "⚠️" + flag
        } else if SettingsManager.shared.effectivelyEnabled {
            title = flag
        } else {
            title = "⏸" + flag
        }
        // We poke the caret ONLY on a real layout flag change: updateStatusIcon
        // is also called by the 2-second safety poll, otherwise the caret flag would pop
        // up every 2s (and a pause change is not a layout change).
        let changed = lastFlagShown != flag
        lastFlagShown = flag
        statusItem.button?.title = title
        // The same state in words, for VoiceOver and for a hover. The title is emoji, and a
        // pause or a fault is carried by a glyph alone, which VoiceOver reads as the emoji's name.
        let spoken = statusDescription()
        statusItem.button?.setAccessibilityLabel(spoken)
        statusItem.button?.toolTip = spoken
        if changed { caretIndicator?.layoutChanged() }
        // Live menu header: the layout may have changed since the last menu rebuild.
        headerBadgeLabel?.stringValue = currentLayoutBadge()
        headerNameLabel?.stringValue = LayoutSwitcher.currentLayoutName()
        updateMenuHeaderAccessibility()
    }

    /// App, state and active layout in words, in the same order of precedence as the icon:
    /// a fault, then on, then paused or switched off.
    private func statusDescription() -> String {
        let state: String
        if let fault = monitoringFault {
            state = "Switcher3Way: " + L10n.menuMonitoringStopped(faultName(fault))
        } else if SettingsManager.shared.effectivelyEnabled {
            state = L10n.settingsStatusOn
        } else {
            state = L10n.settingsStatusOff
        }
        return "\(state) — \(LayoutSwitcher.currentLayoutName())"
    }

    /// The menu header is one thing to VoiceOver, with one sentence: layout, then the hint and
    /// version. Its badge, name and hint were three loose static texts.
    private func updateMenuHeaderAccessibility() {
        guard let header = menuHeaderView else { return }
        let parts = [LayoutSwitcher.currentLayoutName(), menuHeaderHintLabel?.stringValue ?? ""]
        header.setAccessibilityLabel(parts.filter { !$0.isEmpty }.joined(separator: ", "))
    }

    private var lastFlagShown = ""

    /// What the user has to restore, in the wording System Settings uses for it.
    private func faultName(_ fault: MonitoringFault) -> String {
        switch fault {
        case .accessibility:   return L10n.onboardingAccessibilityTitle
        case .inputMonitoring: return L10n.onboardingInputMonitoringTitle
        case .bothPermissions: return "\(L10n.onboardingAccessibilityTitle) + \(L10n.onboardingInputMonitoringTitle)"
        case .tap:             return L10n.onboardingInputMonitoringTitle
        }
    }

    /// Flag of the current layout by language code (BCP-47), not by a substring in the ID — otherwise
    /// "Belarusian" falsely matched "ru", and any non-RU/EN pair was shown as 🇺🇸.
    func flagForCurrentLayout() -> String {
        guard let lang = LayoutSwitcher.currentLanguageCode()?.lowercased(), !lang.isEmpty else {
            // Layout language unavailable — soft fallback by ID.
            let id = LayoutSwitcher.currentLayoutID().lowercased()
            return (id.contains("russian") || id.hasSuffix(".ru")) ? "🇷🇺" : "🇺🇸"
        }
        let code = String(lang.prefix(2))
        let flags: [String: String] = [
            "ru": "🇷🇺", "en": "🇺🇸", "uk": "🇺🇦", "be": "🇧🇾", "bg": "🇧🇬",
            "de": "🇩🇪", "fr": "🇫🇷", "es": "🇪🇸", "it": "🇮🇹",
            "pt": "🇵🇹", "pl": "🇵🇱", "ja": "🇯🇵", "zh": "🇨🇳", "ko": "🇰🇷",
        ]
        return flags[code] ?? code.uppercased()
    }

    /// issue #10: creates/releases the caret indicator per the settings flag. Created lazily,
    /// only when the feature is on AND monitoring is running (permissions required).
    private func syncCaretIndicator() {
        // The panel is shared by two surfaces with separate settings: the beta flag badge (off by
        // default) and the conversion chip (on). It must exist when EITHER is enabled.
        let wanted = SettingsManager.shared.caretFlag || SettingsManager.shared.conversionChip
        keyboardMonitor.caretFlagEnabled = wanted   // onUserInput dispatch gate
        if wanted, monitoringActive {
            if caretIndicator == nil {
                let ci = CaretIndicator()
                ci.flagProvider = { [weak self] in self?.flagForCurrentLayout() ?? "" }
                caretIndicator = ci
            }
        } else {
            caretIndicator?.teardown()
            caretIndicator = nil
        }
    }

    // MARK: - Actions

    @objc private func pause30m() {
        SettingsManager.shared.pause(for: 30 * 60)
        rslog("pause: 30m")
        applyEnabledState()
    }

    @objc private func pause1h() {
        SettingsManager.shared.pause(for: 3600)
        rslog("pause: 1h")
        applyEnabledState()
    }

    @objc private func pauseUntilRestartTapped() {
        SettingsManager.shared.pause(for: nil)
        rslog("pause: until restart")
        applyEnabledState()
    }

    /// Resume clears both the pause and the disabled master toggle — "turn it back on" in one item.
    @objc private func resumeTapped() {
        SettingsManager.shared.clearPause()
        SettingsManager.shared.autoSwitchEnabled = true
        rslog("pause: resumed manually")
        applyEnabledState()
    }

    @objc private func toggleAutoConvert(_ sender: NSMenuItem) {
        SettingsManager.shared.autoConvert.toggle()
        sender.state = SettingsManager.shared.autoConvert ? .on : .off
    }

    @objc private func toggleKeySound(_ sender: NSMenuItem) {
        SettingsManager.shared.keySound.toggle()
        sender.state = SettingsManager.shared.keySound ? .on : .off
    }

    @objc private func toggleCaretFlag(_ sender: NSMenuItem) {
        SettingsManager.shared.caretFlag.toggle()
        sender.state = SettingsManager.shared.caretFlag ? .on : .off
        settingsController.updateCaretFlagState(SettingsManager.shared.caretFlag)
        syncCaretIndicator()   // create/tear down the indicator and update the onUserInput gate
    }

    @objc private func toggleRemoteDesktop(_ sender: NSMenuItem) {
        SettingsManager.shared.remoteDesktopMode.toggle()
        sender.state = SettingsManager.shared.remoteDesktopMode ? .on : .off
        reconfigureTap()  // event tap level depends on the mode
    }

    /// Recreates the event tap and, if creation failed (e.g. the session tap was denied),
    /// retries — otherwise the toggle is "on" but there's no tap, and the app silently ignores the trigger.
    private func reconfigureTap() {
        guard !keyboardMonitor.reconfigure() else { return }
        rslog("reconfigure failed (tap denied) — retry in 3s")
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if self?.keyboardMonitor.reconfigure() == false { rslog("reconfigure retry failed") }
        }
    }

    @objc private func recheckPermissions() {
        runPermissionWizard(interactive: true)
    }

    @objc private func openSettings() {
        settingsController.showWindow()
    }

    @objc private func openAbout() {
        settingsController.showAbout()
    }

    @objc private func openHelp() {
        helpController.show()
    }

#if SWITCHER_APPSTORE
    /// One row per product, priced in the customer's own currency by StoreKit, plus restore.
    /// Buying opens Apple's own sheet — there is no payment UI of ours to get wrong.
    /// One entry that opens the purchase window. Buying cannot happen from the menu itself: the
    /// sheet needs a window to attach to, and this app has none until the window opens.
    private func addPurchaseItems(to menu: NSMenu) {
        let item = NSMenuItem(title: L10n.purchaseMenuItem, action: #selector(showPurchaseWindow),
                              keyEquivalent: "")
        item.target = self
        menu.addItem(item)
    }

    @objc private func showPurchaseWindow() {
        purchaseWindow.show()
    }
#elseif SWITCHER_TRIAL
    /// The page to buy from, and the window that takes the key the purchase sends back.
    private func addPurchaseItems(to menu: NSMenu) {
        let item = NSMenuItem(title: L10n.purchaseBuy, action: #selector(openBuyPage), keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        let enter = NSMenuItem(title: "Enter Licence Key…", action: #selector(showLicenceWindow), keyEquivalent: "")
        enter.target = self
        menu.addItem(enter)
    }

    @objc private func showLicenceWindow() {
        licenceWindow.show()
    }

    @objc private func openBuyPage() {
        Purchases.shared.openBuyPage()
    }
#endif

#if !SWITCHER_APPSTORE && !SWITCHER_TRIAL
    @objc private func checkForUpdatesTapped() {
        UpdateChecker.shared.checkManually()
    }
#endif

    func applicationWillTerminate(_ notification: Notification) {
        // Don't lose the clipboard in the 2-second window of deferred restore
        // (relevant on self-update too, which terminates the process).
        textConverter.flushPendingClipboardRestore()
    }

    @objc private func quit() {
        textConverter.flushPendingClipboardRestore()
        perAppLayoutManager.stop()
        keyboardMonitor.stop()
        NSApplication.shared.terminate(nil)
    }
}

// MARK: - Notification actions

extension AppDelegate {
    /// The "Never convert this" button on the learn-from-undo notification.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        ConversionNotifier.handle(response: response)
        completionHandler()
    }

    /// The app is a menu-bar agent and is always "frontmost" in the notification sense, so without
    /// this its own notifications would never be shown.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner])
    }
}

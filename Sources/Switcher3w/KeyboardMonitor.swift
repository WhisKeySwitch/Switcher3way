import AppKit
import CoreGraphics
import Foundation
import Switcher3wCore

/// Marker for synthesized events — KeyboardMonitor ignores them
let kSwitcher3wEventMarker: Int64 = 0x52555300

/// Dedicated queue for log file I/O — so disk writes don't block
/// the event-handling thread (the event tap sits on the main run loop, and the log is
/// written for each keystroke when debug is on).
private let rsLogQueue = DispatchQueue(label: "com.switcher3w.log")

func rslog(_ msg: String) {
    // Thread-safe: read UserDefaults directly (no MainActor)
    guard UserDefaults.standard.bool(forKey: "com.switcher3w.debugLog") else { return }
    rsWrite(msg)
}

/// Writes regardless of the debug-log setting. Reserved for failures the user could otherwise never
/// report — the Accessibility connection refusing, notification registration failing, a subsystem
/// declining to start. With those gated behind an opt-in flag the user experiences only silence, and
/// silence is indistinguishable from the app working. Ordinary operational messages stay in `rslog`.
func logAlways(_ msg: String) {
    rsWrite(msg)
}

private func rsWrite(_ msg: String) {
    let line = "\(Date()): \(msg)\n"
    rsLogQueue.async {
        let logDir = NSHomeDirectory() + "/Library/Logs/Switcher3w"
        let path = logDir + "/switcher3w.log"

        // Create the directory if it doesn't exist
        if !FileManager.default.fileExists(atPath: logDir) {
            try? FileManager.default.createDirectory(atPath: logDir, withIntermediateDirectories: true)
        }

        if let handle = FileHandle(forWritingAtPath: path) {
            handle.seekToEndOfFile()
            // Rotation: if > 5MB — truncate
            if handle.offsetInFile > 5_000_000 {
                handle.truncateFile(atOffset: 0)
                handle.write("--- Log rotated ---\n".data(using: .utf8)!)
            }
            handle.write(line.data(using: .utf8)!)
            handle.closeFile()
        } else {
            FileManager.default.createFile(atPath: path, contents: line.data(using: .utf8))
        }
    }
}

/// Trigger-key configuration (read from settings, cached in KeyboardMonitor).
struct TriggerConfig {
    enum Kind {
        case modifier(mask: CGEventFlags, left: UInt16, right: UInt16)
        /// Combo of two modifiers (e.g. ⌘+⇧). Detected by flags: both held without
        /// extras → all released with no keys in between. Side (left/right) doesn't matter.
        case combo(CGEventFlags, CGEventFlags)
        case capsLock
    }
    let kind: Kind
    let rightOnly: Bool
    let doubleTap: Bool

    var isCapsLock: Bool { if case .capsLock = kind { return true } else { return false } }

    static func current() -> TriggerConfig {
        let s = SettingsManager.shared
        let kind: Kind
        switch s.triggerKey {
        case "command": kind = .modifier(mask: .maskCommand, left: KC.leftCommand, right: KC.rightCommand)
        case "control": kind = .modifier(mask: .maskControl, left: KC.leftControl, right: KC.rightControl)
        case "shift":   kind = .modifier(mask: .maskShift,   left: KC.leftShift,   right: KC.rightShift)
        // Combo of two modifiers (issue #12: the familiar Windows-style Alt+Shift etc.).
        case "command+shift":  kind = .combo(.maskCommand, .maskShift)
        case "control+shift":  kind = .combo(.maskControl, .maskShift)
        case "command+option": kind = .combo(.maskCommand, .maskAlternate)
        case "control+option": kind = .combo(.maskControl, .maskAlternate)
        // TECH DEBT: native Caps Lock removed from the UI (unstable — HID debounce/toggle,
        // needs a Karabiner-level HID driver). The consume-path code is kept for the future.
        case "capsLock": kind = .capsLock
        default:        kind = .modifier(mask: .maskAlternate, left: KC.leftOption, right: KC.rightOption)
        }
        return TriggerConfig(kind: kind, rightOnly: s.triggerRightOnly, doubleTap: s.triggerDoubleTap)
    }
}

final class KeyboardMonitor: @unchecked Sendable {
    fileprivate var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    /// Length of the word currently being typed
    private(set) var currentWordLength = 0
    /// Length of the word up to the last space
    private(set) var wordBeforeBoundaryLength = 0
    /// How many spaces after the word (spaces only, not enter/arrows)
    private(set) var boundaryCount = 0
    /// Were there real keystrokes since the last conversion?
    private(set) var keysTypedSinceConversion = true

    /// Keystrokes of the word being typed — for the retype engine (no clipboard)
    private(set) var currentWordKeys: [TypedKey] = []
    /// Keystrokes of the word before the last space boundary
    private(set) var prevWordKeys: [TypedKey] = []
    /// Frontmost app at the moment of the word boundary — so the auto-path doesn't retype
    /// into another field if focus moved away (Cmd-Tab/Spotlight) without a click/Tab.
    private(set) var prevWordBundleID: String?
    /// The word in `prevWordKeys` was ended by an Enter that the hold tap is keeping back. The
    /// auto path takes it with `takeHeldEnter()` and must release the Enter on every path.
    private var prevWordEnterHeld = false
    /// The held key that ended `prevWordKeys` was a Tab, not an Enter. For the log only.
    private(set) var prevWordHeldKeyIsTab = false
    /// Whether the hold tap is watching for an Enter (a word is being typed). Cached so the tap is
    /// asked to change only when this does.
    private var enterWatchOn: Set<Int64> = []
    /// Real key presses seen here since the watch was turned on. See `KeyHold.onEnterHeld`.
    private var keyDownsSinceWatch = 0
    /// issue #7: armed on a layout switch → on the first letter we play the layout sound.
    var soundArmed = false

    private var onAltTap: (() -> Void)?
    private var onAltReconvert: (() -> Void)?
    /// When the last word boundary fired (`DispatchTime` nanoseconds), so the auto path can log
    /// how long a decision took from the key that ended the word, queueing included.
    private(set) var wordBoundaryAt: UInt64 = 0
    /// Auto-conversion: called (async) at the word boundary when autoConvert is on.
    var onWordBoundary: (() -> Void)?
    /// Holds the user's keys during a rewrite. Created and torn down with the main tap, at the
    /// same tap location. nil when it could not be created (the rewrite then falls back to
    /// abort-and-restore).
    private(set) var keyHold: KeyHold?
    /// `ProcessInfo.systemUptime` of the last key press the main tap was given (the app's own
    /// synthesized events excluded, held keys replayed by `KeyHold` included). A time only, never
    /// the key. Written and read on the main run loop, where the tap's source lives. Read by the
    /// health check's "tap found off" line (log-why-the-tap-was-off); nil until the first key.
    fileprivate(set) var lastKeyDownUptime: TimeInterval?
    /// issue #10: any user input/click — to hide the caret flag while typing.
    var onUserInput: (() -> Void)?
    /// Called SYNCHRONOUSLY for every real keydown/click (synthetic events are filtered out
    /// before this by kSwitcher3wEventMarker) — aborts the retype engine's in-flight injection
    /// so its backspaces never erase characters the user just typed. Must stay synchronous:
    /// an async hop would widen the race window the callback exists to close.
    var onRealUserEvent: (() -> Void)?
    /// Phrase-aware ambiguity: the phrase memory resets on the same events that fully reset
    /// the word buffer (Enter/Tab/arrows/click/Esc — fired from `fullReset`).
    var onPhraseReset: (() -> Void)?
    /// Phrase-aware ambiguity: a space arrived with no word before it (multi-space run) —
    /// the phrase bookkeeping widens the gap after its last word.
    var onExtraSpace: (() -> Void)?
    /// issue #10: whether the caret-flag feature is on. Gates the onUserInput dispatch on the hot path,
    /// so when the feature is off (the default) we don't wake the main queue on every keystroke.
    var caretFlagEnabled = false

    // Trigger config (cache; updated in start/reconfigure)
    private var triggerConfig = TriggerConfig.current()

    // Solo-tap detection for the modifier
    private var triggerArmed = false
    private var triggerPressTime: Date?
    // For double tap
    private var lastTapTime: Date?
    private let tapWindow: TimeInterval = 0.4

    func start(
        onAltTap: @escaping () -> Void,
        onAltReconvert: @escaping () -> Void
    ) -> Bool {
        self.onAltTap = onAltTap
        self.onAltReconvert = onAltReconvert

        let precheck = CGPreflightListenEventAccess()
        rslog("Preflight check = \(precheck)")
        // The Store build must never raise the Input Monitoring prompt: it does not use that
        // permission, and App Review rejected a build that asked for it. See `Permissions`.
        if !precheck && Permissions.asksForInputMonitoring {
            rslog("Requesting access...")
            CGRequestListenEventAccess()
        }

        triggerConfig = TriggerConfig.current()
        rslog("Attempting to create event tap... (trigger=\(SettingsManager.shared.triggerKey) capsLock=\(triggerConfig.isCapsLock))")
        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
            | (1 << CGEventType.leftMouseDown.rawValue)
            | (1 << CGEventType.rightMouseDown.rawValue)

        // Caps Lock requires an active tap (consume) to suppress case switching. The Store build
        // always uses one, because an active tap is gated under Accessibility rather than Input
        // Monitoring (see `Permissions`). Otherwise listenOnly — don't sit in the input path.
        // An active tap passes every event through untouched unless the callback returns nil,
        // which only the Caps Lock trigger does.
        let options: CGEventTapOptions =
            Permissions.needsActiveTap(capsLockTrigger: triggerConfig.isCapsLock) ? .defaultTap : .listenOnly
        rslog("Tap mode: \(options == .defaultTap ? "active" : "listen-only")")

        // Remote desktop mode: the session level sees the keystrokes forwarded by Screen
        // Sharing (they're injected via CGEventPost, which the HID tap doesn't see).
        let tapLocation: CGEventTapLocation =
            SettingsManager.shared.remoteDesktopMode ? .cgSessionEventTap : .cghidEventTap
        rslog("Tap location: \(SettingsManager.shared.remoteDesktopMode ? "session (remote desktop)" : "hid")")

        guard let tap = CGEvent.tapCreate(
            tap: tapLocation,
            place: .tailAppendEventTap,
            options: options,
            eventsOfInterest: mask,
            callback: keyboardCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            rslog("FAILED to create event tap - no permission")
            return false
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        keyHold = KeyHold(location: tapLocation)
        if Self.stallsHeldDecision {
            logAlways("diagenterstall: decisions for a word with a held Enter or Tab arrive 3 s late in this run")
        }
        keyHold?.onEnterHeld = { [weak self] expected, isTab in
            self?.enterWasHeld(expected: expected, isTab: isTab, attempt: 0)
        }
        enterWatchOn = []

        rslog("Event tap created and enabled successfully")
        return true
    }

    /// Is the tap still live? The system disables taps on its own, and the handler for that
    /// lives in the event callback — which cannot run, because a disabled tap delivers no
    /// events. Asking from outside is the only way to find out while nothing is arriving.
    /// No tap at all counts as not enabled: the question is whether keystrokes reach us.
    var isTapEnabled: Bool {
        guard let tap = eventTap else { return false }
        return CGEvent.tapIsEnabled(tap: tap)
    }

    /// Re-enables a tap the system disabled. Reports the state afterwards rather than whether
    /// the call was made — a re-enable that didn't take must not read as a recovery.
    @discardableResult
    func reenableTap() -> Bool {
        guard let tap = eventTap else {
            rslog("tap: re-enable skipped — no tap exists")
            return false
        }
        let before = CGEvent.tapIsEnabled(tap: tap)
        CGEvent.tapEnable(tap: tap, enable: true)
        let after = CGEvent.tapIsEnabled(tap: tap)
        // Both readings, because "the re-enable failed" and "the reading raced the enable"
        // produce the same single `false` and call for opposite responses.
        rslog("tap: re-enable before=\(before) after=\(after)")
        return after
    }

    func stop() {
        enterWatchOn = []
        keyHold?.shutdown()
        keyHold = nil
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    /// Restarts the tap with the current trigger config. Needed on a setting change —
    /// especially when switching to/from Caps Lock, since the tap mode changes (consume).
    @discardableResult
    func reconfigure() -> Bool {
        guard let t = onAltTap, let r = onAltReconvert else { return false }
        rslog("Reconfiguring trigger…")
        stop()
        return start(onAltTap: t, onAltReconvert: r)
    }

    func markConverted() {
        currentWordLength = 0
        wordBeforeBoundaryLength = 0
        boundaryCount = 0
        currentWordKeys = []
        prevWordKeys = []
        keysTypedSinceConversion = false
        prevWordEnterHeld = false
        syncEnterWatch()
    }

    private func fullReset() {
        currentWordLength = 0
        wordBeforeBoundaryLength = 0
        boundaryCount = 0
        currentWordKeys = []
        prevWordKeys = []
        prevWordEnterHeld = false
        onPhraseReset?()
        syncEnterWatch()
    }

    /// Was the last word ended by an Enter the hold tap is keeping back? Answers once: the caller
    /// owns the Enter from then on and must release it (`KeyHold.releaseHeldEnter`) on every path.
    func takeHeldEnter() -> Bool {
        defer { prevWordEnterHeld = false }
        return prevWordEnterHeld
    }

    /// The hold tap watches for an Enter (and a Tab, if asked for) while a word is being typed, so
    /// that the word can still be decided and rewritten before the key reaches the application.
    /// Each key needs both its build constant and its setting; the settings are read on every key,
    /// so a change in Settings applies from the next key typed.
    private func syncEnterWatch() {
        let settings = SettingsManager.shared
        var wanted: Set<Int64> = []
        if keyHold != nil, currentWordLength > 0, settings.autoConvert, settings.effectivelyEnabled,
           !settings.remoteDesktopMode {
            if KeyHold.holdsEnterAfterAWord, settings.convertOnEnter { wanted.formUnion(KeyHold.enterKeyCodes) }
            if KeyHold.holdsTabAfterAWord, settings.convertOnTab { wanted.insert(KeyHold.tabKeyCode) }
        }
        guard wanted != enterWatchOn else { return }
        if enterWatchOn.isEmpty { keyDownsSinceWatch = 0 }
        enterWatchOn = wanted
        MainStallWatch.shared.mark("key: set the hold tap's watch (\(wanted.isEmpty ? "off" : "on"))")
        keyHold?.setEnterWatch(wanted)
        MainStallWatch.shared.mark("key: watch set")
    }

    /// The hold tap swallowed an Enter after a word. It never reaches the main tap, so the word
    /// boundary is fired from here, with no boundary character to re-type. The letters typed just
    /// before the Enter passed the hold tap first and may not have reached this thread yet: wait for
    /// them (a few milliseconds at most), and if they never come, let the Enter go as typed.
    fileprivate func enterWasHeld(expected: Int, isTab: Bool, attempt: Int) {
        if keyDownsSinceWatch < expected, attempt < 25 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.002) { [weak self] in
                self?.enterWasHeld(expected: expected, isTab: isTab, attempt: attempt + 1)
            }
            return
        }
        let name = isTab ? "tab" : "enter"
        enterWatchOn = []   // the tap ended its watch when it took the key
        triggerArmed = false
        lastTapTime = nil
        guard currentWordLength > 0, keyDownsSinceWatch >= expected, SettingsManager.shared.autoConvert else {
            // Delivered as typed. The Enter then reaches the main tap and resets the buffer, as it
            // always did.
            rslog("\(name): held but nothing to decide (\(currentWordLength) key(s), seen \(keyDownsSinceWatch)/\(expected)) — delivering it")
            keyHold?.releaseHeldEnter()
            return
        }
        keysTypedSinceConversion = true
        wordBeforeBoundaryLength = currentWordLength
        boundaryCount = 0
        prevWordKeys = currentWordKeys
        prevWordBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        prevWordEnterHeld = true
        prevWordHeldKeyIsTab = isTab
        currentWordLength = 0
        currentWordKeys = []
        rslog("\(name): held after a word of \(prevWordKeys.count) key(s)")
        fireWordBoundary()
    }

    /// `Switcher3way diagenterstall`: the decision for a word whose Enter or Tab is held arrives
    /// 3 s late, so the key's 1.5 s limit can be seen to deliver it (convert-a-word-sent-with-enter
    /// task 4.5). Delayed rather than blocked, unlike the Windows switch of the same name: the main
    /// tap runs on this thread, and blocking it for 3 s would get the tap disabled by macOS.
    static let stallsHeldDecision = CommandLine.arguments.dropFirst().contains("diagenterstall")

    /// A word ended on a space — if autoConvert is on, trigger the auto-path
    /// (async, so we don't block delivery of the current event).
    private func fireWordBoundary() {
        guard SettingsManager.shared.autoConvert else { return }
        wordBoundaryAt = DispatchTime.now().uptimeNanoseconds
        let cb = onWordBoundary
        if prevWordEnterHeld, Self.stallsHeldDecision {
            logAlways("diagenterstall: the decision for this word is held back 3 s")
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { cb?() }
            return
        }
        DispatchQueue.main.async { cb?() }
    }

    /// Reset the buffer on a mouse click — otherwise the retype backspace erases the wrong
    /// thing (the cursor may have moved elsewhere).
    fileprivate func resetBuffersOnClick() {
        // A click while an Enter is held: the caret may have moved, so the word is dropped and the
        // Enter goes now. The auto path, if it is still to run, finds no keys and touches nothing.
        keyHold?.releaseHeldEnter()
        onRealUserEvent?()
        triggerArmed = false
        lastTapTime = nil
        keysTypedSinceConversion = true
        if caretFlagEnabled { DispatchQueue.main.async { [weak self] in self?.onUserInput?() } }   // issue #10: a click hides the caret flag
        fullReset()
    }

    // MARK: - Event Handling

    fileprivate func handleKeyDown(keyCode: UInt16, flags: CGEventFlags, char: Character? = nil) {
        keyDownsSinceWatch += 1
        defer { syncEnterWatch() }
        MainStallWatch.shared.mark("key: real-input notice")
        onRealUserEvent?()
        MainStallWatch.shared.mark("key: buffering")
        triggerArmed = false
        lastTapTime = nil
        keysTypedSinceConversion = true
        if caretFlagEnabled { DispatchQueue.main.async { [weak self] in self?.onUserInput?() } }   // issue #10: hide the flag while typing

        // Remote desktop: Screen Sharing sends forwarded characters as keyCode 0 + unicode. We
        // intercept ONLY in remote desktop mode. CRITICAL: locally keyCode 0 is the ordinary
        // 'a' key (and its Cyrillic letter in the JCUKEN layout) — it must not be swallowed, or
        // local conversion of words with these letters breaks. In local mode we don't reach here —
        // the letter takes the normal path below.
        if SettingsManager.shared.remoteDesktopMode, keyCode == 0 {
            if let ch = char { handleForwardedChar(ch) }
            return
        }

        // Structural keys are handled ALWAYS, even if a "dirty" modifier remains
        // in flags (stale .maskAlternate etc.) — otherwise the word counter
        // isn't reset and the conversion grabs extra characters.

        // Space — the only boundary we can come back through
        if keyCode == KC.space {
            prevWordEnterHeld = false
            if currentWordLength > 0 {
                wordBeforeBoundaryLength = currentWordLength
                boundaryCount = 1
                prevWordKeys = currentWordKeys
                prevWordBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
                fireWordBoundary()
            } else {
                boundaryCount += 1
                onExtraSpace?()
            }
            currentWordLength = 0
            currentWordKeys = []
            return
        }

        // Enter, Tab — full reset
        if keyCode == KC.enter || keyCode == KC.tab {
            MainStallWatch.shared.mark("key: Enter/Tab reset")
            fullReset()
            return
        }

        // Arrows (Left…Up) — full reset
        if keyCode >= KC.left && keyCode <= KC.up {
            fullReset()
            return
        }

        // Backspace
        if keyCode == KC.backspace {
            if currentWordLength > 0 {
                currentWordLength -= 1
                if !currentWordKeys.isEmpty { currentWordKeys.removeLast() }
            } else {
                fullReset()
            }
            return
        }

        // Count letters only without Cmd/Ctrl/Alt
        let modifiers = flags.intersection([.maskCommand, .maskControl, .maskAlternate])
        if !modifiers.isEmpty { return }

        if KeyMapping.keycodeToEN[keyCode] != nil {
            currentWordKeys.append(TypedKey(keyCode: keyCode, shift: flags.contains(.maskShift), caps: flags.contains(.maskAlphaShift)))
            currentWordLength += 1
            wordBeforeBoundaryLength = 0
            boundaryCount = 0
            prevWordKeys = []
            playLayoutSoundIfArmed()
        } else {
            // Esc, F-keys, etc. — full reset
            fullReset()
        }
    }

    /// Handles a character forwarded via remote desktop (keyCode 0 + unicode).
    /// We work by the character itself: space — word boundary, backspace — rollback,
    /// letter — put the real character into the buffer (conversion goes by it, see convertKeys).
    private func handleForwardedChar(_ ch: Character) {
        // Space — word boundary (like the local keyCode space)
        if ch == " " {
            if currentWordLength > 0 {
                wordBeforeBoundaryLength = currentWordLength
                boundaryCount = 1
                prevWordKeys = currentWordKeys
                prevWordBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
                fireWordBoundary()
            } else {
                boundaryCount += 1
            }
            currentWordLength = 0
            currentWordKeys = []
            return
        }
        // Newline / tab — full reset
        if ch == "\n" || ch == "\r" || ch == "\t" {
            fullReset()
            return
        }
        // Backspace / Delete — roll back one letter
        if ch == "\u{8}" || ch == "\u{7f}" {
            if currentWordLength > 0 {
                currentWordLength -= 1
                if !currentWordKeys.isEmpty { currentWordKeys.removeLast() }
            } else {
                fullReset()
            }
            return
        }
        // Letter — put the real character (keyCode 0 = "forwarded"). shift carried from case.
        if ch.isLetter {
            currentWordKeys.append(TypedKey(keyCode: 0, shift: ch.isUppercase, caps: false, char: ch))
            currentWordLength += 1
            wordBeforeBoundaryLength = 0
            boundaryCount = 0
            prevWordKeys = []
            playLayoutSoundIfArmed()
            return
        }
        // Digits/punctuation/other — don't move the word boundary, don't accumulate into the buffer.
    }

    /// issue #7: on the first letter after a layout switch we play a short sound depending on
    /// the layout — you hear which layout you started typing in. Optional, off by default.
    private func playLayoutSoundIfArmed() {
        guard soundArmed, SettingsManager.shared.keySound else { return }
        soundArmed = false
        MainStallWatch.shared.mark("key: layout sound (choosing)")
        let t0 = ProcessInfo.processInfo.systemUptime
        let sources = LayoutSwitcher.installedLayouts()
        let id1 = SettingsManager.shared.layout1ID.isEmpty
            ? LayoutSwitcher.autoDetectID1(from: sources) : SettingsManager.shared.layout1ID
        let name = LayoutSwitcher.currentLayoutID() == id1 ? "Tink" : "Pop"
        let choosing = ProcessInfo.processInfo.systemUptime - t0
        // Played off this thread: the main tap runs here, and the sound took 8 to 23 ms a play
        // and 143 ms the first time (convert-a-word-sent-with-enter task 4.2), long enough on a
        // cold start for macOS to switch the tap off. The layout lookup stays here, with TIS.
        Self.soundQueue.async {
            let t1 = ProcessInfo.processInfo.systemUptime
            NSSound(named: name)?.play()
            let playing = ProcessInfo.processInfo.systemUptime - t1
            rslog("timing: layout sound — chosen in \(Int((choosing * 1000).rounded())) ms on the main thread, "
                  + "started in \(Int((playing * 1000).rounded())) ms off it")
        }
    }

    private static let soundQueue = DispatchQueue(label: "com.switcher3w.layoutsound", qos: .userInitiated)

    /// Returns true if the event should be "eaten" (only Caps Lock in consume mode).
    fileprivate func handleFlagsChanged(flags: CGEventFlags, keyCode: UInt16) -> Bool {
        switch triggerConfig.kind {
        case .capsLock:
            guard keyCode == KC.capsLock else { return false }
            // Caps Lock sends one event per press. We use it as a tap and eat it,
            // so the case doesn't switch.
            registerTap()
            return true

        case let .modifier(mask, left, right):
            let accepted: Set<UInt16> = triggerConfig.rightOnly ? [right] : [left, right]
            let allMods: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
            let otherMods = allMods.subtracting(mask)

            if flags.contains(mask) {
                // press: arm only if it's the right key and there are no other modifiers
                if accepted.contains(keyCode) && flags.intersection(otherMods).isEmpty {
                    triggerArmed = true
                    triggerPressTime = Date()
                    rslog("trig: armed (key=\(keyCode))")
                } else {
                    triggerArmed = false  // wrong side / combo
                    rslog("trig: not armed — key=\(keyCode) accepted=\(accepted.sorted()) " +
                          "otherMods=\(flags.intersection(otherMods).rawValue)")
                }
            } else {
                // release: solo tap of the right key, fast and with no keys in between
                if triggerArmed, accepted.contains(keyCode), let t = triggerPressTime {
                    let held = Date().timeIntervalSince(t)
                    if held < tapWindow {
                        registerTap()
                    } else {
                        rslog("trig: tap too slow (\(String(format: "%.2f", held))s > \(tapWindow)s)")
                    }
                } else if !triggerArmed {
                    rslog("trig: release with nothing armed (key=\(keyCode))")
                }
                triggerArmed = false
                triggerPressTime = nil
            }
            return false

        case let .combo(maskA, maskB):
            let both: CGEventFlags = [maskA, maskB]
            let allMods: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
            let others = allMods.subtracting(both)
            if !flags.intersection(others).isEmpty {
                triggerArmed = false                 // an extra modifier is held — not our trigger
            } else if flags.contains(both) {
                triggerArmed = true                  // exactly both needed, no extras → arm
                triggerPressTime = Date()
            } else if flags.intersection(allMods).isEmpty {
                // all released: combo tap, if armed, fast and with no keys in between
                if triggerArmed, let t = triggerPressTime, Date().timeIntervalSince(t) < tapWindow {
                    registerTap()
                }
                triggerArmed = false
                triggerPressTime = nil
            }
            // partial state (one of two held) — wait, don't touch anything
            return false
        }
    }

    /// Accounts for single/double tap and starts the conversion.
    private func registerTap() {
        if triggerConfig.doubleTap {
            if let last = lastTapTime, Date().timeIntervalSince(last) < tapWindow {
                lastTapTime = nil
                fireConversion()
            } else {
                if let last = lastTapTime {
                    rslog("trig: second tap too late (\(String(format: "%.2f", Date().timeIntervalSince(last)))s) — restarting")
                } else {
                    rslog("trig: first tap, waiting for the second")
                }
                lastTapTime = Date()  // wait for the second tap
            }
        } else {
            fireConversion()
        }
    }

    private func fireConversion() {
        if !keysTypedSinceConversion {
            rslog("trigger: RECONVERT")
            DispatchQueue.main.async { [weak self] in self?.onAltReconvert?() }
        } else {
            rslog("trigger: CONVERT")
            DispatchQueue.main.async { [weak self] in self?.onAltTap?() }
        }
    }
}

// MARK: - C Callback

/// Every path returns the event it was given, unretained: the tap owns the event, and returning
/// it retained leaked one event per keystroke whenever the tap was active (the Caps Lock trigger,
/// and every keystroke in the Store build). Only the Caps Lock trigger returns nil, to swallow it.
private func keyboardCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        // Logged regardless of the debug setting. A timeout here means the main thread was
        // blocked long enough for macOS to switch the tap off (keystrokes went unseen in between),
        // and before this line it was re-enabled silently, so a stall left no trace at all.
        logAlways(type == .tapDisabledByTimeout
                  ? "tap: disabled by macOS after a timeout (main thread blocked) — re-enabling"
                  : "tap: disabled by user input — re-enabling")
        if let userInfo {
            let monitor = Unmanaged<KeyboardMonitor>.fromOpaque(userInfo).takeUnretainedValue()
            if let tap = monitor.eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
        }
        return Unmanaged.passUnretained(event)
    }

    // Ignore our own synthesized events by the marker
    if event.getIntegerValueField(.eventSourceUserData) == kSwitcher3wEventMarker {
        return Unmanaged.passUnretained(event)
    }

    guard let userInfo else {
        return Unmanaged.passUnretained(event)
    }

    let monitor = Unmanaged<KeyboardMonitor>.fromOpaque(userInfo).takeUnretainedValue()
    if type == .keyDown { monitor.lastKeyDownUptime = ProcessInfo.processInfo.systemUptime }
    let replayed = event.getIntegerValueField(.eventSourceUserData) == kSwitcher3wReplayMarker
    MainStallWatch.shared.mark("key: callback type=\(type.rawValue)\(replayed ? " replayed" : "")")
    defer { MainStallWatch.shared.mark("key: callback done") }

    // A held key coming back. It is handled below like any key the user typed; afterwards the
    // hold is told the main thread has finished with it. The hop is queued behind anything the
    // handling itself queued (the word-boundary handler), so it arrives after a rewrite that this
    // key set off has begun. See `KeyHold.drain`.
    if event.getIntegerValueField(.eventSourceUserData) == kSwitcher3wReplayMarker, let hold = monitor.keyHold {
        defer { DispatchQueue.main.async { hold.acknowledgeReplay() } }
        return handleEvent(monitor: monitor, type: type, event: event)
    }
    return handleEvent(monitor: monitor, type: type, event: event)
}

private func handleEvent(monitor: KeyboardMonitor, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
    if type == .keyDown {
        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        let remote = SettingsManager.shared.remoteDesktopMode
        // Remote desktop: ignore key auto-repeat — Screen Sharing latency produces
        // false repeats (that same runaway repeat) that clutter the conversion buffer.
        if event.getIntegerValueField(.keyboardEventAutorepeat) != 0, remote {
            return Unmanaged.passUnretained(event)
        }
        // Remote desktop: Screen Sharing forwards characters as keyCode 0 + unicode payload.
        // We read the character itself — without it the buffer fills with keyCode 0 (= one character → runaway repeat).
        var forwardedChar: Character? = nil
        if remote, keyCode == 0 {
            var buf = [UniChar](repeating: 0, count: 4)
            var len = 0
            event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &len, unicodeString: &buf)
            if len >= 1, let scalar = UnicodeScalar(buf[0]) {
                forwardedChar = Character(scalar)
                if SettingsManager.shared.debugLogEnabled {
                    rslog("remote: forwarded char U+\(String(buf[0], radix: 16))")
                }
            }
        }
        monitor.handleKeyDown(keyCode: keyCode, flags: event.flags, char: forwardedChar)
    } else if type == .flagsChanged {
        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        if monitor.handleFlagsChanged(flags: event.flags, keyCode: keyCode) {
            return nil  // eat Caps Lock so the case doesn't switch
        }
    } else if type == .leftMouseDown || type == .rightMouseDown {
        monitor.resetBuffersOnClick()
    }

    return Unmanaged.passUnretained(event)
}

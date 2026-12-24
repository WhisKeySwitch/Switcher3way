import AppKit
import Switcher3wCore

/// Marks a held key on its way back to the document. The hold tap lets these through; the main
/// tap treats them as the user's typing, because that is what they are.
let kSwitcher3wReplayMarker: Int64 = 0x52555301

/// Holds the user's keys back while a word is being rewritten, and sends them on afterwards
/// (openspec/changes/hold-keys-during-rewrite). The rules are `HeldKeys` in the core; this is the
/// event tap that feeds it and the posting that drains it.
///
/// A second tap, not the main one. The main tap is listen-only so that the app is not in the
/// input path, and it lives on the main thread, which talks to other applications. This tap is
/// active, because only an active tap can stop a key, so it is in the input path of every app
/// while it is enabled. It is therefore enabled only for the length of a rewrite, capped at
/// `capSeconds`, and it runs on a thread of its own: nothing the main thread does can make it
/// slow. It sits at the head of the stream, so a key it swallows never reaches the main tap
/// (measured with `scripts/hold-tap-spike.swift`: swallowed keys unseen, replays seen in order,
/// enabling takes under 0.1 ms).
final class KeyHold: @unchecked Sendable {

    /// Rollback switch. False restores the abort-and-restore behaviour of 1.7.4 and earlier.
    static let enabled = true
    /// Longest the keyboard is ever held by one rewrite. No rewrite takes this long; a stuck one
    /// must not take the keyboard with it.
    static let capSeconds = 4.0
    /// How long a replayed key waits for the main thread to finish reacting to it before the
    /// next one is sent. See `drain`.
    private static let ackTimeout = 0.25
    /// Rollback switch for holding an Enter that ends a word (openspec/changes/
    /// convert-a-word-sent-with-enter). False restores the plain reset on Enter.
    static let holdsEnterAfterAWord = true
    /// Longest an Enter waits for its word's decision. Shorter than a rewrite's cap: the Enter
    /// usually sends a message, and the decision takes milliseconds (task 1.1 of the change).
    static let enterCapSeconds = 1.5
    /// Rollback switch for holding a Tab that ends a word the same way (decision 8 of the change).
    /// Separate from the Enter's, so either can be switched off alone. The user's setting
    /// (`SettingsManager.convertOnTab`, off by default) is asked as well.
    static let holdsTabAfterAWord = true
    /// Return and the numeric keypad's Enter.
    static let enterKeyCodes: Set<Int64> = [36, 76]
    static let tabKeyCode: Int64 = 48

    private let lock = NSLock()
    private var keys = HeldKeys<CGEvent>()          // guarded by lock
    private var tap: CFMachPort?                     // guarded by lock
    private var runLoop: CFRunLoop?
    private let drainQueue = DispatchQueue(label: "com.switcher3w.hold", qos: .userInteractive)
    private let ack = DispatchSemaphore(value: 0)
    /// The keys the tap holds when they end a word (Return, keypad Enter, Tab, as the settings
    /// allow). Empty when no word is being typed: the tap is not watching.   // guarded by lock
    private var watchedKeys: Set<Int64> = []
    private var enterWatch: Bool { !watchedKeys.isEmpty }
    /// Real key presses this tap let through since the watch began. A swallowed Enter never
    /// reaches the main tap, so the main thread is told about it directly; this count tells it
    /// whether the letters typed before the Enter have reached it yet.   // guarded by lock
    private var passedSinceWatch = 0
    /// Called on the main thread when an Enter (or a Tab) after a word has been swallowed, with how
    /// many key presses the main tap must have seen since the watch began before the word is
    /// complete, and whether the key was a Tab.
    var onEnterHeld: ((Int, Bool) -> Void)?

    /// Whether the hold's tap is enabled right now (it is only while a rewrite runs). Read by the
    /// health check's "tap found off" line; diagnostics only.
    var isTapEnabled: Bool {
        lock.lock(); defer { lock.unlock() }
        guard let tap else { return false }
        return CGEvent.tapIsEnabled(tap: tap)
    }

    /// nil when the tap cannot be created. The caller then rewrites as before, with abort-and-
    /// restore as the only protection.
    init?(location: CGEventTapLocation) {
        guard Self.enabled else { return nil }
        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
        guard let port = CGEvent.tapCreate(
            tap: location, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: keyHoldCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            logAlways("hold: could not create the tap — keys typed during a rewrite are not held")
            return nil
        }
        CGEvent.tapEnable(tap: port, enable: false)
        tap = port
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [weak self] in
            guard let self else { ready.signal(); return }
            self.lock.lock()
            let port = self.tap
            self.lock.unlock()
            guard let port else { ready.signal(); return }
            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            self.runLoop = CFRunLoopGetCurrent()
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "key-hold"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        rslog("hold: tap ready (disabled until a rewrite starts)")
    }

    // MARK: - Driven by the rewrite

    /// A rewrite is about to start: swallow the user's keys from now on. Call on the main thread,
    /// in the same step that schedules the rewrite, so that anything the main tap has not seen by
    /// the time the rewrite checks for real input is a key that got past before the hold.
    func beginRewrite() {
        lock.lock()
        let token = keys.beginRewrite()
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        lock.unlock()
        drainQueue.asyncAfter(deadline: .now() + Self.capSeconds) { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let expired = self.keys.expire(token)
            self.lock.unlock()
            guard expired else { return }
            logAlways("hold: a rewrite ran past \(Int(Self.capSeconds)) s — releasing the keyboard")
            self.drain()
        }
    }

    /// The rewrite is over (replaced and layout switched, or abandoned and put back): send the
    /// held keys on. A short settle first, so the application has taken the layout change.
    func endRewrite() {
        lock.lock()
        keys.endRewrite()
        lock.unlock()
        drainQueue.asyncAfter(deadline: .now() + 0.015) { [weak self] in self?.drain() }
    }

    /// The main thread has finished reacting to a replayed key, including starting a rewrite if
    /// that key finished a word.
    func acknowledgeReplay() {
        ack.signal()
    }

    // MARK: - Driven by the word being typed

    /// Watch for these keys while a word is being typed (empty: stop watching). Call on the main
    /// thread, which is where the word buffer lives. Turning the watch on enables the tap; turning
    /// it off disables it unless a hold is running, whose end disables it. Changing which keys are
    /// watched leaves the count alone: the word being typed is the same word.
    func setEnterWatch(_ keyCodes: Set<Int64>) {
        lock.lock()
        defer { lock.unlock() }
        guard keyCodes != watchedKeys else { return }
        let wasOn = enterWatch
        watchedKeys = keyCodes
        let on = enterWatch
        if on && !wasOn { passedSinceWatch = 0 }
        guard on != wasOn else { return }
        guard let tap else { return }
        if on { CGEvent.tapEnable(tap: tap, enable: true) }
        else if !keys.isHolding { CGEvent.tapEnable(tap: tap, enable: false) }
    }

    /// The word before a held Enter wants to be rewritten. False if the Enter has already been
    /// delivered (its limit passed), and then the word must be left as typed.
    func claimHeldEnter() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return keys.claimEnter()
    }

    /// The word before a held Enter has been decided, or abandoned: deliver the Enter, after the
    /// rewrite if one is running. Safe to call more than once and when no Enter is held.
    func releaseHeldEnter() {
        lock.lock()
        let released = keys.releaseEnter()
        lock.unlock()
        guard released else { return }
        drainQueue.async { [weak self] in self?.drain() }
    }

    /// Tear down with the main tap. Anything still held is sent on rather than lost.
    func shutdown() {
        lock.lock()
        watchedKeys = []
        keys.releaseEnter()
        keys.endRewrite()
        var rest: [CGEvent] = []
        while case .deliver(let e) = keys.next() { rest.append(e) }
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        tap = nil
        lock.unlock()
        for e in rest { post(e) }
        if let runLoop { CFRunLoopStop(runLoop) }
    }

    // MARK: - Delivery

    /// Sends held keys on, oldest first, until the queue is empty or a rewrite starts.
    ///
    /// Each key press waits for the main thread to acknowledge it before the next goes out. A
    /// replayed space can finish a word, and the rewrite of that word is started by the main
    /// thread some milliseconds later. Sent in a burst, the keys behind the space would be in the
    /// document before that rewrite began, and it would erase the wrong characters. The
    /// acknowledgement is queued behind the word-boundary handler, so by the time it arrives a
    /// rewrite, if there is one, has begun and `next` answers `.paused`.
    private func drain() {
        // How long the main thread took to acknowledge, for task 4.2 of convert-a-word-sent-with-
        // enter: a drain that ran into the ack timeout is a main thread that was busy. Diagnostics.
        let started = ProcessInfo.processInfo.systemUptime
        var slowestAck: TimeInterval = 0
        var ackTimeouts = 0
        while true {
            lock.lock()
            let next = keys.next()
            let count = keys.heldCount
            if case .finished = next, !enterWatch, let tap { CGEvent.tapEnable(tap: tap, enable: false) }
            lock.unlock()
            switch next {
            case .paused:
                return
            case .finished:
                // A count, never the keys: this log must not be able to reconstruct what was typed.
                if count > 0 {
                    let took = ProcessInfo.processInfo.systemUptime - started
                    let line = "hold: \(count) key event(s) held during a rewrite and sent on in "
                        + "\(Int((took * 1000).rounded())) ms, slowest acknowledgement "
                        + "\(Int((slowestAck * 1000).rounded())) ms, \(ackTimeouts) timed out"
                    if ackTimeouts > 0 { logAlways(line) } else { rslog(line) }
                }
                return
            case .deliver(let event):
                while ack.wait(timeout: .now()) == .success {}   // discard stale acknowledgements
                let waits = event.type == .keyDown || event.type == .flagsChanged
                post(event)
                if waits {
                    let t0 = ProcessInfo.processInfo.systemUptime
                    if ack.wait(timeout: .now() + Self.ackTimeout) == .timedOut { ackTimeouts += 1 }
                    slowestAck = max(slowestAck, ProcessInfo.processInfo.systemUptime - t0)
                }
                else { usleep(1_000) }
            }
        }
    }

    private func post(_ event: CGEvent) {
        event.setIntegerValueField(.eventSourceUserData, value: kSwitcher3wReplayMarker)
        event.post(tap: .cghidEventTap)
    }

    // MARK: - The tap

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            lock.lock()
            let holding = keys.isHolding
            let watching = enterWatch
            if holding || watching, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            lock.unlock()
            // "By user input" is also what the tap is told when this class switches it off after
            // a hold, which is every time. Only a disable that interrupts a hold, or a timeout,
            // is news.
            if holding || type == .tapDisabledByTimeout {
                logAlways("hold: tap disabled by macOS (\(type == .tapDisabledByTimeout ? "timeout" : "user input"))"
                          + (holding ? " while holding — re-enabled" : watching ? " while watching for Enter — re-enabled" : ""))
            }
            return Unmanaged.passUnretained(event)
        }
        let mark = event.getIntegerValueField(.eventSourceUserData)
        let own = mark == kSwitcher3wEventMarker || mark == kSwitcher3wReplayMarker
        lock.lock()
        defer { lock.unlock() }
        guard !own else { return Unmanaged.passUnretained(event) }
        if keys.isHolding {
            guard let copy = event.copy() else { return Unmanaged.passUnretained(event) }
            return keys.offer(copy, isOwn: false) ? nil : Unmanaged.passUnretained(event)
        }
        guard enterWatch, type == .keyDown else { return Unmanaged.passUnretained(event) }
        // Enter or Shift+Enter (or Tab, Shift+Tab when watched), pressed, not repeating. Command,
        // Control and Option chords are shortcuts (send, new line, Cmd+Tab, Ctrl+Tab); the main tap
        // drops the word for them as today.
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let isEnter = watchedKeys.contains(keyCode)
            && event.getIntegerValueField(.keyboardEventAutorepeat) == 0
            && event.flags.intersection([.maskCommand, .maskControl, .maskAlternate]).isEmpty
        guard isEnter, let copy = event.copy(), let token = keys.holdEnter(copy) else {
            passedSinceWatch += 1
            return Unmanaged.passUnretained(event)
        }
        // The copy keeps the event's flags, so a Shift released before delivery still gives
        // Shift+Enter; the Shift release itself is queued behind it.
        let expected = passedSinceWatch
        let isTab = keyCode == Self.tabKeyCode
        watchedKeys = []
        drainQueue.asyncAfter(deadline: .now() + Self.enterCapSeconds) { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let expired = self.keys.expireEnter(token)
            self.lock.unlock()
            guard expired else { return }
            logAlways(isTab ? "tab: no decision within \(Self.enterCapSeconds) s — delivering the Tab, word left as typed"
                            : "enter: no decision within \(Self.enterCapSeconds) s — delivering the Enter, word left as typed")
            self.drain()
        }
        let notify = onEnterHeld
        DispatchQueue.main.async { notify?(expected, isTab) }
        return nil
    }
}

private func keyHoldCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    return Unmanaged<KeyHold>.fromOpaque(userInfo).takeUnretainedValue().handle(type: type, event: event)
}

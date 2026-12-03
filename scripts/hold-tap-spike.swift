// Spike for openspec/changes/hold-keys-during-rewrite, task 1.2.
//
// Question: with a listen-only tap appended at the tail (the app's main tap) and an active tap
// inserted at the head on another thread (the proposed hold tap), does a key the head tap swallows
// stay invisible to the tail tap, and does a re-posted copy reach it, in order?
//
// It posts F19 (keycode 80), which no application acts on, so nothing is typed anywhere.
//   swift scripts/hold-tap-spike.swift
import AppKit
import ApplicationServices

let userMark: Int64 = 0x53335701      // stands in for "a real key": anything not ours
let replayMark: Int64 = 0x52555301
let f19: CGKeyCode = 80

final class State: @unchecked Sendable {
    let lock = NSLock()
    var holding = false
    var held: [CGEvent] = []
    var tailSaw: [String] = []
    func note(_ s: String) { lock.lock(); tailSaw.append(s); lock.unlock() }
}
let state = State()
let statePtr = Unmanaged.passUnretained(state).toOpaque()

guard AXIsProcessTrusted() else { print("NOT TRUSTED for Accessibility — run from a trusted terminal"); exit(1) }
let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)

// The app's main tap: listen-only, tail, main run loop.
guard let tail = CGEvent.tapCreate(tap: .cghidEventTap, place: .tailAppendEventTap, options: .listenOnly,
    eventsOfInterest: mask, callback: { _, type, event, info in
        let s = Unmanaged<State>.fromOpaque(info!).takeUnretainedValue()
        if event.getIntegerValueField(.keyboardEventKeycode) == 80 {
            let m = event.getIntegerValueField(.eventSourceUserData)
            s.note("\(type == .keyDown ? "down" : "up"):\(m == 0x52555301 ? "replay" : m == 0x53335701 ? "user" : "other")")
        }
        return Unmanaged.passUnretained(event)
    }, userInfo: statePtr) else { print("tail tap: could not create"); exit(1) }
CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tail, 0), .commonModes)
CGEvent.tapEnable(tap: tail, enable: true)

// The hold tap: active, head, its own thread, created disabled.
guard let head = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
    eventsOfInterest: mask, callback: { _, _, event, info in
        let s = Unmanaged<State>.fromOpaque(info!).takeUnretainedValue()
        guard event.getIntegerValueField(.keyboardEventKeycode) == 80,
              event.getIntegerValueField(.eventSourceUserData) != 0x52555301 else { return Unmanaged.passUnretained(event) }
        s.lock.lock(); defer { s.lock.unlock() }
        guard s.holding, let copy = event.copy() else { return Unmanaged.passUnretained(event) }
        s.held.append(copy)
        return nil
    }, userInfo: statePtr) else { print("head tap: could not create (active tap refused)"); exit(1) }
print("head (active) tap created with Accessibility=\(AXIsProcessTrusted()) listenAccess=\(CGPreflightListenEventAccess())")
CGEvent.tapEnable(tap: head, enable: false)
let ready = DispatchSemaphore(value: 0)
Thread {
    CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, head, 0), .commonModes)
    ready.signal()
    CFRunLoopRun()
}.start()
ready.wait()

func post(mark: Int64) {
    let src = CGEventSource(stateID: .hidSystemState); src?.userData = mark
    CGEvent(keyboardEventSource: src, virtualKey: f19, keyDown: true)?.post(tap: .cghidEventTap)
    CGEvent(keyboardEventSource: src, virtualKey: f19, keyDown: false)?.post(tap: .cghidEventTap)
}
func pump(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
func take() -> [String] { state.lock.lock(); defer { state.lock.unlock() }; let t = state.tailSaw; state.tailSaw = []; return t }

post(mark: userMark); pump(0.3)
print("1. hold off, key posted      → tail saw \(take())   (expect down:user, up:user)")

state.lock.lock(); state.holding = true; state.lock.unlock()
let t0 = Date(); CGEvent.tapEnable(tap: head, enable: true)
print(String(format: "   enabling the head tap took %.2f ms", Date().timeIntervalSince(t0) * 1000))
post(mark: userMark); post(mark: userMark); pump(0.3)
state.lock.lock(); let n = state.held.count; state.lock.unlock()
print("2. hold on, 2 keys posted    → tail saw \(take()), head holds \(n) event(s)   (expect [], 4)")

state.lock.lock(); let q = state.held; state.held = []; state.holding = false; state.lock.unlock()
for e in q { e.setIntegerValueField(.eventSourceUserData, value: replayMark); e.post(tap: .cghidEventTap); usleep(2_000) }
pump(0.3)
print("3. held events re-posted     → tail saw \(take())   (expect down,up,down,up as replay)")
CGEvent.tapEnable(tap: head, enable: false)
post(mark: userMark); pump(0.3)
print("4. head tap disabled again   → tail saw \(take())   (expect down:user, up:user)")

// Measurement for openspec/changes/archive/2026-12-25-convert-a-word-sent-with-enter, task 1.2.
//
// Question: what does it cost every keystroke to have the hold tap enabled in an "Enter only"
// mode while a word is being typed? That tap is active (only an active tap can stop a key), so
// while it is enabled every key passes through it before it reaches any application.
//
// Method. Two taps, set up the way the app sets up its own (`KeyHold.swift`, `KeyboardMonitor`):
//   - a listen-only tap appended at the tail, on the main run loop: it stands for "the key has
//     arrived downstream" and records, for each real key press, how long after the key's own
//     timestamp it got there;
//   - an active tap inserted at the head, on a thread of its own, whose callback does what the
//     "Enter only" mode would do for every key: read the key code and compare it with Return and
//     keypad Enter. It swallows nothing here, so typing is not disturbed.
// The head tap is switched off and on in alternating blocks of 25 key presses, so both phases see
// the same typing, the same apps and the same machine load. The difference between the phases is
// the cost of the tap. The time to switch the tap on or off is measured too, because the design
// enables it at the start of each word and disables it at the end.
//
// Only real key presses count: auto-repeat and posted events are skipped. The script records
// timings only, never which key was pressed (beyond "was it Enter", which it does not keep).
//
// Run from a terminal that has Accessibility and Input Monitoring, then type ordinary text
// anywhere (TextEdit is fine) until it says it is done, or press Ctrl-C to stop early:
//   swift scripts/enter-tap-cost.swift            # 200 key presses per phase
//   swift scripts/enter-tap-cost.swift 100        # 100 per phase
import AppKit
import ApplicationServices

setvbuf(stdout, nil, _IOLBF, 0)   // progress lines show at once, even through a pipe
let perPhase = CommandLine.arguments.count > 1 ? max(25, Int(CommandLine.arguments[1]) ?? 200) : 200
let blockSize = 25

/// Everything the tap callbacks use. They are C function pointers and cannot capture anything, so
/// constants and helpers live here as statics, and the actions they trigger are passed through the
/// `Results` object each callback receives.
enum K {
    static let returnKey: Int64 = 36, keypadEnter: Int64 = 76
    static let hidState = Int64(CGEventSourceStateID.hidSystemState.rawValue)
    static func nowNs() -> UInt64 { clock_gettime_nsec_np(CLOCK_UPTIME_RAW) }
    /// An event's timestamp is in `mach_absolute_time` ticks, not nanoseconds (one tick is 125/3 ns
    /// on Apple silicon). The first run compared it with nanoseconds and every latency read about
    /// 65 hours. Compare in ticks, convert the difference.
    static let timebase: mach_timebase_info_data_t = { var t = mach_timebase_info_data_t(); mach_timebase_info(&t); return t }()
    static func ticksToMs(_ ticks: Int64) -> Double { Double(ticks) * Double(timebase.numer) / Double(timebase.denom) / 1_000_000 }
    static func isRealPress(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.keyboardEventAutorepeat) == 0
            && event.getIntegerValueField(.eventSourceStateID) == hidState
    }
}

final class Results: @unchecked Sendable {
    let lock = NSLock()
    let perPhase: Int, blockSize: Int
    var setHead: (Bool) -> Void = { _ in }
    var finish: () -> Void = {}
    init(perPhase: Int, blockSize: Int) { self.perPhase = perPhase; self.blockSize = blockSize }
    var headOn = false
    var inBlock = 0
    var off: [Double] = []            // tail latency, ms, head tap disabled
    var on: [Double] = []             // tail latency, ms, head tap enabled
    var callback: [Double] = []       // time spent inside the head callback, ms
    var toggles: [Double] = []        // tapEnable call, ms
    var enterSeen = 0                 // Enter presses the head tap recognised (sanity check)
    var offNegative: [Double] = []    // latencies below zero, kept apart: the key's timestamp is
    var onNegative: [Double] = []     // later than the moment the tail tap saw it
    var implausible = 0               // latencies over a second
}
let results = Results(perPhase: perPhase, blockSize: blockSize)
let resultsPtr = Unmanaged.passUnretained(results).toOpaque()

guard AXIsProcessTrusted() else {
    print("This terminal is not trusted for Accessibility. Grant it (and Input Monitoring) and run again.")
    exit(1)
}
let mask: CGEventMask = 1 << CGEventType.keyDown.rawValue

// The head tap: active, head, own thread, created disabled. Its callback is the "Enter only" work.
guard let head = CGEvent.tapCreate(
    tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
    callback: { _, _, event, info in
        let started = K.nowNs()
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        if code == K.returnKey || code == K.keypadEnter {
            let r = Unmanaged<Results>.fromOpaque(info!).takeUnretainedValue()
            r.lock.lock(); r.enterSeen += 1; r.lock.unlock()
        }
        if K.isRealPress(event) {
            let r = Unmanaged<Results>.fromOpaque(info!).takeUnretainedValue()
            let spent = Double(K.nowNs() - started) / 1_000_000
            r.lock.lock(); r.callback.append(spent); r.lock.unlock()
        }
        return Unmanaged.passUnretained(event)
    }, userInfo: resultsPtr
) else {
    print("Could not create the active head tap. The terminal needs Accessibility (on macOS 27.3, added with Override System Protections).")
    exit(1)
}
CGEvent.tapEnable(tap: head, enable: false)
let ready = DispatchSemaphore(value: 0)
let headThread = Thread {
    CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, head, 0), .commonModes)
    ready.signal()
    CFRunLoopRun()
}
headThread.qualityOfService = .userInteractive
headThread.start()
ready.wait()

results.setHead = { enabled in
    let started = K.nowNs()
    CGEvent.tapEnable(tap: head, enable: enabled)
    let spent = Double(K.nowNs() - started) / 1_000_000
    results.lock.lock(); results.toggles.append(spent); results.headOn = enabled; results.lock.unlock()
}

// The tail tap: listen-only, tail, main run loop. It does the counting and the phase switching.
guard let tail = CGEvent.tapCreate(
    tap: .cghidEventTap, place: .tailAppendEventTap, options: .listenOnly, eventsOfInterest: mask,
    callback: { _, type, event, info in
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { return Unmanaged.passUnretained(event) }
        guard K.isRealPress(event) else { return Unmanaged.passUnretained(event) }
        let arrived = mach_absolute_time()
        let r = Unmanaged<Results>.fromOpaque(info!).takeUnretainedValue()
        let latency = K.ticksToMs(Int64(bitPattern: arrived &- event.timestamp))
        r.lock.lock()
        // A negative latency is kept apart and still counts toward the phase, so the typing is
        // shared out between the phases exactly as before.
        if latency < 0 {
            if r.headOn { r.onNegative.append(latency) } else { r.offNegative.append(latency) }
        } else if latency > 1000 {
            r.implausible += 1
        } else if r.headOn { r.on.append(latency) } else { r.off.append(latency) }
        let offCount = r.off.count + r.offNegative.count, onCount = r.on.count + r.onNegative.count
        r.inBlock += 1
        let switchNow = r.inBlock >= r.blockSize
        let perPhase = r.perPhase
        if switchNow { r.inBlock = 0 }
        let nextOn = !r.headOn
        let done = offCount >= perPhase && onCount >= perPhase
        let counts = (offCount, onCount)
        r.lock.unlock()
        if done { DispatchQueue.main.async { r.finish() }; return Unmanaged.passUnretained(event) }
        if switchNow {
            // Do not switch into a phase that is already full.
            let target = counts.0 >= perPhase ? true : counts.1 >= perPhase ? false : nextOn
            DispatchQueue.main.async { r.setHead(target) }
            print("  \(counts.0 + counts.1) presses: \(counts.0) with the tap off, \(counts.1) on")
        }
        return Unmanaged.passUnretained(event)
    }, userInfo: resultsPtr
) else {
    print("Could not create the listen-only tail tap. The terminal needs Input Monitoring.")
    exit(1)
}
CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tail, 0), .commonModes)
CGEvent.tapEnable(tap: tail, enable: true)

func percentile(_ xs: [Double], _ p: Double) -> Double {
    guard !xs.isEmpty else { return .nan }
    let s = xs.sorted()
    let rank = max(1, Int((p / 100 * Double(s.count)).rounded(.up)))   // nearest rank
    return s[min(rank, s.count) - 1]
}
func median(_ xs: [Double]) -> Double {
    guard !xs.isEmpty else { return .nan }
    let s = xs.sorted(), n = s.count
    return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
}
func f(_ x: Double) -> String { x.isNaN ? "—" : String(format: "%.3f", x) }

var finished = false
results.finish = {
    guard !finished else { return }
    finished = true
    CGEvent.tapEnable(tap: head, enable: false)
    CGEvent.tapEnable(tap: tail, enable: false)
    results.lock.lock(); defer { results.lock.unlock() }
    let off = results.off, on = results.on
    let offNeg = results.offNegative, onNeg = results.onNegative
    print("")
    print("Key presses counted: \(off.count + offNeg.count) with the head tap off, \(on.count + onNeg.count) with it on (blocks of \(blockSize)).")
    print("Negative latencies (timestamp later than arrival), kept out of the figures below:")
    print("  tap off   \(offNeg.count)  from \(f(offNeg.min() ?? .nan)) to \(f(offNeg.max() ?? .nan)) ms, median \(f(median(offNeg)))")
    print("  tap on    \(onNeg.count)  from \(f(onNeg.min() ?? .nan)) to \(f(onNeg.max() ?? .nan)) ms, median \(f(median(onNeg)))")
    print("Arrival at the tail tap after the key's timestamp, ms (\(off.count) off, \(on.count) on, non-negative only):")
    print("  tap off   median \(f(median(off)))  p90 \(f(percentile(off, 90)))  p99 \(f(percentile(off, 99)))  max \(f(off.max() ?? .nan))")
    print("  tap on    median \(f(median(on)))  p90 \(f(percentile(on, 90)))  p99 \(f(percentile(on, 99)))  max \(f(on.max() ?? .nan))")
    print("  on - off  median \(f(median(on) - median(off)))  p90 \(f(percentile(on, 90) - percentile(off, 90)))")
    print("Inside the head callback, ms: median \(f(median(results.callback)))  p90 \(f(percentile(results.callback, 90)))  max \(f(results.callback.max() ?? .nan))  (n=\(results.callback.count))")
    print("Switching the head tap on or off, ms: median \(f(median(results.toggles)))  max \(f(results.toggles.max() ?? .nan))  (n=\(results.toggles.count))")
    print("Enter presses the head tap recognised: \(results.enterSeen)")
    if results.implausible > 0 {
        print("WARNING: \(results.implausible) latencies were over a second: the event timestamp and the script's clock disagree, so the latencies above mean nothing.")
    }
    print("Gate (task 1.3): the tap may add at most 5 ms per key at the 90th percentile.")
    exit(0)
}

let sigint = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
signal(SIGINT, SIG_IGN)
sigint.setEventHandler { print("\nStopped early."); results.finish() }
sigint.resume()

print("Type ordinary text anywhere until \(perPhase) key presses have been counted in each phase (\(perPhase * 2) in all).")
print("The head tap switches every \(blockSize) presses; it starts off. Ctrl-C stops early and prints what it has.")
CFRunLoopRun()

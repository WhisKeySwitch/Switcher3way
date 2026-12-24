import Foundation

/// Reports when the main thread stops answering, and what it had last started.
///
/// The main event tap lives on the main run loop. When the main thread is busy for longer than
/// macOS allows, the tap is disabled and keys typed meanwhile are never seen, which is how a
/// letter went missing in the Enter-gap test of `convert-a-word-sent-with-enter` (task 4.2). The
/// health check notices the tap off afterwards; this says what the main thread was doing.
///
/// A background thread asks the main thread to answer every 100 ms. If no answer has come for
/// `threshold`, one line is written with the last step the main thread marked; another when it
/// answers again, with how long it was gone. Steps are marked with `mark(_:)` at the points worth
/// naming. Runs only while debug logging is on; diagnostics only.
final class MainStallWatch: @unchecked Sendable {
    static let shared = MainStallWatch()

    private let threshold: TimeInterval = 0.5
    private let lock = NSLock()
    private var step = "idle"
    private var stepSince: TimeInterval = 0
    private var lastAnswer: TimeInterval = ProcessInfo.processInfo.systemUptime
    private var pending = false
    private var reported = false
    private var thread: Thread?

    /// Name what the main thread is about to do. Cheap; call on the main thread.
    func mark(_ name: String) {
        let now = ProcessInfo.processInfo.systemUptime
        lock.lock()
        step = name
        stepSince = now
        lock.unlock()
    }

    func start() {
        guard thread == nil, SettingsManager.shared.debugLogEnabled else { return }
        let t = Thread { [weak self] in self?.run() }
        t.name = "com.switcher3w.stallwatch"
        t.qualityOfService = .utility
        thread = t
        t.start()
        rslog("stall: watching the main thread (threshold \(Int(threshold * 1000)) ms)")
    }

    private func run() {
        while true {
            Thread.sleep(forTimeInterval: 0.1)
            let now = ProcessInfo.processInfo.systemUptime
            lock.lock()
            let silent = now - lastAnswer
            let ask = !pending
            if ask { pending = true }
            var report: String?
            if pending, silent >= threshold, !reported {
                reported = true
                report = "stall: main thread not answering for \(ms(silent)) — last step \"\(step)\" "
                    + "started \(ms(now - stepSince)) ago"
            }
            lock.unlock()
            if let report { logAlways(report) }
            if ask {
                DispatchQueue.main.async { [weak self] in self?.answered() }
            }
        }
    }

    private func answered() {
        let now = ProcessInfo.processInfo.systemUptime
        lock.lock()
        let gone = now - lastAnswer
        let wasReported = reported
        let last = step
        lastAnswer = now
        pending = false
        reported = false
        lock.unlock()
        if wasReported {
            logAlways("stall: main thread answered again after \(ms(gone)) — last step \"\(last)\"")
        }
    }

    private func ms(_ s: TimeInterval) -> String { "\(Int((s * 1000).rounded())) ms" }
}

/// Times the named steps of one piece of main-thread work and writes one line for the lot:
/// `timing: <label> — layout switch 3 ms, status icon 1 ms, chip 412 ms (total 418 ms)`. Under
/// debug logging only, except that a total past 250 ms is written regardless, because that is
/// long enough to matter to the event tap. Marks each step for `MainStallWatch`.
struct StepTimer {
    let label: String
    private var parts: [(String, TimeInterval)] = []
    private let started = ProcessInfo.processInfo.systemUptime

    init(label: String) { self.label = label }

    mutating func run(_ name: String, _ body: () -> Void) {
        MainStallWatch.shared.mark("\(label): \(name)")
        let t0 = ProcessInfo.processInfo.systemUptime
        body()
        parts.append((name, ProcessInfo.processInfo.systemUptime - t0))
    }

    func finish() {
        MainStallWatch.shared.mark("idle")
        let total = ProcessInfo.processInfo.systemUptime - started
        let line = "timing: \(label) — "
            + parts.map { "\($0.0) \(Int(($0.1 * 1000).rounded())) ms" }.joined(separator: ", ")
            + " (total \(Int((total * 1000).rounded())) ms)"
        if total > 0.25 { logAlways(line) } else { rslog(line) }
    }
}

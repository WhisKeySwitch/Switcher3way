import AppKit
import ApplicationServices

/// What the app needs from macOS before it can work, per build flavour.
///
/// **Direct build:** two grants, Accessibility and Input Monitoring. Its keyboard monitor is a
/// listen-only event tap, which macOS gates under Input Monitoring.
///
/// **App Store build:** one grant, Accessibility — shown on macOS 27.0 to 27.2 as Privacy &
/// Security → Device Control and Data Access (see `AccessibilityPane` for 27.3). Its keyboard monitor is an *active* tap, which macOS gates under
/// that same grant, so the build never asks for Input Monitoring at all. Measured 2026-09-30 with a
/// sandboxed build granted only there: its active tap saw every real and posted keystroke, and
/// `CGPreflightListenEventAccess()` reported true although the app appeared nowhere in the Input
/// Monitoring list. App Review rejected the two-permission Store build under guideline 2.4.5(v)
/// for the Input Monitoring request (2026-09-28). The Store build requires macOS 27, where this was
/// measured; earlier versions were not tested.
@MainActor
enum Permissions {

    /// Whether this build asks the user for Input Monitoring.
    nonisolated static var asksForInputMonitoring: Bool {
        #if SWITCHER_APPSTORE
        return false
        #else
        return true
        #endif
    }

    /// Whether the keyboard monitor must be an active tap. The Store build always uses one, because
    /// that is what lets it work without Input Monitoring; the direct build uses one only when Caps
    /// Lock is the trigger, since that tap has to swallow the key.
    nonisolated static func needsActiveTap(capsLockTrigger: Bool) -> Bool {
        !asksForInputMonitoring || capsLockTrigger
    }

    /// Accessibility as far as the app's work is concerned: trusted, and able to type.
    ///
    /// From macOS 27.3 `AXIsProcessTrusted()` alone is not that. An app added to System & App
    /// Protection Override with **Choose Apps** reads as trusted, with any apps chosen or none,
    /// and macOS then drops every key event it posts. Measured 15 December 2026, TextEdit chosen
    /// and Notes not: the word was detected and the layout switched in both, the corrected word
    /// arrived in neither, the focused field was readable in TextEdit only (`AXError -25211` in
    /// Notes, so the password guard was blind there), and the active tap that holds keys during a
    /// rewrite could not be created. The app showed its conversion chip throughout. With
    /// **Override System Protections** all of it worked. What told the two apart:
    ///
    ///     Choose Apps                  accessibility=true postEvent=false
    ///     Override System Protections  accessibility=true postEvent=true
    ///
    /// So on 27.3 the grant counts only when events can be posted. Earlier versions keep the
    /// plain reading: nothing about them was measured, and they have no scoped grant.
    static var accessibility: Bool {
        guard AXIsProcessTrusted() else { return false }
        return accessibilityPane != .protectionOverride || canPostEvents
    }

    /// Trusted, but added with Choose Apps: the state above. The checklist says so in words,
    /// because "not granted" beside a switch that is on in System Settings explains nothing.
    static var accessibilityIsLimited: Bool {
        accessibilityPane == .protectionOverride && AXIsProcessTrusted() && !canPostEvents
    }

    /// Whether macOS will deliver events this process posts. The preflight is the documented
    /// question; a "no" is checked against the thing itself in case the preflight is cached per
    /// process like its Input Monitoring sibling. The check is the key-hold tap exactly: an
    /// active tap at the HID level, inserted at the head. That one failed in all three Choose
    /// Apps runs and succeeded in every run with the override. **A session-level tap does not
    /// tell them apart**: it was created under a Choose Apps grant (15 December 2026), and the
    /// checklist said "working" over an app that could not type. Asked at most every two
    /// seconds; the tap is disabled at once and never joins a run loop.
    static var canPostEvents: Bool {
        if CGPreflightPostEventAccess() { return true }
        if let last = lastProbe, Date().timeIntervalSince(last.at) < 2 { return last.result }
        let result = holdTapCanBeCreated()
        if result && !probeDisagreementLogged {
            probeDisagreementLogged = true
            logAlways("permissions: postEvent preflight says no but the key-hold tap can be created"
                      + " — treating the grant as full")
        }
        lastProbe = (Date(), result)
        return result
    }
    private static var lastProbe: (at: Date, result: Bool)?
    private static var probeDisagreementLogged = false

    private static func holdTapCanBeCreated() -> Bool {
        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(1 << CGEventType.keyDown.rawValue),
            callback: { _, _, event, _ in Unmanaged.passUnretained(event) }, userInfo: nil)
        else { return false }
        CGEvent.tapEnable(tap: tap, enable: false)
        CFMachPortInvalidate(tap)
        return true
    }

    /// Input Monitoring as far as this build is concerned. The Store build does not ask for it, so
    /// it is satisfied by definition there: its keyboard access comes with the Accessibility grant,
    /// and a missing grant is reported as Accessibility, never as a permission the user was never
    /// shown. The real preflight still goes into the log line.
    static var inputMonitoring: Bool {
        asksForInputMonitoring ? CGPreflightListenEventAccess() : true
    }

    /// Everything this build needs.
    static var allGranted: Bool { accessibility && inputMonitoring }

    /// One line for the log, naming what was checked in this flavour.
    static var logLine: String {
        asksForInputMonitoring
            ? "Permissions: accessibility=\(accessibility) inputMonitoring=\(CGPreflightListenEventAccess())"
              + " postEvent=\(CGPreflightPostEventAccess())"
              + (accessibilityIsLimited ? " — added with Choose Apps: cannot type, treated as not granted" : "")
            : "Permissions: accessibility=\(accessibility) (App Store build: no Input Monitoring request;"
              + " preflight reports \(CGPreflightListenEventAccess()))"
    }

    /// The Privacy & Security list that holds the Accessibility grant, by the name the running
    /// macOS gives it. The grant is the same TCC service throughout; what changed is where the
    /// user finds it and, from 27.3, what they have to choose there.
    enum AccessibilityPane: Equatable {
        /// "Accessibility": every version before 27.
        case accessibility
        /// "Device Control and Data Access": 27.0 to 27.2.
        case deviceControl
        /// "System & App Protection Override": 27.3 on. That update split the list in two and
        /// kept the name "Accessibility" for a second one that only lists apps with an
        /// Accessibility designation (screen readers, voice control), which this app is not. An
        /// app is added here with one of two buttons: "Choose Apps", macOS's default, or
        /// "Override System Protections", which this app needs. See `accessibility` for why.
        case protectionOverride

        static func on(_ version: OperatingSystemVersion) -> AccessibilityPane {
            if version.majorVersion < 27 { return .accessibility }
            if version.majorVersion == 27 && version.minorVersion < 3 { return .deviceControl }
            return .protectionOverride
        }
    }

    static var accessibilityPane: AccessibilityPane {
        .on(ProcessInfo.processInfo.operatingSystemVersion)
    }
}

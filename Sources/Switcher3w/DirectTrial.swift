#if SWITCHER_TRIAL
import AppKit
import Foundation
import Switcher3wLicence

/// Entitlement for the direct trial build: 14 days from the first launch, then conversion stops.
///
/// It has the same name and surface as the App Store build's `Purchases` (`entitlement`,
/// `onChange`, `start`) so the app's gates are one set of code for both. Buying happens on the
/// studio site, through Paddle; what comes back is a licence key, checked offline here
/// (`LicenceStore`, `Switcher3wLicence`). A key this build accepts makes it `.purchased` for good.
@MainActor
final class Purchases {
    static let shared = Purchases()

    static let trialDays = 14
    /// Where "Buy Switcher3Way…" goes. The studio site, until there is a purchase page.
    static let buyURL = URL(string: "https://ironmade.site/#switcher3way")!

    private(set) var entitlement: Entitlement = .unknown
    /// The licence behind `.purchased`, for the menu to say whose copy this is.
    private(set) var licence: Licence?

    /// Fires whenever the entitlement changes, so the menu and icon can redraw.
    var onChange: (() -> Void)?

    private var timer: Timer?

    private init() {}

    func start() {
        refresh()
        // The app runs for days at a time, and the count must move on its own: an "expired"
        // that only arrives after a relaunch would keep converting past day 14, and a stale
        // "3 days left" would be wrong on the menu.
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in
            MainActor.assumeIsolated { Purchases.shared.refresh() }
        }
    }

    func refresh() {
        let resolved = resolveEntitlement()
        guard resolved != entitlement else { return }
        entitlement = resolved
        rslog("purchases: entitlement = \(resolved)")
        onChange?()
    }

    private func resolveEntitlement() -> Entitlement {
        // A licence wins over the clock. The clock keeps counting underneath, so a key that stops
        // verifying (a build that trusts other keys) falls back to whatever the trial says.
        licence = LicenceStore.current()
        if licence != nil { return .purchased }
        let clock = TrialClock.direct
        guard let started = clock.startDate() else {
            clock.begin()
            return .trial(daysRemaining: Self.trialDays)
        }
        // Capped, so setting the Mac's clock back before the start cannot show more than 14 days.
        let left = min(Self.trialDays,
                       TrialClock.daysRemaining(trialDays: Self.trialDays, started: started))
        return left > 0 ? .trial(daysRemaining: left) : .expired
    }

    /// Checks and keeps a key the user entered; on success the entitlement becomes `.purchased`
    /// and the menu redraws.
    func enterLicence(_ input: String) -> Result<Licence, LicenceKeyFailure> {
        let result = LicenceStore.enter(input)
        if case .success = result { refresh() }
        return result
    }

    func openBuyPage() {
        NSWorkspace.shared.open(Self.buyURL)
    }
}
#endif  // SWITCHER_TRIAL

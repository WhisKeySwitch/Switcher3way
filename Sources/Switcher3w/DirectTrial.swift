#if SWITCHER_TRIAL
import AppKit
import Foundation

/// Entitlement for the direct trial build: 14 days from the first launch, then conversion stops.
///
/// It has the same name and surface as the App Store build's `Purchases` (`entitlement`,
/// `onChange`, `start`) so the app's gates are one set of code for both. There is no StoreKit
/// here and nothing to buy inside the app yet: when the trial is over, the menu says so and
/// offers a page to buy from, and this build stays off. A licence key or a paid build is a later
/// decision.
@MainActor
final class Purchases {
    static let shared = Purchases()

    static let trialDays = 14
    /// Where "Buy Switcher3Way…" goes. The studio site, until there is a purchase page.
    static let buyURL = URL(string: "https://ironmade.site/#switcher3way")!

    private(set) var entitlement: Entitlement = .unknown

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

    func openBuyPage() {
        NSWorkspace.shared.open(Self.buyURL)
    }
}
#endif  // SWITCHER_TRIAL

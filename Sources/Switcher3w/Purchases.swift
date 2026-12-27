#if SWITCHER_APPSTORE
import AppKit
import Foundation
import StoreKit

/// Purchases and entitlement for the App Store build. Compiled out of the direct build entirely —
/// that channel is free and stays free.
@MainActor
final class Purchases {
    static let shared = Purchases()

    /// The auto-renewable subscription. The original `…switcher3way.yearly` was created as a
    /// non-consumable by mistake and deleted; product IDs cannot be reused, hence `.sub.yearly`.
    static let yearlyID = "site.ironmade.switcher3way.sub.yearly"
    static let lifetimeID = "site.ironmade.switcher3way.lifetime"

    /// The trial runs in the app rather than as a StoreKit introductory offer. An offer would
    /// require the user to subscribe — payment details, confirmation sheet — before they had seen
    /// the app work once, which is a lot to ask for a utility at this price.
    static let trialDays = 14

    private(set) var entitlement: Entitlement = .unknown
    private(set) var products: [Product] = []

    /// Fires whenever the entitlement or the loaded products change, so the menu can redraw.
    var onChange: (() -> Void)?

    private var updatesTask: Task<Void, Never>?

    private init() {}

    // MARK: - Lifecycle

    func start() {
        // Transactions can arrive at any time — a purchase made on another Mac, a subscription
        // renewing, a refund. Listening for the lifetime of the process is what StoreKit expects.
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.refresh()
            }
        }
        Task { await refresh() }
        Task { await loadProducts() }
    }

    deinit { updatesTask?.cancel() }

    // MARK: - Entitlement

    func refresh() async {
        let resolved = await resolveEntitlement()
        guard resolved != entitlement else { return }
        entitlement = resolved
        rslog("purchases: entitlement = \(resolved)")
        onChange?()
    }

    private func resolveEntitlement() async -> Entitlement {
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            guard transaction.revocationDate == nil else { continue }
            if let expiry = transaction.expirationDate, expiry < Date() { continue }
            if transaction.productID == Self.lifetimeID || transaction.productID == Self.yearlyID {
                return .purchased
            }
        }
        // Nothing owned. Fall back to the trial clock.
        guard let started = TrialClock.appStore.startDate() else {
            // First run we have ever seen: start the clock now.
            TrialClock.appStore.begin()
            return .trial(daysRemaining: Self.trialDays)
        }
        let elapsed = Calendar.current.dateComponents([.day], from: started, to: Date()).day ?? 0
        let left = Self.trialDays - elapsed
        return left > 0 ? .trial(daysRemaining: left) : .expired
    }

    // MARK: - Products

    func loadProducts() async {
        do {
            let loaded = try await Product.products(for: [Self.yearlyID, Self.lifetimeID])
            // Cheapest first, so the purchase UI reads in a predictable order regardless of what
            // the store hands back.
            products = loaded.sorted { $0.price < $1.price }
            onChange?()
        } catch {
            // Offline, or the products are not yet approved. Not fatal: the app keeps working on
            // whatever entitlement it already resolved.
            rslog("purchases: product load failed — \(error.localizedDescription)")
        }
    }

    func product(for id: String) -> Product? { products.first { $0.id == id } }

    // MARK: - Buying

    enum PurchaseOutcome { case bought, cancelled, pending, failed(String) }

    /// The last purchase attempt, kept where `diagstore` can read it. A failed purchase otherwise
    /// leaves no trace a user or a developer can see: the sheet closes and the app looks unchanged,
    /// which is indistinguishable from the purchase never having been attempted. That ambiguity
    /// cost a full debugging cycle on a product ID that no longer existed.
    private static let lastOutcomeKey = "com.switcher3w.lastPurchaseOutcome"

    static var lastOutcomeDescription: String? {
        UserDefaults.standard.string(forKey: lastOutcomeKey)
    }

    private func record(_ outcome: String, product: Product) {
        let stamp = ISO8601DateFormatter().string(from: Date())
        UserDefaults.standard.set("\(stamp)  \(product.id)  \(outcome)", forKey: Self.lastOutcomeKey)
        rslog("purchases: \(product.id) → \(outcome)")
    }

    /// `confirmIn` is the window the sheet attaches to. Required here rather than optional: an
    /// LSUIElement app has no key window, and without one the call never returns at all.
    func purchase(_ product: Product, confirmIn window: NSWindow) async -> PurchaseOutcome {
        // Recorded BEFORE StoreKit is called, so that "never reached the purchase call" and
        // "called it and it never came back" leave different evidence. They look identical from
        // the outside: the menu closes and nothing else happens.
        record("attempting…", product: product)
        do {
            // macOS 15.2 added an explicit window parameter. Before that StoreKit uses the key
            // window, so the caller must have made one key — which show() does.
            let result: Product.PurchaseResult
            if #available(macOS 15.2, *) {
                result = try await product.purchase(confirmIn: window)
            } else {
                result = try await product.purchase()
            }
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refresh()
                    record("bought", product: product)
                    return .bought
                }
                // Signed by something that is not Apple. Do not grant anything.
                record("refused — could not be verified", product: product)
                return .failed("could not be verified")
            case .userCancelled:
                record("cancelled by user", product: product)
                return .cancelled
            case .pending:
                // Ask to Buy, or payment needing approval. The entitlement arrives later through
                // Transaction.updates; nothing to do but wait.
                record("pending — awaiting approval", product: product)
                return .pending
            @unknown default:
                record("unrecognised result", product: product)
                return .failed("unrecognised result")
            }
        } catch {
            record("failed — \(error.localizedDescription)", product: product)
            return .failed(error.localizedDescription)
        }
    }

    /// For the customer who already paid and is on a new Mac, or reinstalled.
    func restore() async {
        do {
            try await AppStore.sync()
            await refresh()
        } catch {
            rslog("purchases: restore failed — \(error.localizedDescription)")
        }
    }
}

#endif  // SWITCHER_APPSTORE

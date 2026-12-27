#if SWITCHER_APPSTORE || SWITCHER_TRIAL
import Foundation
import Security

/// What the user is currently allowed to do.
///
/// `unknown` is deliberately permissive. A paying customer locked out by a flaky network is a
/// worse outcome than someone getting a free session, and this app's failure mode is silence:
/// when it stops converting there is nothing on screen to explain why, so a wrong "expired" reads
/// as the app being broken.
enum Entitlement: Equatable {
    /// Inside the free trial, with this many whole days left.
    case trial(daysRemaining: Int)
    /// Paid — subscription or lifetime unlock. Which one does not matter to the rest of the app.
    /// Never reached in the direct trial build, which has no way to buy yet.
    case purchased
    /// Trial is over and nothing is active.
    case expired
    /// Could not be determined this launch. Treated as allowed; re-checked.
    case unknown

    var allowsConversion: Bool {
        switch self {
        case .trial, .purchased, .unknown: return true
        case .expired: return false
        }
    }
}

/// When the trial started.
///
/// Kept in the keychain so that deleting and reinstalling the app does not silently hand out a
/// fresh trial — the sandbox container goes with the app, the keychain item does not. Falls back
/// to defaults if the keychain refuses, which it can before a provisioning profile is embedded:
/// a trial that resets is a much smaller problem than a trial that never starts.
///
/// Each flavour has its own item. The direct trial build is a different app to the keychain from
/// the App Store build, and reading another app's item makes macOS ask the user for permission,
/// which at launch would look like the app wanting a password.
struct TrialClock {
    let service: String
    let account = "firstLaunch"
    let defaultsKey: String

    static let appStore = TrialClock(service: "site.ironmade.switcher3way.trial",
                                     defaultsKey: "com.switcher3w.trialStarted")
    static let direct = TrialClock(service: "site.ironmade.switcher3way.directtrial",
                                   defaultsKey: "com.switcher3w.directTrialStarted")

    func startDate() -> Date? {
        if let stamp = keychainRead(), let t = TimeInterval(stamp) {
            return Date(timeIntervalSince1970: t)
        }
        let stored = UserDefaults.standard.double(forKey: defaultsKey)
        return stored > 0 ? Date(timeIntervalSince1970: stored) : nil
    }

    func begin() {
        let now = Date().timeIntervalSince1970
        UserDefaults.standard.set(now, forKey: defaultsKey)
        keychainWrite(String(now))
        rslog("purchases: trial clock started")
    }

    /// Whole days left of `trialDays` counted from `started`, as of `now`. Pure, so it can be
    /// checked without waiting two weeks.
    static func daysRemaining(trialDays: Int, started: Date, now: Date = Date()) -> Int {
        let elapsed = Calendar.current.dateComponents([.day], from: started, to: now).day ?? 0
        return trialDays - elapsed
    }

    private func keychainRead() -> String? {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func keychainWrite(_ value: String) {
        let data = Data(value.utf8)
        var query = baseQuery()
        SecItemDelete(query as CFDictionary)
        query[kSecValueData as String] = data
        let status = SecItemAdd(query as CFDictionary, nil)
        if status != errSecSuccess {
            rslog("purchases: keychain write refused (\(status)) — using defaults")
        }
    }

    private func baseQuery() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }
}
#endif  // SWITCHER_APPSTORE || SWITCHER_TRIAL

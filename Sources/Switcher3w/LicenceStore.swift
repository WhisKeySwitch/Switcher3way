#if SWITCHER_TRIAL
import Foundation
import Security
import Switcher3wLicence

/// The Ed25519 public keys this build accepts licence keys from. Fixed at compile time on purpose:
/// a setting or a defaults value that chose the keys would let anyone trust the sandbox, where a
/// "purchase" takes a test card.
enum TrustedLicenceKeys {
    /// The live seller key, `licence/public-key-live.txt` in ironmade-site: the licence Worker at
    /// licence.ironmade.site signs every key sold through live Paddle with its private half.
    /// `build_app.sh` checks every trial binary for this string.
    static let live: [Data] = [Data(base64Encoded: "iJMYyCilU6yNCmU/Ld0UjdV58+QMttvmWI3D1EhJjNg=")!]

#if SWITCHER_LICENCE_SANDBOX
    /// Paddle sandbox, `licence/public-key-sandbox.txt` in ironmade-site. Compiled only into a
    /// sandbox build, so a plain trial binary cannot contain it whatever the optimiser does;
    /// `build_app.sh` checks the binary for this string.
    static let sandbox = Data(base64Encoded: "btWc/4ZO4+46uB6ShECrcJblUjRYrSHmhjpXByx3D3o=")!

    static var all: [Data] { live + [sandbox] }
#else
    static var all: [Data] { live }
#endif

    static var trustsSandbox: Bool {
#if SWITCHER_LICENCE_SANDBOX
        true
#else
        false
#endif
    }
}

/// Where an accepted key is kept: its own keychain item, so reinstalling does not lose it, with
/// defaults as the fallback, like `TrialClock`. The key is checked against the trusted keys every
/// time it is read; being stored proves nothing.
@MainActor
enum LicenceStore {
    private static let service = "site.ironmade.switcher3way.licence"
    private static let account = "key"
    private static let defaultsKey = "com.switcher3w.licenceKey"

    /// The licence from the stored key, if there is one and this build accepts it.
    static func current() -> Licence? {
        guard let stored = storedKey() else { return nil }
        switch LicenceKey.verify(stored, trusting: TrustedLicenceKeys.all) {
        case .success(let licence):
            return licence
        case .failure(let reason):
            // Kept, not deleted: a build that trusts its key again (the sandbox build, say) picks
            // it up. Logged without the key.
            logAlways("licence: stored key not accepted by this build (\(reason))")
            return nil
        }
    }

    /// Checks a key the user entered and keeps it if it is accepted.
    static func enter(_ input: String) -> Result<Licence, LicenceKeyFailure> {
        let result = LicenceKey.verify(input, trusting: TrustedLicenceKeys.all)
        switch result {
        case .success(let licence):
            save(LicenceKey.normalise(input))
            logAlways("licence: key accepted for \(licence.transaction), issued \(licence.issued)")
        case .failure(let reason):
            logAlways("licence: key refused (\(reason))")
        }
        return result
    }

    // MARK: - Storage

    private static func storedKey() -> String? {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
           let data = item as? Data, let key = String(data: data, encoding: .utf8) {
            return key
        }
        return UserDefaults.standard.string(forKey: defaultsKey)
    }

    private static func save(_ key: String) {
        UserDefaults.standard.set(key, forKey: defaultsKey)
        let data = Data(key.utf8)
        let status: OSStatus
        if SecItemCopyMatching(baseQuery() as CFDictionary, nil) == errSecSuccess {
            status = SecItemUpdate(baseQuery() as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        } else {
            var add = baseQuery()
            add[kSecValueData as String] = data
            status = SecItemAdd(add as CFDictionary, nil)
        }
        if status != errSecSuccess {
            logAlways("licence: keychain refused the key (OSStatus \(status)); kept in defaults only")
        }
    }

    private static func baseQuery() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }
}
#endif  // SWITCHER_TRIAL

import CryptoKit
import Foundation

/// A Switcher3Way licence, as read from a key that verified.
public struct Licence: Equatable, Sendable {
    /// The Paddle transaction the key was issued for (`txn_…`).
    public let transaction: String
    /// The buyer's email, as Paddle had it; nil if the seller could not read it.
    public let email: String?
    /// The day the key was issued, `YYYY-MM-DD` as written in the key.
    public let issued: String
}

/// Why a key was refused. Each one maps to something the user can do about it.
public enum LicenceKeyFailure: Error, Equatable, Sendable {
    /// Not the shape of a key at all: wrong text pasted.
    case notAKey
    /// The right shape, but no trusted key signed it: damaged in copying, edited, or forged.
    case invalidSignature
    /// Signed correctly, but for another product.
    case wrongProduct
    /// Signed correctly, but a format version this build does not understand.
    case unsupportedVersion
}

/// Checks a licence key offline.
///
///     S3W1-<payload>.<signature>
///     payload   = base64url(JSON) without padding:
///                 { "v": 1, "p": "switcher3way-mac", "t": "txn_…", "e": "…" | null, "i": "YYYY-MM-DD" }
///     signature = base64url(Ed25519 signature over the ASCII text of <payload>) without padding
///
/// The signature covers the payload's text as it stands in the key, so what was signed is exactly
/// what is checked and no JSON has to be re-encoded. The payload is decoded only after the
/// signature has passed: a forged payload is never parsed.
///
/// This type trusts nothing by itself. The caller passes the public keys, so which keys a build
/// accepts is decided where the build is configured, never by anything inside the key or here.
public enum LicenceKey {
    public static let product = "switcher3way-mac"
    public static let version = 1
    static let prefix = "S3W1-"

    /// Removes what an email client or a careless copy adds: leading and trailing whitespace, and
    /// spaces or line breaks inside a key wrapped across lines. Nothing else is forgiven.
    public static func normalise(_ input: String) -> String {
        String(input.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) })
    }

    /// `trusting` holds raw 32-byte Ed25519 public keys. A key passes if any one of them signed it.
    public static func verify(_ input: String, trusting publicKeys: [Data]) -> Result<Licence, LicenceKeyFailure> {
        let key = normalise(input)
        guard key.hasPrefix(prefix) else { return .failure(.notAKey) }
        let parts = key.dropFirst(prefix.count).split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let signature = base64URLDecode(String(parts[1])), signature.count == 64,
              base64URLDecode(String(parts[0])) != nil
        else { return .failure(.notAKey) }

        let signed = Data(parts[0].utf8)
        let trusted = publicKeys.compactMap { try? Curve25519.Signing.PublicKey(rawRepresentation: $0) }
        guard trusted.contains(where: { $0.isValidSignature(signature, for: signed) }) else {
            return .failure(.invalidSignature)
        }

        // Signed by a trusted key, so the payload is the seller's. Anything that does not read as
        // this product's version-1 licence is still refused rather than guessed at.
        guard let json = base64URLDecode(String(parts[0])),
              let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any]
        else { return .failure(.unsupportedVersion) }
        guard (object["v"] as? Int) == version else { return .failure(.unsupportedVersion) }
        guard (object["p"] as? String) == product else { return .failure(.wrongProduct) }
        guard let transaction = object["t"] as? String, let issued = object["i"] as? String else {
            return .failure(.unsupportedVersion)
        }
        return .success(Licence(transaction: transaction, email: object["e"] as? String, issued: issued))
    }

    /// base64url without padding, as the Worker writes it. Returns nil for anything else.
    static func base64URLDecode(_ s: String) -> Data? {
        guard !s.isEmpty, s.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
        else { return nil }
        var b64 = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        return Data(base64Encoded: b64)
    }
}

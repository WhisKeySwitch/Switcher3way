import CryptoKit
import Foundation
import XCTest
@testable import Switcher3wLicence

/// Keys in the format the licence Worker issues (`ironmade-site/licence`). The three fixed keys were
/// signed with the Paddle-sandbox signing key on 29 December 2026 for a made-up buyer, so the test
/// checks the Worker's real output against the real sandbox public key, not only a round trip of
/// this file's own encoder.
final class LicenceKeyTests: XCTestCase {

    /// `licence/public-key-sandbox.txt` in ironmade-site; also `TrustedLicenceKeys.sandbox`.
    static let sandboxPublicKey = Data(base64Encoded: "btWc/4ZO4+46uB6ShECrcJblUjRYrSHmhjpXByx3D3o=")!

    static let sandboxKey = "S3W1-eyJ2IjoxLCJwIjoic3dpdGNoZXIzd2F5LW1hYyIsInQiOiJ0eG5fMDFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWEiLCJlIjoiYnV5ZXJAZXhhbXBsZS5jb20iLCJpIjoiMjAyNi0xMi0yOSJ9.vG5yQQcKJppoA6RsebDWV6sP8qPbX-Gxqq8hNAwyrD2FoNAP6Wf57flb4oBuYFKv_n7xkrpLBU1EL1-Vx9YkCg"
    static let sandboxKeyOtherProduct = "S3W1-eyJ2IjoxLCJwIjoidmF1bHRlZC1tYWMiLCJ0IjoidHhuXzAxYmJiYmJiYmJiYmJiYmJiYmJiYmJiYmJiIiwiZSI6ImJ1eWVyQGV4YW1wbGUuY29tIiwiaSI6IjIwMjYtMTItMjkifQ.PxxWX6jS8yfWYS6ADEVEPd95BuZaVQKG0ppn2fcP8Xi1NBWrTGzkL2rCmCSOPfSSCu7Iz1HLV-sZ-K5Aa2bwDQ"
    static let sandboxKeyVersion2 = "S3W1-eyJ2IjoyLCJwIjoic3dpdGNoZXIzd2F5LW1hYyIsInQiOiJ0eG5fMDFjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2MiLCJlIjpudWxsLCJpIjoiMjAyNi0xMi0yOSJ9.Njm2xloFCS7iHSat5NTV-7mnw5d79G0FDOc2JYCEod1eLsllIlzw_YVr3n5hEJ9MduSUtmhzS0VfwgrSIRPjBw"

    private func verify(_ key: String, _ trusted: [Data] = [sandboxPublicKey]) -> Result<Licence, LicenceKeyFailure> {
        LicenceKey.verify(key, trusting: trusted)
    }

    // MARK: - Accepted

    func testAKeyIssuedBySandboxWorkerVerifies() {
        XCTAssertEqual(verify(Self.sandboxKey),
                       .success(Licence(transaction: "txn_01aaaaaaaaaaaaaaaaaaaaaaaa",
                                        email: "buyer@example.com", issued: "2026-12-29")))
    }

    func testAKeyWrappedByAnEmailClientVerifies() {
        let k = Self.sandboxKey
        let wrapped = "  " + k.prefix(70) + "\r\n" + k.dropFirst(70).prefix(70) + "\n " + k.dropFirst(140) + "\n"
        XCTAssertEqual(try verify(String(wrapped)).get().transaction, "txn_01aaaaaaaaaaaaaaaaaaaaaaaa")
    }

    func testAnyOneTrustedKeyIsEnough() {
        let other = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation
        XCTAssertNoThrow(try verify(Self.sandboxKey, [other, Self.sandboxPublicKey]).get())
    }

    func testANullEmailIsAccepted() throws {
        let signer = Curve25519.Signing.PrivateKey()
        let key = try Self.sign(#"{"v":1,"p":"switcher3way-mac","t":"txn_x","e":null,"i":"2026-12-29"}"#, with: signer)
        XCTAssertEqual(try verify(key, [signer.publicKey.rawRepresentation]).get().email, nil)
    }

    // MARK: - Refused

    func testAChangedPayloadIsRefused() {
        var chars = Array(Self.sandboxKey)
        let i = 10
        chars[i] = chars[i] == "A" ? "B" : "A"
        XCTAssertEqual(verify(String(chars)), .failure(.invalidSignature))
    }

    func testAChangedSignatureIsRefused() {
        var k = Self.sandboxKey
        let last = k.removeLast()
        k.append(last == "A" ? "B" : "A")
        XCTAssertEqual(verify(k), .failure(.invalidSignature))
    }

    func testAKeyCutShortIsRefused() {
        XCTAssertEqual(verify(String(Self.sandboxKey.dropLast(5))), .failure(.notAKey))
    }

    /// What a build without `SWITCHER_LICENCE_SANDBOX` does with a sandbox key.
    func testASandboxKeyIsRefusedByABuildThatDoesNotTrustTheSandbox() {
        let live = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation
        XCTAssertEqual(verify(Self.sandboxKey, [live]), .failure(.invalidSignature))
        XCTAssertEqual(verify(Self.sandboxKey, []), .failure(.invalidSignature))
    }

    func testAKeyForAnotherProductIsRefused() {
        XCTAssertEqual(verify(Self.sandboxKeyOtherProduct), .failure(.wrongProduct))
    }

    func testALaterFormatVersionIsRefused() {
        XCTAssertEqual(verify(Self.sandboxKeyVersion2), .failure(.unsupportedVersion))
    }

    func testTextThatIsNotAKeyIsRefused() {
        for text in ["", "hello", "S3W1-", "S3W1-abc", "S3W1-abc.def.ghi", "S3W2-" + Self.sandboxKey.dropFirst(5),
                     "txn_01aaaaaaaaaaaaaaaaaaaaaaaa", "S3W1-ab+c.de/f"] {
            XCTAssertEqual(verify(String(text)), .failure(.notAKey), text)
        }
    }

    /// A payload the trusted key signed but that is not JSON is refused, not guessed at.
    func testASignedPayloadThatIsNotJSONIsRefused() throws {
        let signer = Curve25519.Signing.PrivateKey()
        let key = try Self.sign("not json", with: signer)
        XCTAssertEqual(verify(key, [signer.publicKey.rawRepresentation]), .failure(.unsupportedVersion))
    }

    // MARK: - Helpers

    static func sign(_ json: String, with signer: Curve25519.Signing.PrivateKey) throws -> String {
        let body = b64url(Data(json.utf8))
        return "S3W1-\(body).\(b64url(try signer.signature(for: Data(body.utf8))))"
    }

    static func b64url(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}

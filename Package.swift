// swift-tools-version: 6.0
import PackageDescription
import Foundation

// Two flavours from one source, selected by the environment:
//
//   swift build                      → direct build (unsandboxed, Developer ID, self-updating)
//   SWITCHER_APPSTORE=1 swift build  → App Store build (sandboxed, no updater)
//   SWITCHER_TRIAL=1 swift build     → direct trial build (as direct, no updater, 14-day trial)
//
// This mirrors the Windows port's `-p:Packaged=true`, for the same reason: a second target
// would duplicate the packaging and the two copies would drift.
//
// The condition is applied to the EXECUTABLE ONLY. Switcher3wCore must compile identically in
// both flavours — if detection could differ between them, a conversion correct in one build
// could be wrong in the other, and no test would catch it.
let appStoreFlavour = ProcessInfo.processInfo.environment["SWITCHER_APPSTORE"] == "1"
let trialFlavour = ProcessInfo.processInfo.environment["SWITCHER_TRIAL"] == "1"
// SWITCHER_LICENCE_SANDBOX=1 makes a trial build also trust licence keys signed for Paddle's
// SANDBOX, where anyone can "buy" with a test card. For testing only: nothing published sets it,
// and it is compile-time so that no setting can switch it on (TrustedLicenceKeys.swift).
let licenceSandbox = ProcessInfo.processInfo.environment["SWITCHER_LICENCE_SANDBOX"] == "1"
let executableSwiftSettings: [SwiftSetting] =
    (appStoreFlavour ? [.define("SWITCHER_APPSTORE")] :
     trialFlavour ? [.define("SWITCHER_TRIAL")] : [])
    + (licenceSandbox ? [.define("SWITCHER_LICENCE_SANDBOX")] : [])

let package = Package(
    name: "Switcher3w",
    platforms: [.macOS(.v13)],
    products: [
        // The decision core as a library, so another package can depend on it and there stays one
        // copy of the rules. Used by the input-method product (WhisKeySwitch/switcher3way-input-method).
        .library(name: "Switcher3wCore", targets: ["Switcher3wCore"]),
        .library(name: "Switcher3wLicence", targets: ["Switcher3wLicence"]),
        .executable(name: "Switcher3w", targets: ["Switcher3w"]),
    ],
    targets: [
        // The platform-independent decision logic: soft gates, N-way evaluation, phrase tracking.
        // Foundation only — no AppKit, no Carbon — so it is assertable without the app, its
        // permissions, or whichever layouts and dictionaries the machine happens to have.
        .target(
            name: "Switcher3wCore",
            path: "Sources/Switcher3wCore"
        ),
        // Offline licence-key checking for the trial build: Foundation and CryptoKit. Kept out of
        // the decision core, which has nothing to do with licences. It trusts no key of its own;
        // the app passes the public keys it was built to trust.
        .target(
            name: "Switcher3wLicence",
            path: "Sources/Switcher3wLicence"
        ),
        .executableTarget(
            name: "Switcher3w",
            dependencies: ["Switcher3wCore", "Switcher3wLicence"],
            path: "Sources/Switcher3w",
            swiftSettings: executableSwiftSettings,
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("WebKit"),
            ]
        ),
        .testTarget(
            name: "Switcher3wCoreTests",
            dependencies: ["Switcher3wCore"],
            path: "Tests/Switcher3wCoreTests"
        ),
        .testTarget(
            name: "Switcher3wLicenceTests",
            dependencies: ["Switcher3wLicence"],
            path: "Tests/Switcher3wLicenceTests"
        ),
    ]
)

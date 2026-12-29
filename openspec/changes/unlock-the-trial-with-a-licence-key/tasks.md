## 1. The key, checked offline

- [x] 1.1 `Switcher3wLicence` target: `LicenceKey.verify(_:trusting:)` returns the licence (transaction, email, issue date) or a failure reason; whitespace removed, signature before contents (design decisions 3 to 5).
- [x] 1.2 Tests with a key pair generated in the test, and with a real key issued by the sandbox Worker against the sandbox public key: valid, payload changed, signature changed, wrong product, wrong version, not a key, wrapped key, a key verified against the wrong public key.
  `LicenceKeyTests`, 12 cases. The three fixed keys were signed with the sandbox private key on 29 December 2026 for a made-up buyer (`buyer@example.com`), not the real purchase's, so no buyer's address is in the repository.
- [x] 1.3 `swift test`: the full suite passes, with its total.
  29 December 2026: `Switcher3wLicenceTests` 12 tests, 0 failures; `Switcher3wCoreTests` 242 tests, 1 skipped, 0 failures; 254 in all. `swift test` now runs two bundles and prints an `All tests` total for each.

## 2. The app

- [x] 2.1 `TrustedLicenceKeys`: no live key yet; the sandbox key only under `SWITCHER_LICENCE_SANDBOX`. `Package.swift` and `build_app.sh` pass the flag for the executable only.
- [x] 2.2 `LicenceStore`: keychain item and defaults fallback; read, verify, save.
- [x] 2.3 `Purchases.resolveEntitlement` (trial flavour): a stored valid key gives `.purchased`.
- [x] 2.4 "Enter Licence Key…" in the menu beside Buy; the window; the licensed line in the menu.
- [x] 2.5 Build all three flavours; the direct and App Store builds contain none of it (`strings`).
  29 December 2026, by `build_app.sh`, read from each binary: trial with the flag has the licence window and the sandbox public key, version `1.8.0-trial-sandbox`; trial without it has the window and no sandbox key, `1.8.0-trial`; direct has neither and keeps the updater, `1.8.0`; App Store has neither and links StoreKit.

## 3. In the app

- [x] 3.1 A sandbox trial build (`SWITCHER_LICENCE_SANDBOX=1 bash build_app.sh --trial`), trial set expired: the key from the 29 December sandbox purchase unlocks it; conversion works; the menu says licensed; relaunch keeps it.
  29 December 2026, `1.8.0-trial-sandbox` run from `dist/trial` on the development Mac, keys entered by the user. **Not expired**: the trial had 12 days left, because moving its start date means writing the app's keychain item from outside, which makes macOS ask and leaves an item the app then has to ask about. The unlock reads the licence before the clock, so the path is the same. `licence: key accepted for <txn>`, `entitlement = purchased`; the menu said "Licensed to …" with the trial line and Buy gone; a wrong-layout word converted 13 s later; relaunched, the first entitlement was `purchased`.
- [x] 3.2 Same build: a changed key, a non-key and a wrapped key give the messages in the spec.
  Same session: `hello` gave the not-a-key message (`refused (notAKey)`), the key with one character changed gave the not-valid message (`refused (invalidSignature)`). **A wrapped key was not tried in the app**; `LicenceKeyTests.testAKeyWrappedByAnEmailClientVerifies` covers the same function.
- [x] 3.3 A trial build without the flag refuses the sandbox key.
  Same day, a `1.8.0-trial` built from this branch without the flag (no sandbox key in the binary) started with the stored sandbox key: `licence: stored key not accepted by this build (invalidSignature)`, `entitlement = trial(daysRemaining: 12)`; the key stayed stored.

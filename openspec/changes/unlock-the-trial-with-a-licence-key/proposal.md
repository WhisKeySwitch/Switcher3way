## Why

The Mac build is a 14-day trial (1.8.0-trial, 27 December 2026) with nothing that can be bought or
unlocked: when the trial ends the menu offers "Buy Switcher3Way…", which opens a page, and the app
stays off. Paddle can now sell the licence. On 29 December 2026 a sandbox purchase from
ironmade.site (draft PRs #1 and #2 in `WhisKeySwitch/ironmade-site`) issued a signed key, showed it
on the page and emailed it. The app has no way to take that key.

The key was designed to be checked offline: `S3W1-<base64url(JSON)>.<base64url(Ed25519 signature)>`,
signed by the seller, verified with a public key built into the app. That keeps the trial build's
promise that it talks to no server, and it is the suggestion already on file in CLAUDE.md.

## What Changes

- **A licence key unlocks the trial build.** "Enter Licence Key…" in the menu, beside Buy, while the
  trial runs and after it ends. A window takes the key, checks it, and says plainly what is wrong
  with one that fails. A valid key makes the entitlement `.purchased`: conversion works for good, the
  trial lines and Buy leave the menu, and the menu says who it is licensed to.
- **The key is checked offline, every launch.** A new library target, `Switcher3wLicence`
  (Foundation and CryptoKit), parses and verifies a key against public keys it is given. It holds no
  key of its own, and it is unit-tested. The detection core is untouched.
- **The app decides which public keys it trusts, at compile time.** A shipped build trusts only the
  live signing key. The sandbox key, under which anyone can "buy" with a test card, is trusted only
  in a build made with `SWITCHER_LICENCE_SANDBOX=1`, which nothing that is published sets. A settings
  value or a defaults key would let a user switch the sandbox on; a compile-time flag cannot be.
- **The key is kept in the keychain**, in its own item, with defaults as the fallback, like the
  trial clock, so reinstalling does not lose it. The stored key is checked again at every launch,
  never trusted because it was stored.

## Capabilities

### New Capabilities
- `licence-keys`: entering, checking and keeping a licence key in the Mac trial build, and the
  entitlement it gives.

## Impact

- `Package.swift`: the `Switcher3wLicence` library and its test target; the executable depends on
  it; `SWITCHER_LICENCE_SANDBOX` read for the executable only.
- `Sources/Switcher3wLicence/LicenceKey.swift` (new), `Tests/Switcher3wLicenceTests/` (new).
- `Sources/Switcher3w/DirectTrial.swift`: a stored valid key resolves to `.purchased`.
- `Sources/Switcher3w/LicenceStore.swift` and `LicenceWindowController.swift` (new); the menu in
  `AppDelegate.swift`.
- `build_app.sh`: passes `SWITCHER_LICENCE_SANDBOX` through, and says so in its output.
- Trial flavour only. The direct and App Store builds compile none of the app-side code.
- English strings only, like the rest of the trial and App Store flavours.
- **Not in this change:** the live key pair (the live build cannot be unlocked until there is one),
  deactivating a key, limits on how many Macs one key serves, and revocation. A key shared publicly
  works on any Mac; the email in it names who shared it. Accepted, like the trial's own limits.

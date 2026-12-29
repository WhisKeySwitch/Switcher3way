## Context

The licence Worker (`licence.ironmade.site`, `WhisKeySwitch/ironmade-site` PR #2) issues one key per
paid Paddle transaction:

```
S3W1-<payload>.<signature>
payload   = base64url(JSON), no padding
            { "v": 1, "p": "switcher3way-mac", "t": "<txn_…>", "e": "<email or null>", "i": "YYYY-MM-DD" }
signature = base64url(Ed25519 signature over the ASCII text of <payload>), no padding
```

The signature covers the base64url text, not the decoded JSON, so verification needs no JSON
canonicalisation: the bytes signed are the bytes in the key. The sandbox public key is
`licence/public-key-sandbox.txt` there (raw 32 bytes, base64); the sandbox private key is outside
any repository.

## Decisions

1. **A library target of its own, not the detection core.** `Switcher3wCore` is the decision core,
   shared with the input-method product, and must compile identically in every flavour; licence
   checking is none of its business. `Switcher3wLicence` is Foundation plus CryptoKit, has its own
   tests, and takes the trusted public keys as an argument: it cannot be made to trust a key by
   anything inside it.

2. **Trusted keys are chosen at compile time.** `TrustedLicenceKeys` in the executable lists the
   live public key (none yet) and, under `#if SWITCHER_LICENCE_SANDBOX`, the sandbox one. A sandbox
   key accepted by a published build would be a free licence for anyone with Paddle's test card.

3. **Verification order: shape, signature, then contents.** The JSON is not decoded until the
   signature has passed, so a forged payload is never parsed. A key that passes the signature must
   then have `v == 1` and `p == "switcher3way-mac"`; anything else is refused as "not a key for this
   app" (a later product signed with the same key must not unlock this one).

4. **Lenient input, strict key.** What the user pastes is trimmed, and whitespace and line breaks
   inside it are removed (an email client may wrap a 216-character line). Nothing else is forgiven.

5. **Failure reasons the user can act on.** `notAKey` (no `S3W1-` shape: "That doesn't look like a
   Switcher3Way licence key"), `invalidSignature` (shape right, signature wrong: "This key is not
   valid. Check that it was copied whole"), `wrongProduct`, `unsupportedVersion`. Each is logged with
   `logAlways` and never with the key.

6. **Stored like the trial clock.** Keychain item `site.ironmade.switcher3way.licence`, account
   `key`, defaults `com.switcher3w.licenceKey` as the fallback. The key is not a secret in the usual
   sense: it is checked against the public key wherever it is, so copying it from defaults gains
   nothing a copy from the email does not.

7. **Checked at every launch and on entry, not on a timer.** There is no expiry and no revocation,
   so nothing changes while the app runs. A stored key that no longer verifies (the trusted keys
   changed between builds) is ignored, logged, and left in place, so a build that trusts it again
   picks it up.

8. **`.purchased` wins over the trial clock.** `resolveEntitlement` asks the licence store first.
   The clock keeps running underneath; removing the key brings back whatever the clock says.

## Risks

- **No live key yet.** A published trial build with this change trusts nothing and cannot be
  unlocked. That is correct until the live pair exists; the live public key goes into
  `TrustedLicenceKeys` before a build is published for sale.
- **Sharing.** A key works on any Mac and is not revocable. Measured nothing; accepted.

# Licensing, anti-tamper and honest limits

## What is enforced
- **Payments** are verified server-side only: `verify-payment` and `chapa-webhook` call Chapa's
  verify API with the secret key (never in Dart) and require `success`, matching `tx_ref`, ETB,
  and amount ≥ price before `mark_license_paid`. The webhook HMAC is checked too.
- **One device per license**: `activate_license` locks the row (`SELECT … FOR UPDATE`), so
  concurrent activations bind exactly one device (tested with 12 parallel connections).
- **No client writes**: the anon key cannot read licenses or call licensing functions (RLS +
  `REVOKE EXECUTE`); only Edge Functions (service role) and admins can.
- **Offline proof** is an Ed25519-signed receipt `{license, device, issued, expires}`; the app
  embeds only the public key. Editing storage or copying it to another phone fails verification
  or the device check.
- **Device id** = SHA-256 of Android's per-app SSAID (stable across reinstalls on Android 8+),
  stored in Keystore-backed encrypted storage. Backups/device-transfer are disabled.
- **Trial/clock**: trial start and a "last seen" timestamp are stored securely; moving the
  clock backwards locks the app until it re-verifies online.
- **Brute force**: activation is rate-limited per device and per IP (20 invalid codes/hour);
  codes are 8 random characters (~8.5 × 10¹¹ combinations).
- **Release builds** use R8 minification + resource shrinking and Dart `--obfuscate`.

## Honest limits
- A determined attacker can decompile and **repack** the APK to remove the paywall. Obfuscation
  only raises the cost; no client-side check can stop this. Mitigations: distribute only through
  the official channel with published SHA-256 checksums, and keep valuable/new content in
  server-delivered content packs.
- **Rooted** phones can read app storage and hook the runtime.
- A factory reset on Android < 8, or a changed app-signing key, changes the device id → use the
  admin transfer flow.
- Offline phones keep working until the receipt expires (`OFFLINE_GRACE_DAYS`, default 7), even
  if the license was revoked meanwhile.
- Uninstall/reinstall restarts the 60 s trial (by design it is tiny).
- Content in the APK is readable by anyone who unzips it; the paywall protects convenience,
  not secrecy.

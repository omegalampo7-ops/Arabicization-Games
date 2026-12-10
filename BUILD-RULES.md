# Build rules (mandatory)

These are hard requirements for every APK built in this repository. A build that breaks one of them does not get published, even if the translation itself is correct.

## 1. Never compress `resources.arsc`

`resources.arsc` must be **stored** (compression method 0) and 4-byte aligned. Android 11+ (targetSdk 30+) refuses to install an APK whose `resources.arsc` is deflated: the install fails with `INSTALL_PARSE_FAILED_RESOURCES_ARSC_COMPRESSED`, and the user sees only "App not installed".

This cannot be caught by string-level verification of the translation bundle. It only shows up at install time, which is exactly when a real user finds it.

## 2. Preserve the original entry compression when repacking

When rebuilding an APK by replacing a file inside it, copy each entry's original compression method from the source APK. Do not re-deflate everything. Some entries (`resources.arsc`, native `.so` libraries) must keep the method the original build used.

## 3. Order of operations

1. Repack, preserving per-entry compression.
2. `zipalign -p 4 unsigned.apk aligned.apk`
3. `apksigner sign --ks <keystore> ...`
4. `zipalign -c -p 4 signed.apk` must pass.
5. `apksigner verify --print-certs signed.apk` must pass.

## 4. One signing key, forever

Every published build is signed with the same key: **ARABIFY release**. The keystore lives in the vault only. Never keep a copy on disk, and never sign with a second key: a different key means existing users cannot update without uninstalling, which loses their saved game data.

## 5. Verify before publishing

Before a build goes live, confirm:

- the bundle inside the APK has the expected key count and hash;
- the bundle loads through the game's own string loader (libGDX `I18NBundle`) with zero failures;
- `resources.arsc` is stored, not deflated;
- the signature verifies and matches the expected certificate.

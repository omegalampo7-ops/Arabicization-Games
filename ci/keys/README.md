# Release key 2026 (CN=Lampo Build 2026)

The Android signing key for the Mindustry Arabic releases, from 0.4.8 on.

Certificate SHA-256 (what the build checks, and what anyone can verify against an APK):

    E7792289248322 95D92C89093187CC03C4BF120DA260F7ABB0447B4AC44EA332

(no spaces: `e779228924832295d92c89093187cc03c4bf120da260f7abb0447b4ac44ea332`)

RSA 4096, alias `mindustry`, valid 2026-12-12 to 2054-12-12.

Why a new key: the 0.4.5 key (`762e…`) is not on any machine and not in the
Actions cache; 0.4.6 was signed with a different local key (`3a00…`) whose
keystore is also gone. Nothing could update anything, so 0.4.8 starts a new
line. **Anyone with 0.4.6 installed must uninstall it once before installing
0.4.8**; Android refuses an update signed by a different key.

## Where the key lives

1. Instinct's vault (password + the keystore as base64).
2. Here, encrypted: `mind-release-2026.tgz.enc` (AES-256-CBC) with its AES key
   wrapped by `escrow-pub.pem` (RSA-OAEP-SHA256) as `mind-release-2026.aes.enc`.
   The private half of that RSA key is held outside GitHub. To recover:

       openssl pkeyutl -decrypt -inkey escrow-private.pem -in mind-release-2026.aes.enc \
         -out aes.key -pkeyopt rsa_padding_mode:oaep -pkeyopt rsa_oaep_md:sha256
       openssl enc -d -aes-256-cbc -pbkdf2 -in mind-release-2026.tgz.enc -pass file:aes.key | tar xz

3. A copy on the user's own storage (`/downloads/mind-release-2026.jks` and the
   password file next to it).

Never commit the keystore or its password in the clear.

#!/usr/bin/env bash
# Refuse any release whose signer is not the one fixed release key.
#
# Usage: ci/check-signing-key.sh path/to/app.apk
#
# Reads the expected certificate fingerprint from ci/expected-signer-sha256.txt
# and compares it with the certificate inside the APK. Exit 1 on a mismatch, so
# a build signed with a different key never reaches a release.
set -euo pipefail
apk="${1:?usage: ci/check-signing-key.sh path/to/app.apk}"
here="$(cd "$(dirname "$0")" && pwd)"
expected="$(tr -d '[:space:]' < "$here/expected-signer-sha256.txt")"

if command -v apksigner >/dev/null 2>&1; then
  got="$(apksigner verify --print-certs "$apk" | sed -n 's/^Signer #1 certificate SHA-256 digest: //p' | head -n1 | tr -d '[:space:]')"
else
  got="$(keytool -printcert -jarfile "$apk" | sed -n 's/.*SHA256: *//p' | head -n1 | tr -d '[:space:]')"
fi

if [ -z "$got" ]; then
  echo "no signer certificate found in $apk" >&2
  exit 1
fi
if [ "$got" != "$expected" ]; then
  echo "SIGNER MISMATCH" >&2
  echo "  apk      : $apk" >&2
  echo "  signer   : $got" >&2
  echo "  expected : $expected" >&2
  echo "A different key forces every installed copy to uninstall first. Do not publish this build." >&2
  exit 1
fi
echo "signer ok: $got"

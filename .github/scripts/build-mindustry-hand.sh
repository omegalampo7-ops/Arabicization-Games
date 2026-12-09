#!/usr/bin/env bash
# Build Mindustry from source with the hand Arabic catalogue in place.
#
# Mindustry is GPL-3.0 and its assets ship in the repo, so nothing has to be
# merged out of an APK: clone, patch, build. The patch adds the ar locale, the
# Arabic bundle (shaped and in visual order) and an Arabic-capable font.
set -euo pipefail

REF="${MINDUSTRY_REF:-master}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="${MINDUSTRY_WORK:-$REPO_ROOT/build/mindustry-src}"
OUT="$REPO_ROOT/build/test-game"
mkdir -p "$OUT"
rm -rf "$WORK"

echo "cloning Mindustry $REF"
git clone --depth 1 --branch "$REF" https://github.com/Anuken/Mindustry.git "$WORK"

python3 "$REPO_ROOT/.github/scripts/mindustry-ar-patch.py" "$WORK" | tee "$OUT/mindustry-patch.txt"
git -C "$WORK" rev-parse HEAD | tee "$OUT/mindustry-source-commit.txt"

cd "$WORK"
built=0
for attempt in 1 2 3; do
  echo "gradle attempt $attempt"
  if ./gradlew --no-daemon --stacktrace android:assembleDebug; then built=1; break; fi
  echo "::warning::gradle attempt $attempt failed"
  sleep 30
done
[[ "$built" == 1 ]] || { echo "::error::Mindustry did not build"; exit 1; }

APK="$(find "$WORK/android/build/outputs/apk" -name '*.apk' -print -quit)"
[[ -n "$APK" ]] || { echo "::error::no APK produced"; exit 1; }
cp "$APK" "$OUT/mindustry-ar-hand.apk"
sha256sum "$OUT/mindustry-ar-hand.apk" | tee "$OUT/mindustry-ar-hand.sha256"
ls -l "$OUT/mindustry-ar-hand.apk"

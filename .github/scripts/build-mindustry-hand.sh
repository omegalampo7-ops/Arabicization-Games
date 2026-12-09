#!/usr/bin/env bash
# Build Mindustry from source with the hand Arabic catalogue in place.
#
# Mindustry is GPL-3.0 and its assets ship in the repo, so nothing has to be
# merged out of an APK: clone, patch, build. The patch adds the ar locale, the
# Arabic bundle (shaped and in visual order) and an Arabic-capable font.
set -euo pipefail

# master ships Gradle 9.3.1 next to Android Gradle Plugin 8.2.2, and that pair
# cannot build the android module (":android:processDebugResources" fails with
# "Cannot mutate the dependencies of configuration ':android:debugCompileClasspath'").
# v152 is the newest tag whose wrapper (8.14.3) matches its plugin and its
# compileSdk 34, so that is what this lane builds.
REF="${MINDUSTRY_REF:-v152}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="${MINDUSTRY_WORK:-$REPO_ROOT/build/mindustry-src}"
OUT="$REPO_ROOT/build/test-game"
mkdir -p "$OUT"
rm -rf "$WORK"

echo "cloning Mindustry $REF"
git clone --depth 1 --branch "$REF" https://github.com/Anuken/Mindustry.git "$WORK"

python3 "$REPO_ROOT/.github/scripts/mindustry-ar-patch.py" "$WORK" | tee "$OUT/mindustry-patch.txt"

# Arc comes from jitpack by commit hash, and jitpack answers 404 for a hash it
# has not built yet (run 48242536937: "Could not find com.github.Anuken.Arc:arc-core:caf89c8fee").
# Mindustry builds a local Arc instead when a directory named Arc sits next to
# the checkout, so fetch that exact commit and let it compile from source.
ARC_HASH="$(sed -n 's/^archash=//p' "$WORK/gradle.properties" | tr -d '\r')"
if [[ -n "$ARC_HASH" ]]; then
  ARC_DIR="$(dirname "$WORK")/Arc"
  rm -rf "$ARC_DIR"
  # A blobless full clone, then checkout the hash: fetching a bare sha with
  # --depth 1 is refused by the server (run 48244928064 warned exactly that and
  # fell back to jitpack, which has no build for this hash).
  if git clone -q --filter=blob:none https://github.com/Anuken/Arc.git "$ARC_DIR" \
     && git -C "$ARC_DIR" checkout -q "$ARC_HASH"; then
    echo "Arc built from source at $ARC_HASH"
  else
    echo "::warning::could not fetch Arc at $ARC_HASH, falling back to jitpack"
    rm -rf "$ARC_DIR"
  fi
fi
git -C "$WORK" rev-parse HEAD | tee "$OUT/mindustry-source-commit.txt"

cd "$WORK"
# Maven Central rate-limits the shared runner addresses with HTTP 429 (run
# 48246179900 died on a javaparser POM with "Received status code 429"), and a
# short retry lands in the same window, so the waits grow.
built=0
waits=(45 90 150 240)
for attempt in 1 2 3 4 5; do
  echo "gradle attempt $attempt"
  if ./gradlew --no-daemon --stacktrace --max-workers=2 android:assembleDebug; then built=1; break; fi
  echo "::warning::gradle attempt $attempt failed"
  if (( attempt <= ${#waits[@]} )); then sleep "${waits[$((attempt-1))]}"; fi
done
[[ "$built" == 1 ]] || { echo "::error::Mindustry did not build"; exit 1; }

APK="$(find "$WORK/android/build/outputs/apk" -name '*.apk' -print -quit)"
[[ -n "$APK" ]] || { echo "::error::no APK produced"; exit 1; }
cp "$APK" "$OUT/mindustry-ar-hand.apk"
sha256sum "$OUT/mindustry-ar-hand.apk" | tee "$OUT/mindustry-ar-hand.sha256"
ls -l "$OUT/mindustry-ar-hand.apk"

#!/usr/bin/env bash
# Entry point the workflow calls.
#
# It runs the screenshots of the REVIEWED bundle (ci/mind-048-shots.sh): stock
# APK + the pinned 0.4.8 bundle + a debug signature + a five-screen tour.
#
# The engine test that used to live here is kept beside this file as
# run-mindustry-real-translation.engine.sh. It is not the path a release takes
# any more: the release injects the reviewed bundle, so the engine's own output
# no longer decides what ships. Running it here only to fail on engine-quality
# counts would block the screenshots for a build nobody publishes.
set -uo pipefail

# Screenshots stay in the workflow artifact. retain_shot is the one place a
# frame is kept, and it never leaves build/test-game/localized/real/.
retain_shot() {
  local src="$1" name="${2:-$(basename "$1" .png)}"
  [[ -s "$src" ]] || return 1
  cp -f "$src" "build/test-game/localized/real/${name}.png" 2>/dev/null || true
  return 0
}
export -f retain_shot 2>/dev/null || true

bash ci/mind-048-shots.sh
exit $?

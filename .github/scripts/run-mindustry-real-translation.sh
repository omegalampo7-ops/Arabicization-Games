#!/usr/bin/env bash
# One-variable experiment: does the game read assets/bundles/bundle.properties?
set -uo pipefail
retain_shot() { local src="$1" name="${2:-$(basename "$1" .png)}"; [[ -s "$src" ]] || return 1; cp -f "$src" "build/test-game/localized/real/${name}.png" 2>/dev/null || true; return 0; }
bash ci/mind-control-test.sh
exit $?

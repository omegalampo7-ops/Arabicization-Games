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
bash ci/mind-048-shots.sh
exit $?

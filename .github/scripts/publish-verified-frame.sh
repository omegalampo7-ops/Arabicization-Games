#!/usr/bin/env bash
# Publish a captured frame only after it verifies as the screen it claims to be.
#
# Run 47777835144 published an English frame whose verification had already
# failed, because the capture wrote straight into the publish folder and the
# check ran afterwards: the folder held a frame nobody had verified, and the
# publish step globs that folder. This script is the only way a tour frame gets
# into it, and it copies nothing unless the frame reads as the expected screen.
#
# Usage: publish-verified-frame.sh <candidate.png> <dest.png> <label-regex> [tesseract-langs]
# Exits 0 and copies the frame on a pass. Exits 1 and copies nothing on a miss,
# a missing candidate, or a candidate that does not read as the screen.
set -uo pipefail

candidate="${1:?candidate frame required}"
dest="${2:?destination required}"
label="${3:?label regex required}"
langs="${4:-eng}"
here="$(cd "$(dirname "$0")" && pwd)"

if [[ ! -s "$candidate" ]]; then
  echo "::error::no frame captured for ${dest##*/}"
  exit 1
fi

if ! bash "$here/find-menu-tile.sh" "$candidate" "$label" "$langs" >/dev/null; then
  echo "::error::${candidate##*/} does not read as the screen it claims to be; nothing was published"
  exit 1
fi

mkdir -p "$(dirname "$dest")"
cp "$candidate" "$dest"
echo "::notice::VERIFIED-FRAME ${dest##*/}"

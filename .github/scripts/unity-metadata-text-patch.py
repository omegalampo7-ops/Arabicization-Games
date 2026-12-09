#!/usr/bin/env python3
"""Swap English string literals for Arabic inside a real Unity IL2CPP APK.

The literals live in assets/bin/Data/Managed/Metadata/global-metadata.dat as a
packed UTF-8 blob whose boundaries come from the metadata string-literal table.
Rewriting a literal in place therefore has to keep its byte length exactly, so
this script pads the Arabic with trailing spaces (or refuses when the Arabic is
longer than the English it replaces) and never moves a single byte of the blob.

Usage:
  unity-metadata-text-patch.py --apk-in A.apk --apk-out B.apk --report r.json \
      --pair-file pairs.txt
  pairs.txt: one `english|arabic` per line.
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from arabic_visual_shape import fit_to_budget, to_visual  # noqa: E402

METADATA = "assets/bin/Data/Managed/Metadata/global-metadata.dat"
SIG_PREFIXES = ("META-INF/",)
SIG_SUFFIXES = (".RSA", ".SF", ".MF", ".DSA", ".EC")


def fit(english: bytes, arabic: str) -> bytes:
    """Shape the Arabic into visual order, then pad it to the English byte slot.

    Unity's TMP does no joining and no bidi, so the literal has to arrive as
    Arabic Presentation Forms-B already reversed into visual order.
    """
    visual = to_visual(arabic)
    try:
        return fit_to_budget(visual, len(english))
    except SystemExit as exc:
        raise SystemExit(f"{exc} (english slot {english!r})")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--apk-in", required=True)
    parser.add_argument("--apk-out", required=True)
    parser.add_argument("--report", required=True)
    parser.add_argument("--pair-file", required=True)
    args = parser.parse_args()

    pairs = []
    with open(args.pair_file, encoding="utf-8") as handle:
        for line in handle:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            english, _, arabic = line.partition("|")
            pairs.append((english, arabic))
    if not pairs:
        raise SystemExit("no pairs in the pair file")

    with zipfile.ZipFile(args.apk_in) as source:
        metadata = source.read(METADATA)
    patched = bytearray(metadata)
    done = []
    for english, arabic in pairs:
        needle = english.encode("utf-8")
        offsets = []
        start = patched.find(needle)
        if start < 0:
            raise SystemExit(f"literal not found in global-metadata.dat: {english!r}")
        while start >= 0:
            offsets.append(start)
            start = patched.find(needle, start + 1)
        replacement = fit(needle, arabic)
        for offset in offsets:
            patched[offset:offset + len(needle)] = replacement
        done.append({
            "english": english,
            "arabic": arabic,
            "visual": to_visual(arabic),
            "offsets": offsets,
            "bytes": len(needle),
            "arabicBytes": len(arabic.encode("utf-8")),
        })
    if len(patched) != len(metadata):
        raise SystemExit("metadata length changed; refusing")

    with zipfile.ZipFile(args.apk_in) as source, zipfile.ZipFile(args.apk_out, "w") as target:
        replaced = 0
        for info in source.infolist():
            if info.filename.startswith(SIG_PREFIXES) and info.filename.endswith(SIG_SUFFIXES):
                continue
            payload = patched if info.filename == METADATA else source.read(info.filename)
            if info.filename == METADATA:
                replaced += 1
            entry = zipfile.ZipInfo(info.filename, date_time=info.date_time)
            entry.compress_type = info.compress_type
            entry.external_attr = info.external_attr
            target.writestr(entry, bytes(payload))

    report = {"apkIn": args.apk_in, "apkOut": args.apk_out, "entriesReplaced": replaced, "pairs": done}
    with open(args.report, "w", encoding="utf-8") as handle:
        json.dump(report, handle, indent=2, ensure_ascii=False)
    print(json.dumps({"entriesReplaced": replaced, "pairs": len(done)}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

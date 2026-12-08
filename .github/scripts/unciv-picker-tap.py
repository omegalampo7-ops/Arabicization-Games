#!/usr/bin/env python3
"""Find the language entry in a uiautomator dump and print the tap point.

Prints "<x> <y>" to --out when the entry is found; exits non-zero otherwise.
"""
import argparse
import re
import sys
import xml.etree.ElementTree as ET


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--xml", required=True)
    ap.add_argument("--language", default="العربية")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    try:
        root = ET.parse(a.xml).getroot()
    except Exception as exc:  # noqa: BLE001 - a missing dump is a failed proof
        print("could not read %s: %s" % (a.xml, exc), file=sys.stderr)
        return 1
    hits = []
    for node in root.iter("node"):
        text = (node.get("text") or "") + " " + (node.get("content-desc") or "")
        if a.language in text:
            bounds = node.get("bounds") or ""
            m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", bounds)
            if not m:
                continue
            x1, y1, x2, y2 = (int(v) for v in m.groups())
            hits.append(((x1 + x2) // 2, (y1 + y2) // 2, text.strip()[:60]))
    if not hits:
        print("no node containing %r" % a.language, file=sys.stderr)
        return 1
    x, y, label = hits[0]
    print("found %r at %d,%d" % (label, x, y))
    with open(a.out, "w", encoding="utf-8") as fh:
        fh.write("%d %d\n" % (x, y))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

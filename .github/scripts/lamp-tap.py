#!/usr/bin/env python3
"""Print the centre of the first UI node whose text or description contains a string.

Reads a uiautomator dump, so the walk finds controls by their Arabic label instead
of by coordinates guessed from a screenshot of an older build.

Usage: lamp-tap.py <ui.xml> <needle> [exact]
"""
import re
import sys
import xml.etree.ElementTree as ET


def main(argv):
    if len(argv) < 3:
        print("usage: lamp-tap.py <ui.xml> <needle> [exact]", file=sys.stderr)
        return 2
    path, needle = argv[1], argv[2]
    exact = len(argv) > 3 and argv[3] == "exact"
    try:
        tree = ET.parse(path)
    except Exception as exc:  # a truncated dump is a miss, not a crash
        print("dump unreadable: %s" % exc, file=sys.stderr)
        return 1
    for node in tree.iter("node"):
        text = node.get("text") or ""
        desc = node.get("content-desc") or ""
        haystack = text + " " + desc
        hit = (text.strip() == needle or desc.strip() == needle) if exact else (needle in haystack)
        if not hit:
            continue
        bounds = re.findall(r"-?\d+", node.get("bounds") or "")
        if len(bounds) != 4:
            continue
        x1, y1, x2, y2 = (int(v) for v in bounds)
        print((x1 + x2) // 2, (y1 + y2) // 2)
        return 0
    print("NOT FOUND: %s" % needle, file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))

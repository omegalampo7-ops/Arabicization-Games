#!/usr/bin/env python3
"""Print the centre of every editable field in a uiautomator dump.

Usage: egypt-editfields.py <ui.xml>

One line per field: "x y | text=... | hint=..." so a run can tap the field it
means instead of guessing coordinates from a screenshot of an older build.
"""
import re
import sys
import xml.etree.ElementTree as ET


def main(argv):
    if len(argv) < 2:
        print("usage: egypt-editfields.py <ui.xml>", file=sys.stderr)
        return 2
    try:
        tree = ET.parse(argv[1])
    except Exception as exc:
        print("dump unreadable: %s" % exc, file=sys.stderr)
        return 1
    for node in tree.iter("node"):
        cls = node.get("class") or ""
        if "EditText" not in cls and node.get("editable") != "true":
            continue
        bounds = re.findall(r"-?\d+", node.get("bounds") or "")
        if len(bounds) != 4:
            continue
        x1, y1, x2, y2 = (int(v) for v in bounds)
        print("%d %d | text=%s | hint=%s" % (
            (x1 + x2) // 2,
            (y1 + y2) // 2,
            node.get("text") or "",
            node.get("hint") or node.get("content-desc") or "",
        ))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

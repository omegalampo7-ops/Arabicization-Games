#!/usr/bin/env python3
"""Print the centre of every checkable node in a uiautomator dump, one per line.

Usage: egypt-checkboxes.py <ui.xml>
"""
import re
import sys
import xml.etree.ElementTree as ET


def main(argv):
    if len(argv) < 2:
        print('usage: egypt-checkboxes.py <ui.xml>', file=sys.stderr)
        return 2
    try:
        tree = ET.parse(argv[1])
    except Exception as exc:
        print('dump unreadable: %s' % exc, file=sys.stderr)
        return 1
    for node in tree.iter('node'):
        if (node.get('checkable') or '') != 'true':
            continue
        if (node.get('checked') or '') == 'true':
            continue
        bounds = re.findall(r'-?\d+', node.get('bounds') or '')
        if len(bounds) != 4:
            continue
        x1, y1, x2, y2 = (int(v) for v in bounds)
        print((x1 + x2) // 2, (y1 + y2) // 2)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))

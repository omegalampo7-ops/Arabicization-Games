#!/usr/bin/env python3
"""Count how many bundle values carry Arabic, the same way every time.

Written so the number on any public page can be recomputed from the shipped
file instead of being quoted from memory. Usage:

    python3 ci/count-arabic.py ci/bundle_ar-0.3.logical.properties
    python3 ci/count-arabic.py --visual ci/bundle_ar-0.3.visual.properties

Definition: a value "contains Arabic" when it holds at least one codepoint in
the Arabic block (U+0600-U+06FF), Arabic Supplement/Extended-A, or the
Presentation Forms (U+FB50-U+FDFF, U+FE70-U+FEFF) that a shaped bundle stores.
Keys whose value is only placeholders, digits, symbols or a single Latin word
are reported separately, never counted as translated.
"""
import re
import sys

ARABIC = re.compile(r"[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]")


def load(path):
    pairs = []
    for line in open(path, encoding="utf-8"):
        line = line.rstrip("\n")
        if not line.strip() or line.lstrip().startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        pairs.append((key.strip(), value.strip()))
    return pairs


def main(argv):
    paths = [a for a in argv[1:] if not a.startswith("--")]
    if len(paths) != 1:
        print(__doc__)
        return 2
    pairs = load(paths[0])
    with_arabic = [(k, v) for k, v in pairs if ARABIC.search(v)]
    without = [(k, v) for k, v in pairs if not ARABIC.search(v)]
    print(f"file: {paths[0]}")
    print(f"keys: {len(pairs)}")
    print(f"values containing Arabic: {len(with_arabic)}")
    print(f"values without Arabic: {len(without)}")
    for key, value in without:
        print(f"  {key} = {value!r}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

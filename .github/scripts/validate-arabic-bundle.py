#!/usr/bin/env python3
"""Refuse an Arabic bundle that would show markers or keys instead of words.

Run before anything is captured or published. A pseudo-localization run replaces every
string with a numbered marker ("8 العربية"), which looks exactly like a broken translation
to anyone who sees the screenshot, and a bundle whose value equals its key means the game
found no translation at all. Both are hard failures here.
"""
import re
import sys
import unicodedata
import zipfile

CORE_KEYS = [
    "play", "campaign", "loadgame", "customgame", "joingame",
    "editor", "settings", "mods", "quit", "back",
]

ARABIC_LETTER = re.compile(r'[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]')


def numbered_word(value: str) -> str:
    """Return the Arabic word of a "number + one Arabic word" value, else an empty string.

    A pseudo-localization run replaces every string with the same word behind an increasing
    number ("8 العربية", "9 العربية"). A single such value is not proof: a real translation
    can be "0078 ارتطام" for a sector called Impact 0078. So the word is collected here and
    only becomes a failure when it repeats across many keys, which no real translation does.
    """
    text = unicodedata.normalize("NFKC", value).strip()
    parts = text.split()
    if len(parts) != 2 or not parts[0].isdigit():
        return ""
    return parts[1] if ARABIC_LETTER.search(parts[1]) else ""


PSEUDO_REPEAT = 5


def is_pseudo_marker(value: str) -> bool:
    return bool(numbered_word(value))


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: validate-arabic-bundle.py <apk> [report.txt]", file=sys.stderr)
        return 2
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    # The locale-slot workflow runs a deliberate pseudo-localization leg to test
    # the mechanics. Its bundle is fake text by design, so the pseudo-marker
    # check does not apply there; the key-as-value and core-key checks still do.
    expect_pseudo = "--expect-pseudo" in sys.argv[1:]
    apk_path = args[0]
    report_path = args[1] if len(args) > 1 else None

    problems = []
    pseudo_mode = False

    if report_path:
        try:
            with open(report_path, encoding="utf-8", errors="replace") as handle:
                for line in handle:
                    if line.startswith("translationMode=") and line.strip().endswith("pseudo"):
                        pseudo_mode = True
                        if not expect_pseudo:
                            problems.append(
                                "translationMode=pseudo: this run is a pseudo-localization test, "
                                "not a translation, and its frames must not be published"
                            )
        except OSError as error:
            problems.append(f"report unreadable: {error}")

    try:
        with zipfile.ZipFile(apk_path) as archive:
            data = archive.read("assets/bundles/bundle_ar.properties").decode("utf-8")
    except KeyError:
        print(f"FAIL no assets/bundles/bundle_ar.properties inside {apk_path}")
        return 1
    except (OSError, zipfile.BadZipFile) as error:
        print(f"FAIL cannot read {apk_path}: {error}")
        return 1

    values = {}
    numbered = {}
    for line in data.splitlines():
        if not line.strip() or line.lstrip().startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key, value = key.strip(), value.strip()
        values[key] = value
        word = numbered_word(value)
        if word:
            numbered.setdefault(word, []).append(key)
        if value and value == key:
            problems.append(f"{key} renders its own key")

    if pseudo_mode and expect_pseudo:
        print(f"note: pseudo-localization leg — {sum(len(v) for v in numbered.values())} pseudo "
              f"value(s) accepted by design; not a translation and nothing is published from it")
        numbered = {}

    for word, keys in numbered.items():
        if len(keys) < PSEUDO_REPEAT:
            print(f"note: {len(keys)} value(s) are a number plus {word!r} ({', '.join(keys[:3])}), "
                  f"below the pseudo threshold of {PSEUDO_REPEAT}; kept as real text")
            continue
        for key in keys:
            problems.append(f"{key} renders a pseudo marker: {values[key]!r} "
                            f"(the word {word!r} repeats on {len(keys)} keys)")

    for key in CORE_KEYS:
        if not values.get(key):
            problems.append(f"core menu key {key} is missing or empty")

    print(f"bundle strings: {len(values)}")
    for key in CORE_KEYS:
        print(f"  {key} = {values.get(key, '<missing>')}")

    if problems:
        print(f"FAIL {len(problems)} problem(s)")
        for problem in problems[:40]:
            print(f"  - {problem}")
        if len(problems) > 40:
            print(f"  ... and {len(problems) - 40} more")
        return 1

    if pseudo_mode and expect_pseudo:
        print("PASS pseudo leg: no key-as-value, all core menu keys present (pseudo markers expected)")
    else:
        print("PASS no pseudo markers, no key-as-value, all core menu keys present")
    return 0


if __name__ == "__main__":
    sys.exit(main())

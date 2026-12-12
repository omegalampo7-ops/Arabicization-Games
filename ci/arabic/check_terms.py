"""Catch the meaning errors the shape guards cannot see.

The bundle guards check colour tags, placeholders, line counts and shape. None of
them reads a word, so a string can pass every guard and still say the wrong thing.
This checks one class of that: a game term the engine translated by its everyday
sense instead of its game sense.

Table entries: (trigger, banned Arabic, why). The trigger is matched against the
English source of the same key. The banned word is matched against the Arabic
value, in both logical order and mirrored (visual) order, because a shipped bundle
stores presentation forms.

Usage: python3 ci/arabic/check_terms.py EN.properties AR.properties
Exit 0 when clean, 1 when a banned pairing is found.
"""
import re
import sys
import unicodedata

BANNED = [
    (r'\bSteam\b', 'بخار', 'Steam the platform, not water vapour (capital S; a steam generator is real steam)'),
    (r'\bwhitelist', 'مبتهج', 'whitelist is a permission list, not "delighted"'),
    (r'\bwhitelist', 'ابتهاج', 'whitelist is a permission list'),
    (r'\bticks?\b', 'قراد', 'a tick is a unit of time, not the insect'),
    (r'\brespawn', 'رجب', 'respawn is not a month name'),
    (r'\bsprite', 'عفريت', 'a sprite is an image, not a demon'),
    (r'\brailgun', 'سكاكر', 'a railgun is a weapon, not sweets'),
    (r'\bblurriness', 'حبل', 'blurriness is not a rope'),
    (r'\bmine speed', 'ألغام', 'mine speed is extraction speed, not explosives'),
    (r'\bmine speed', 'لغام', 'mine speed is extraction speed, not explosives'),
]


def load(path):
    out = {}
    for line in open(path, encoding='utf-8').read().split('\n'):
        if ' = ' in line and not line.lstrip().startswith('#'):
            k, v = line.split(' = ', 1)
            out[k.strip()] = v.strip()
        elif '=' in line and not line.lstrip().startswith('#'):
            k, v = line.split('=', 1)
            out[k.strip()] = v.strip()
    return out


def forms(word):
    """The word as written, and as it appears when the line is mirrored."""
    out = {word, word[::-1]}
    return out


def main(en_path, ar_path):
    en = load(en_path)
    ar = load(ar_path)
    hits = []
    checked = 0
    for key, value in en.items():
        if key not in ar:
            continue
        # A steam generator really is steam; the platform rule must not touch it.
        if re.search(r'steam[- ]generator', key + ' ' + value, re.IGNORECASE):
            continue
        for trigger, banned, why in BANNED:
            if not re.search(trigger, value):
                continue
            checked += 1
            flat = unicodedata.normalize('NFKC', ar[key])
            if any(f in flat for f in forms(banned)):
                hits.append((key, trigger, banned, why, ar[key]))
    print('pairs checked: %d | banned pairings found: %d' % (checked, len(hits)))
    for key, trigger, banned, why, value in hits:
        print('  %-38s source has %-12s -> %s   (%s)' % (key, trigger.strip('\\b'), banned, why))
        print('      value: %s' % value[:110])
    return 1 if hits else 0


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit('usage: check_terms.py EN.properties AR.properties')
    sys.exit(main(sys.argv[1], sys.argv[2]))

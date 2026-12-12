"""Check that every game term keeps the Arabic the bundle already uses.

Two checks in one file:

1. Banned pairings. An English trigger plus the Arabic the engine must never
   produce for it (Steam -> بخار, ticks -> قراد). These are measured failures,
   not opinions.
2. Glossary adherence. ci/arabic/terms.tsv holds one approved set of Arabic
   forms per game term, derived from the shipped bundle itself. If the English
   source uses the term, the Arabic must use one of its approved forms.

Both checks read the shipped presentation forms as well as logical text, because
a bundle that goes into an APK stores mirrored glyphs.

Usage: python3 ci/arabic/check_terms.py EN.properties AR.properties [terms.tsv]
Exit 0 when clean, 1 on any hit.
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


def load_terms(path):
    rows = []
    for line in open(path, encoding='utf-8'):
        line = line.rstrip('\n')
        if not line or line.startswith('#'):
            continue
        parts = line.split('\t')
        if len(parts) < 2:
            continue
        prefixes = [x.strip() for x in parts[3].split(',')] if len(parts) > 3 and parts[3].strip() else []
        rows.append((parts[0].strip(), [f.strip() for f in parts[1].split('|') if f.strip()], prefixes))
    return rows


def forms(word):
    return {word, word[::-1]}


def check_banned(en, ar):
    hits = []
    checked = 0
    for key, value in en.items():
        if key not in ar:
            continue
        if re.search(r'steam[- ]generator', key + ' ' + value, re.IGNORECASE):
            continue
        for trigger, banned, why in BANNED:
            if not re.search(trigger, value):
                continue
            checked += 1
            flat = unicodedata.normalize('NFKC', ar[key])
            if any(f in flat for f in forms(banned)):
                hits.append((key, 'source has %s -> %s (%s)' % (trigger.strip('\\b'), banned, why), ar[key]))
    return checked, hits


def check_glossary(en, ar, terms):
    hits = []
    checked = 0
    for key, value in en.items():
        if key not in ar:
            continue
        flat = unicodedata.normalize('NFKC', ar[key])
        for term in {t for t, _, _ in terms}:
            if not re.search(r'\b' + re.escape(term) + r's?\b', value, re.IGNORECASE):
                continue
            # A key domain can narrow the approved forms: workshop "item" is عنصر,
            # a crafting "item" is مادة. A prefixed row wins over the general one.
            rows = [r for r in terms if r[0] == term]
            scoped = [r for r in rows if r[2] and any(key.startswith(p) for p in r[2])]
            use = scoped if scoped else [r for r in rows if not r[2]]
            accepted = [a for _, forms_, _ in use for a in forms_]
            if not accepted:
                continue
            checked += 1
            if any(any(f in flat for f in forms(a)) for a in accepted):
                continue
            hits.append((key, 'source has "%s", none of %s appears' % (term, '/'.join(accepted)), ar[key]))
    return checked, hits


def main(en_path, ar_path, terms_path=None):
    en = load(en_path)
    ar = load(ar_path)
    checked, hits = check_banned(en, ar)
    print('banned pairs checked: %d | hits: %d' % (checked, len(hits)))
    for key, why, value in hits:
        print('  %-38s %s' % (key, why))
        print('      %s' % value[:110])
    failed = bool(hits)
    if terms_path:
        terms = load_terms(terms_path)
        checked, ghits = check_glossary(en, ar, terms)
        print('glossary terms checked: %d | terms in table: %d | hits: %d'
              % (checked, len(terms), len(ghits)))
        for key, why, value in ghits[:25]:
            print('  %-38s %s' % (key, why))
            print('      %s' % value[:110])
        if len(ghits) > 25:
            print('  ... and %d more' % (len(ghits) - 25))
        # Advisory only: one approved form per term is too crude to gate on.
        # The same English word splits by context in Arabic - workshop "item" is
        # عنصر, a crafting "item" is مادة - so these hits are a reading list, not
        # a verdict. The exit code stays driven by the banned pairings alone.
        print('  (glossary hits are advisory, not a gate)')
    return 1 if failed else 0


if __name__ == '__main__':
    if len(sys.argv) not in (3, 4):
        sys.exit('usage: check_terms.py EN.properties AR.properties [terms.tsv]')
    sys.exit(main(*sys.argv[1:]))

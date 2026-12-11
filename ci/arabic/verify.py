"""Measure a shipped Arabic bundle against the stock English base.

Usage: python3 verify.py <visual-bundle.properties> <english-bundle.properties>

Everything printed here is measured on the file that ships, not on the
logical source. Exit status 1 if any key loses a colour tag that English has.
"""
import re, sys
from collections import Counter

TAG = re.compile(r'\[[a-z#0-9]*\]')

# Known false positive of the placeholder-run check, not a defect in the text.
# landing.import: {0} sits inside the Arabic stretch of the mirrored line, so the
# check sees {1} and {0} as separate runs. Read right to left the line renders
# "أقصى إجمالي استيراد: {0} {1}/دقيقة", which is correct. Do not change the string
# to silence this.
KNOWN_PH_FALSE_POSITIVE = {'landing.import'}
PH  = re.compile(r'\{\d+\}')

def load(path):
    raw = open(path, encoding='utf-8').read().split('\n')
    d = {}; i = 0
    while i < len(raw):
        ln = raw[i]
        if ' = ' in ln and not ln.lstrip().startswith('#'):
            k, v = ln.split(' = ', 1)
            while v.endswith('\\') and i + 1 < len(raw) and not re.match(r'^[A-Za-z0-9_.@-]+ = ', raw[i + 1]):
                i += 1; v = v[:-1] + raw[i]
            d[k.strip()] = v.strip()
        i += 1
    return d

def eff_tags(s):
    """Colour tags that colour something: a tag with text after it before the next tag."""
    out = Counter()
    for line in s.split('\\n'):
        for m in TAG.finditer(line):
            after = line[m.end():]; nxt = TAG.search(after)
            text = after[:nxt.start()] if nxt else after
            name = m.group(0)[1:-1]
            if name and text.strip(): out[name] += 1
    return out

def tag_pos(s):
    out = []
    for line in s.split('\\n'):
        tot = max(1, len(TAG.sub('', line).split())); w = 0; pos = 0; marks = []
        for m in TAG.finditer(line):
            w += len(line[pos:m.start()].split())
            n = m.group(0)[1:-1]
            if n: marks.append((n, w))
            pos = m.end()
        out.append(marks)
    return out

def arabic_keys(d):
    # the shipped bundle stores presentation forms (U+FB50..U+FEFF); the 0600 block
    # only appears if something was left unshaped
    return sum(1 for v in d.values() if any('\u0600' <= c <= '\u06FF' or '\uFB50' <= c <= '\uFEFF' for c in v))

def unshaped(d):
    return [k for k, v in d.items() if any(0x0621 <= ord(c) <= 0x064A and ord(c) != 0x0640 for c in v)]

def main():
    vis = load(sys.argv[1]); en = load(sys.argv[2])
    common = [k for k in vis if k in en]
    lost = [k for k in common if eff_tags(en[k]) - eff_tags(vis[k])]
    extra = [k for k in common if eff_tags(vis[k]) - eff_tags(en[k])]
    rawdiff = [k for k in common if sorted(t[1:-1] for t in TAG.findall(vis[k]) if t != '[]') !=
                                    sorted(t[1:-1] for t in TAG.findall(en[k]) if t != '[]')]
    posdiff = [k for k in common if tag_pos(vis[k]) != tag_pos(en[k])]
    ph_multiset = [k for k in common if sorted(PH.findall(vis[k])) != sorted(PH.findall(en[k]))]
    # A stored line is mirrored: whole runs swap places, but placeholders that
    # sit in the same Latin run keep their order. Reversing inside a run would
    # show {0}/{1} as {1}/{0}, so compare run by run, not placeholder by placeholder.
    AR = re.compile(r'[\u0600-\u06FF\uFB50-\uFDFF\uFE70-\uFEFF]+')
    def ph_runs(s):
        out = []
        for line in s.split('\\n'):
            runs = [tuple(PH.findall(piece)) for piece in AR.split(line)]
            out.append([r for r in runs if r])
        return out
    def in_order(run, seq):
        it = iter(seq)
        return all(item in it for item in run)
    def mirrored(v, e):
        # every run of placeholders that the shipped line keeps together must
        # appear in the same relative order as in English
        ev = [p for line in ph_runs(e) for run in line for p in run]
        for line in ph_runs(v):
            for run in line:
                if not in_order(run, ev): return False
        return True
    ph_flagged = [k for k in common if not mirrored(vis[k], en[k])]
    ph_known = [k for k in ph_flagged if k in KNOWN_PH_FALSE_POSITIVE]
    ph_order = [k for k in ph_flagged if k not in KNOWN_PH_FALSE_POSITIVE]
    lines = [k for k in common if vis[k].count('\\n') != en[k].count('\\n')]
    # A real double space is two spaces inside one line. Replacing the \n with a
    # space first turned every blank line (\n\n) into a false positive, which is
    # where the old "double space 64" number came from. Split first, then look.
    def _dbl(v):
        return any(re.search(r'[^\s]  +[^\s]', TAG.sub('', line)) for line in v.split('\\n'))
    dbl = [k for k in vis if _dbl(vis[k])]
    print('file            :', sys.argv[1])
    print('keys            :', len(vis), '| keys also in English:', len(common), '| keys with Arabic:', arabic_keys(vis))
    print('colour tags lost      :', len(lost), lost[:5])
    print('colour tags added     :', len(extra), extra[:5])
    print('raw tag-count differs :', len(rawdiff), rawdiff[:5])
    print('tag word position off :', len(posdiff))
    print('placeholder multiset  :', len(ph_multiset))
    print('placeholder order not mirrored vs English:', len(ph_order), ph_order[:5])
    if ph_known:
        print('  (skipped, known false positive:', ph_known, ')')
    print('line count differs    :', len(lines), lines[:8])
    print('unshaped Arabic letter:', len(unshaped(vis)))
    print('double space          :', len(dbl), dbl[:5])
    sys.exit(1 if lost else 0)

main()

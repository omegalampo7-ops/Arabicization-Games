"""Measure a shipped Arabic bundle against the stock English base.

Usage: python3 verify.py <visual-bundle.properties> <english-bundle.properties>

Everything printed here is measured on the file that ships, not on the
logical source. Exit status 1 if any key loses a colour tag that English has.
"""
import re, sys
from collections import Counter

TAG = re.compile(r'\[[a-z#0-9]*\]')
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
    # a stored line is mirrored, so its placeholder order should be the reverse of English
    def mirrored(v, e):
        a = v.split('\\n'); b = e.split('\\n')
        if len(a) != len(b): return False
        return all(list(reversed(PH.findall(x))) == PH.findall(y) for x, y in zip(a, b))
    ph_order = [k for k in common if not mirrored(vis[k], en[k])]
    lines = [k for k in common if vis[k].count('\\n') != en[k].count('\\n')]
    dbl = [k for k in vis if re.search(r'[^\s]  [^\s]', TAG.sub('', vis[k]).replace('\\n', ' '))]
    print('file            :', sys.argv[1])
    print('keys            :', len(vis), '| keys also in English:', len(common), '| keys with Arabic:', arabic_keys(vis))
    print('colour tags lost      :', len(lost), lost[:5])
    print('colour tags added     :', len(extra), extra[:5])
    print('raw tag-count differs :', len(rawdiff), rawdiff[:5])
    print('tag word position off :', len(posdiff))
    print('placeholder multiset  :', len(ph_multiset))
    print('placeholder order not mirrored vs English:', len(ph_order), ph_order[:5])
    print('line count differs    :', len(lines), lines[:8])
    print('unshaped Arabic letter:', len(unshaped(vis)))
    print('double space          :', len(dbl), dbl[:5])
    sys.exit(1 if lost else 0)

main()

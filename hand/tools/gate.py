#!/usr/bin/env python3
"""Gate the shaper on every string: tags, placeholders, icons, line breaks, letters, words."""
import re, sys, collections
sys.path.insert(0, 'tools')
import shape_ar as S

def multiset(xs): return collections.Counter(xs)

def arabic_base_letters(t):
    n = 0; i = 0
    cps = [ord(c) for c in t]
    while i < len(cps):
        c = cps[i]
        if c == 0x0644 and i + 1 < len(cps) and cps[i+1] in S.LAM_ALEF:
            n += 1; i += 2; continue
        if 0x0621 <= c <= 0x064A and c != 0x0640:
            n += 1
        i += 1
    return n

def visual_letters(t):
    return sum(1 for c in t if 0xFE70 <= ord(c) <= 0xFEFC or ord(c) == 0xFE80)

def check(k, L, V):
    fails = []
    def brackets(t):
        t = t.replace('[[', '[')
        return t.count('['), t.count(']')
    # brackets are mirrored, so a '[' in the logical string must come out as a
    # ']' in the visual one; comparing the two sides catches a lost bracket and
    # does not demand balance from strings that are unbalanced in the source
    # strings that use the [[ escaped-literal form are excluded: the escape and
    # the tag syntax overlap and the counts cannot be compared reliably
    lb_l, rb_l = brackets(L)
    lb_v, rb_v = brackets(V)
    if '[[' not in L and (lb_l != rb_v or rb_l != lb_v):
        fails.append(('brackets', str(lb_l) + ',' + str(rb_l) + ' vs ' + str(lb_v) + ',' + str(rb_v)))
    if multiset(S.TAG.findall(L)) != multiset(S.TAG.findall(V)):
        fails.append(('tags', str(sorted(S.TAG.findall(L))) + ' vs ' + str(sorted(S.TAG.findall(V)))))
    lph, vph = S.PH.findall(L), S.PH.findall(V)
    if multiset(lph) != multiset(vph):
        fails.append(('placeholders', str(lph) + ' vs ' + str(vph)))
    # a run of placeholders joined by plain separators is one LTR island: it must survive verbatim
    for run in re.findall(r'\{[^{}]{1,20}\}(?:[A-Za-z0-9/.,:%xX _-]*\{[^{}]{1,20}\})+', L):
        if run not in V:
            fails.append(('ph-island', run))
    if multiset(S.ICON.findall(L)) != multiset(S.ICON.findall(V)):
        fails.append(('icons', str(S.ICON.findall(L)) + ' vs ' + str(S.ICON.findall(V))))
    lb_l, lb_v = L.count('\\n'), V.count('\\n')
    if lb_v < lb_l:
        fails.append(('linebreaks', str(lb_l) + '/' + str(lb_v)))
    a, b = arabic_base_letters(L), visual_letters(V)
    if a != b:
        fails.append(('letters', f'{a}/{b}'))
    def words(t):
        # the bundle stores line breaks as the two characters \n, not as
        # whitespace; counting them as part of a word made 598 keys fail
        t = S.TAG.sub(' ', t).replace('[[', '[').replace('\\n', ' ')
        # punctuation merges with a neighbouring token when the line is
        # reversed, so count word and placeholder units only
        t = re.sub(r'[^\w\u0600-\u06FF\uFE70-\uFEFF]+', ' ', t)
        return len(t.split())
    if words(L) != words(V):
        fails.append(('words', str(words(L)) + '/' + str(words(V))))
    # W4: a lone separator between two digits survives verbatim
    for run in W4_RUN.findall(L):
        if run not in V:
            fails.append(('w4', run))
    if any(0x0621 <= ord(c) <= 0x064A and c != '\u0640' for c in V):
        fails.append(('unshaped', ''.join(c for c in V if 0x0621 <= ord(c) <= 0x064A)[:8]))
    return fails

# W4 (UBA N1/CS): one separator in ". , : /" with a digit on both sides stays
# inside the number and is never reversed with the surrounding RTL run. A
# spaced separator does not get the rule: the numbers swap around it.
DIGIT = '0-9\u0660-\u0669\u06F0-\u06F9'
W4_RUN = re.compile('[' + DIGIT + '][.,:/][' + DIGIT + ']')
W4_CASES = [
    ('الإصدار 1.5.5 متاح', '1.5.5'),
    ('الوقت 12:30', '12:30'),
    ('من 3 / 10 لاعب', '10 / 3'),
]
W4_ABSENT = [('من 3 / 10 لاعب', '3 / 10')]

def w4_selftest():
    """The three W4 cases, run on every gate invocation. A shaper change that
    breaks the rule fails here before any bundle is measured."""
    bad = []
    for text, needle in W4_CASES:
        vis = S.to_visual(text)
        if needle not in vis:
            bad.append((text, 'must contain ' + needle, vis))
    for text, needle in W4_ABSENT:
        vis = S.to_visual(text)
        if needle in vis:
            bad.append((text, 'must not contain ' + needle, vis))
    if bad:
        print('w4: FAILED')
        for t, n, v in bad:
            print('  in  :', t)
            print('  want:', n)
            print('  got :', v)
        sys.exit(1)
    print('w4: 3/3 cases pass')

src = open(sys.argv[1], encoding='utf-8').read().splitlines()
vis = {}
for line in open(sys.argv[2], encoding='utf-8'):
    line = line.rstrip('\n')
    if '=' in line:
        k, v = line.split('=', 1); vis[k.strip()] = v.strip()
w4_selftest()
total = passed = 0; failures = []
for line in src:
    if '=' not in line or line.lstrip().startswith('#'): continue
    k, v = line.split('=', 1); k = k.strip(); v = v.strip()
    total += 1
    f = check(k, v, vis.get(k, ''))
    if f: failures.append((k, v, vis.get(k, ''), f))
    else: passed += 1
print(f'gate: {passed}/{total} passed, {len(failures)} failed')
kinds = collections.Counter(f[0] for _, _, _, fs in failures for f in fs)
print('failure kinds:', dict(kinds))
for k, L, V, fs in failures[:12]:
    print(f'  {k}: {fs[:2]}')
    print(f'    L: {L[:90]}')
    print(f'    V: {V[:90]}')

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
    lb, rb = brackets(V)
    if lb != rb:
        fails.append(('brackets', str(lb) + '/' + str(rb)))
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
        t = S.TAG.sub(' ', t).replace('[[', '[')
        return len(t.split())
    if words(L) != words(V):
        fails.append(('words', str(words(L)) + '/' + str(words(V))))
    if any(0x0621 <= ord(c) <= 0x064A and c != '\u0640' for c in V):
        fails.append(('unshaped', ''.join(c for c in V if 0x0621 <= ord(c) <= 0x064A)[:8]))
    return fails

src = open(sys.argv[1], encoding='utf-8').read().splitlines()
vis = {}
for line in open(sys.argv[2], encoding='utf-8'):
    line = line.rstrip('\n')
    if '=' in line:
        k, v = line.split('=', 1); vis[k.strip()] = v.strip()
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

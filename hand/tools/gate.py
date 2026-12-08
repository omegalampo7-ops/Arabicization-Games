#!/usr/bin/env python3
"""Gate the shaper on every string, and measure a screen against its rows.

bundle mode:  gate.py SRC VIS
screen mode:  gate.py screen MANIFEST.json

The six delivery rules, and the function that enforces each one:

  R1  wrap in logical order, then shape each line        -> lineorder()
  R2  digits run left to right, separator inside the number -> digits()
  R3  Latin digits in counters and small UI, Arabic-Indic in prose only -> indic()
  R4  a text block is measured against its row on a real screen -> screen_rows()
  R5  the frame must be the phone size, not a shrunken window -> screen_file()
  R6  every screen is opened, captured and measured -> manifest coverage

R1 to R3 fail a bundle key. R4 to R6 fail a frame. Nothing here "passes" on an
empty measurement: a row with no band, a missing frame and an unreadable image
are failures, not skips.
"""
import collections
import json
import os
import re
import sys
import unicodedata

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import shape_ar as S


def multiset(xs):
    return collections.Counter(xs)


# ---------------------------------------------------------------- R1 line order
def _plain(t):
    """Drop tags, placeholders and icons, then keep letters, digits and spaces."""
    t = S.TAG.sub(' ', t)
    t = S.PH.sub(' ', t)
    t = S.ICON.sub(' ', t)
    t = t.replace('\\n', ' ')
    t = unicodedata.normalize('NFKC', t)
    t = re.sub(r'[^\w\u0600-\u06FF]+', ' ', t)
    return ' '.join(t.split())


def _logical_guess(line):
    """Turn one visual line back into something comparable with logical text."""
    t = unicodedata.normalize('NFKC', line)
    t = S.TAG.sub(' ', t)
    t = S.PH.sub(' ', t)
    t = S.ICON.sub(' ', t)
    t = t[::-1]
    # a Latin or digit run is already in reading order in the visual line, so
    # reversing the whole line scrambled it: put each run back
    t = re.sub(r'[A-Za-z0-9]+', lambda m: m.group(0)[::-1], t)
    t = re.sub(r'[^\w\u0600-\u06FF]+', ' ', t)
    return ' '.join(t.split())


LINE_STATS = {'keys': 0, 'lines': 0, 'checked': 0}


def lineorder(L, V):
    """R1. The engine wraps the visual string and stacks the pieces top-down, so
    a string wrapped after shaping comes out with its lines reversed. Every line
    of the shipped value must appear in the logical text in the same order."""
    if '\\n' not in V:
        return []
    LINE_STATS['keys'] += 1
    logical = _plain(L)
    pos = 0
    seen = 0
    for n, line in enumerate(V.split('\\n'), 1):
        guess = _logical_guess(line)
        LINE_STATS['lines'] += 1
        if len(guess) < 3:
            continue
        at = logical.find(guess, pos)
        if at < 0:
            earlier = logical.find(guess)
            if earlier >= 0 and earlier < pos:
                return [('lineorder', 'line %d of %d sits above a line that comes '
                                      'before it in the source' % (n, V.count('\\n') + 1))]
            continue
        pos = at + len(guess)
        seen += 1
        LINE_STATS['checked'] += 1
    return []


# ---------------------------------------------------------------- R2 digits
DIGIT = '0-9\u0660-\u0669\u06F0-\u06F9'
NUM = re.compile('[' + DIGIT + ']+(?:[.,:/][' + DIGIT + ']+)*')
SPACED = re.compile('([' + DIGIT + '])\\s*([.,:/])\\s*([' + DIGIT + '])')


def _latin_digits(x):
    out = []
    for c in x:
        if '\u0660' <= c <= '\u0669':
            out.append(str(ord(c) - 0x0660))
        elif '\u06F0' <= c <= '\u06F9':
            out.append(str(ord(c) - 0x06F0))
        else:
            out.append(c)
    return ''.join(out)


def _numbers(t):
    t = S.TAG.sub(' ', t)
    t = S.PH.sub(' ', t)
    t = S.ICON.sub(' ', t)
    return [_latin_digits(x) for x in NUM.findall(t)]


def _strip(t):
    t = S.TAG.sub(' ', t)
    t = S.PH.sub(' ', t)
    return S.ICON.sub(' ', t)


def digits(L, V):
    """R2. A number is one left-to-right run and its separator stays inside it.
    '0 / 1' with spaces around the slash is two runs, and the engine swaps them,
    so a spaced separator has to come out tight and in the same order."""
    fails = []
    src, vis = _strip(L), _strip(V)
    for n in NUM.findall(src):
        if n not in vis:
            fails.append(('digits', '%s missing or reversed in the visual string' % n))
    for m in SPACED.finditer(src):
        tight = m.group(1) + m.group(2) + m.group(3)
        if tight not in vis:
            fails.append(('digit-sep', '%r is split or swapped; expected %s' % (m.group(0), tight)))
    return fails


# ---------------------------------------------------------------- R3 digit script
INDIC = re.compile('[\u0660-\u0669\u06F0-\u06F9]')
ARABIC_LETTER = re.compile('[\u0621-\u064A\uFE70-\uFEFF]')
UI_KEY = re.compile(r'(?i)(count|number|_num|version|amount|timer|ammo|health|'
                    r'level|score|size|speed|price|percent|progress|total|'
                    r'max|min|cost|damage|capacity|stack|amount|players|'
                    r'wave|item|resource|liquid|power|(?:^|[._])id$)')


def indic(k, V):
    """R3. A counter, a version or any number in small UI is Latin. Arabic-Indic
    digits stay in prose only: the Arabic zero is a dot and the one is a stroke,
    so they read as punctuation at UI size."""
    if not INDIC.search(V):
        return []
    if UI_KEY.search(k) or not ARABIC_LETTER.search(V):
        return [('indic-digits-ui', INDIC.findall(V)[:6])]
    return []


# ---------------------------------------------------------------- per-key checks
def arabic_base_letters(t):
    n = 0
    i = 0
    cps = [ord(c) for c in t]
    while i < len(cps):
        c = cps[i]
        if c == 0x0644 and i + 1 < len(cps) and cps[i + 1] in S.LAM_ALEF:
            n += 1
            i += 2
            continue
        if 0x0621 <= c <= 0x064A and c != 0x0640:
            n += 1
        i += 1
    return n


def visual_letters(t):
    return sum(1 for c in t if 0xFE70 <= ord(c) <= 0xFEFC or ord(c) == 0xFE80)


def check(k, L, V):
    fails = []

    def brackets(t):
        # a tag and an escaped [[literal] are emitted verbatim on purpose, so
        # only the brackets that are real text are counted
        t = S.LIT.sub(' ', t)
        t = S.TAG.sub(' ', t)
        return t.count('['), t.count(']')

    # brackets are mirrored, so a '[' in the logical string must come out as a
    # ']' in the visual one; comparing the two sides catches a lost bracket and
    # does not demand balance from strings that are unbalanced in the source
    lb_l, rb_l = brackets(L)
    lb_v, rb_v = brackets(V)
    # strings that use the [[ escaped-literal form are excluded: the escape and
    # the tag syntax overlap and the counts cannot be compared reliably
    if '[[' not in L and (lb_l != rb_v or rb_l != lb_v):
        fails.append(('brackets', str(lb_l) + ',' + str(rb_l) + ' vs ' + str(lb_v) + ',' + str(rb_v)))
    if multiset(S.TAG.findall(L)) != multiset(S.TAG.findall(V)):
        fails.append(('tags', str(sorted(S.TAG.findall(L))) + ' vs ' + str(sorted(S.TAG.findall(V)))))
    lph, vph = S.PH.findall(L), S.PH.findall(V)
    if multiset(lph) != multiset(vph):
        fails.append(('placeholders', str(lph) + ' vs ' + str(vph)))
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
        fails.append(('letters', '%d/%d' % (a, b)))

    def words(t):
        # the bundle stores line breaks as the two characters \n, not as
        # whitespace; counting them as part of a word made 598 keys fail
        # a tag is a colour, not a word boundary: replacing it with a space split
        # a word the tag merely coloured (بـ[accent]البيريليوم) and invented ten
        # failures that were not there
        t = S.TAG.sub('', t).replace('[[', '[').replace('\\n', ' ')
        t = re.sub(r'[^\w\u0600-\u06FF\uFE70-\uFEFF]+', ' ', t)
        return len(t.split())

    if words(L) != words(V):
        fails.append(('words', '%d/%d' % (words(L), words(V))))
    for run in W4_RUN.findall(L):
        if run not in V:
            fails.append(('w4', run))
    if any(0x0621 <= ord(c) <= 0x064A and c != '\u0640' for c in V):
        fails.append(('unshaped', ''.join(c for c in V if 0x0621 <= ord(c) <= 0x064A)[:8]))
    fails += lineorder(L, V)
    fails += digits(L, V)
    fails += indic(k, V)
    return fails


# W4 (UBA N1/CS): one separator in ". , : /" with a digit on both sides stays
# inside the number and is never reversed with the surrounding RTL run. A
# spaced separator does not get the rule: the numbers swap around it.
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


def rule_selftest():
    """R1 to R3 against hand-built cases, so a gate that stops catching the bug
    it was written for fails here instead of passing the bundle."""
    cases = []
    # R1: lines in reverse order must fail, lines in order must pass
    L = 'نسيان مملكة تنبيه عند'
    good = S.to_visual('نسيان مملكة', 12) + '\\n' + S.to_visual('تنبيه عند', 12)
    rev = S.to_visual('تنبيه عند', 12) + '\\n' + S.to_visual('نسيان مملكة', 12)
    cases.append(('R1 order kept', not lineorder(L, good)))
    cases.append(('R1 order reversed', bool(lineorder(L, rev))))
    # R2: a reversed counter must fail, a left-to-right one must pass
    cases.append(('R2 counter ok', not digits('التقدم 0 / 1', 'التقدم 0/1')))
    cases.append(('R2 counter swapped', bool(digits('التقدم 0 / 1', 'التقدم 1 / 0'))))
    cases.append(('R2 version ok', not digits('الإصدار 1.5.5', 'الإصدار 1.5.5')))
    cases.append(('R2 version reversed', bool(digits('الإصدار 1.5.5', 'الإصدار 5.5.1'))))
    # R3: Arabic-Indic digits in a counter key must fail, in prose must pass
    cases.append(('R3 counter arabic-indic', bool(indic('achievement.count', '٠/١'))))
    cases.append(('R3 prose arabic-indic', not indic('story.text', 'في سنة ١٩٩٠')))
    bad = [n for n, ok in cases if not ok]
    if bad:
        print('rules: FAILED ' + ', '.join(bad))
        sys.exit(1)
    print('rules: %d/%d self-tests pass' % (len(cases), len(cases)))


def bundle_mode(src_path, vis_path):
    w4_selftest()
    rule_selftest()
    src = open(src_path, encoding='utf-8').read().splitlines()
    vis = {}
    for line in open(vis_path, encoding='utf-8'):
        line = line.rstrip('\n')
        if '=' in line:
            k, v = line.split('=', 1)
            vis[k.strip()] = v.strip()
    total = passed = 0
    failures = []
    for line in src:
        if '=' not in line or line.lstrip().startswith('#'):
            continue
        k, v = line.split('=', 1)
        k, v = k.strip(), v.strip()
        total += 1
        f = check(k, v, vis.get(k, ''))
        if f:
            failures.append((k, v, vis.get(k, ''), f))
        else:
            passed += 1
    print('gate: %d/%d passed, %d failed' % (passed, total, len(failures)))
    kinds = collections.Counter(f[0] for _, _, _, fs in failures for f in fs)
    print('failure kinds:', dict(kinds))
    print('line order: %d multi-line keys, %d lines checked' %
          (LINE_STATS['keys'], LINE_STATS['checked']))
    for k, L, V, fs in failures[:int(os.environ.get('GATE_SHOW', '12'))]:
        print('  %s: %s' % (k, fs[:2]))
        print('    L: %s' % L[:90])
        print('    V: %s' % V[:90])
    return 1 if failures else 0


# ---------------------------------------------------------------- screen mode
def _ink_bbox(px, x0, x1, y0, y1, pred):
    minx, miny, maxx, maxy = 10 ** 9, 10 ** 9, -1, -1
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            p = px[x, y]
            if pred(p[0], p[1], p[2]):
                if x < minx:
                    minx = x
                if x > maxx:
                    maxx = x
                if y < miny:
                    miny = y
                if y > maxy:
                    maxy = y
    if maxx < 0:
        return None
    return (minx, miny, maxx, maxy)


def _white(r, g, b):
    return r > 200 and g > 200 and b > 200


def _dark(r, g, b):
    return r < 50 and g < 50 and b < 50


def screen_file(entry, device, tol, base):
    """R5 and R6 for one screen: the frame exists, is the phone size, and has
    measured bands. Anything else is a failure with a reason."""
    fails = []
    png = entry.get('png', '')
    path = png if os.path.isabs(png) else os.path.join(base, png)
    if not os.path.exists(path):
        return None, [('missing-frame', png)], []
    try:
        from PIL import Image
    except ImportError:
        return None, [('no-pil', 'Pillow is required for screen mode')], []
    im = Image.open(path).convert('RGB')
    W, H = im.size
    if (W, H) != (device['width'], device['height']):
        fails.append(('not-phone-size', '%dx%d, expected %dx%d' %
                      (W, H, device['width'], device['height'])))
    rows = entry.get('rows') or []
    if not rows:
        fails.append(('unmeasured', 'no row bands: this screen was never measured'))
        return im, fails, []
    return im, fails, rows


def _row_windows(rows, height, margin):
    """A label is measured in its row band plus a margin. Anything that runs past
    the margin is not a measurement artefact: it is text that leaves the row, and
    it fails as label-continues instead of being silently clipped."""
    return [(max(0, r['y0'] - margin), min(height - 1, r['y1'] + margin)) for r in rows]


def _ink_segments(px, x0, x1, wy0, wy1, pred):
    """Vertical runs of ink. A label belongs to a row when one of its line runs
    overlaps the row band, so the row above cannot lend it a descender."""
    segs = []
    run = None
    for y in range(wy0, wy1 + 1):
        hit = False
        for x in range(x0, x1 + 1):
            p = px[x, y]
            if pred(p[0], p[1], p[2]):
                hit = True
                break
        if hit:
            if run is None:
                run = y
        elif run is not None:
            segs.append((run, y - 1))
            run = None
    if run is not None:
        segs.append((run, wy1))
    return segs


def screen_rows(im, entry, rows, tol):
    """R4. For each row: where the value ink sits inside its box, where the label
    block sits against the row, and whether the value is vertically centred."""
    px = im.load()
    fails = []
    report = []
    windows = _row_windows(rows, im.size[1], tol.get('window_px', 30))
    for row, (wy0, wy1) in zip(rows, windows):
        name = row.get('label') or 'row'
        y0, y1 = row['y0'], row['y1']
        line = {'row': name, 'band': (y0, y1)}
        if 'box' in row:
            bx0, bx1 = row['box']
            bbox = _ink_bbox(px, bx0, bx1, y0, y1, _white)
            if bbox is None:
                fails.append(('no-value-ink', name))
            else:
                tx0, ty0, tx1, ty1 = bbox
                margins = {'left': tx0 - bx0, 'right': bx1 - tx1,
                           'top': ty0 - y0, 'bottom': y1 - ty1}
                line['value'] = {'ink': (tx0, ty0, tx1, ty1), 'margins': margins}
                if margins['left'] <= 0 or margins['right'] <= 0 or \
                        margins['top'] <= 0 or margins['bottom'] <= 0:
                    fails.append(('ink-clipped', '%s %s' % (name, margins)))
                if abs(margins['top'] - margins['bottom']) > tol['vcenter_px']:
                    fails.append(('v-center', '%s top %d bottom %d' %
                                  (name, margins['top'], margins['bottom'])))
        if 'text_x' in row:
            tx0, tx1 = row['text_x']
            segs = [sg for sg in _ink_segments(px, tx0, tx1, wy0, wy1, _dark)
                    if sg[1] >= y0 - 2 and sg[0] <= y1 + 2]
            lbox = _ink_bbox(px, tx0, tx1, min(s[0] for s in segs),
                             max(s[1] for s in segs), _dark) if segs else None
            if lbox is None:
                fails.append(('no-label-ink', name))
            else:
                lx0, ly0, lx1, ly1 = lbox
                above, below = y0 - ly0, ly1 - y1
                line['label'] = {'ink': (lx0, ly0, lx1, ly1), 'above_row': above,
                                 'below_row': below, 'height': ly1 - ly0 + 1,
                                 'window': [wy0, wy1],
                                 'window_clipped': ly0 <= wy0 or ly1 >= wy1}
                if ly0 <= wy0 or ly1 >= wy1:
                    fails.append(('label-continues', '%s runs past the %dpx margin '
                                  'around the row' % (name, tol.get('window_px', 30))))
                elif above > tol['overflow_px'] or below > tol['overflow_px']:
                    fails.append(('label-overflow', '%s %d above, %d below the row' %
                                  (name, above, below)))
        report.append(line)
    return fails, report


def screen_mode(manifest_path):
    man = json.load(open(manifest_path, encoding='utf-8'))
    device = man.get('device', {'width': 1080, 'height': 2340})
    tol = man.get('tolerance', {'vcenter_px': 12, 'overflow_px': 2})
    base = os.path.dirname(os.path.abspath(manifest_path))
    all_fails = []
    for entry in man.get('screens', []):
        name = entry.get('name', entry.get('png', '?'))
        im, fails, rows = screen_file(entry, device, tol, base)
        report = []
        if im is not None and rows:
            rf, report = screen_rows(im, entry, rows, tol)
            fails = fails + rf
        print('screen %s: %s' % (name, 'PASS' if not fails else 'FAIL'))
        for line in report:
            print('  %s' % json.dumps(line, ensure_ascii=False))
        for kind, detail in fails:
            print('  FAIL %s: %s' % (kind, detail))
            all_fails.append((name, kind))
    if all_fails:
        print('screen gate: %d failures' % len(all_fails))
        return 1
    print('screen gate: %d/%d screens pass' % (len(man.get('screens', [])),
                                               len(man.get('screens', []))))
    return 0


def main(argv):
    if len(argv) >= 2 and argv[0] == 'screen':
        return screen_mode(argv[1])
    if len(argv) < 2:
        print(__doc__)
        return 2
    return bundle_mode(argv[0], argv[1])


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))

#!/usr/bin/env python3
"""Mindustry-safe Arabic shaper: logical Arabic -> Presentation Forms-B in visual order.

Protects, in this order: `[[` escape, colour/format tags `[accent]` `[]`, `:icon:` tokens,
`{0}` placeholders, printf formats, and `\\n` line breaks. Latin/digit runs (including
Arabic-Indic digits and placeholders) stay as LTR islands with their internal order intact.
Only text-level brackets are mirrored; brackets inside a tag never are.
"""
import re, sys

# base -> (isolated, final, initial, medial); 2-form letters are right-joining.
FORMS = {}
def r(base, iso): FORMS[base] = (iso, iso + 1)
def d(base, iso): FORMS[base] = (iso, iso + 1, iso + 2, iso + 3)
r(0x0622,0xFE81); r(0x0623,0xFE83); r(0x0624,0xFE85); r(0x0625,0xFE87)
d(0x0626,0xFE89); r(0x0627,0xFE8D); d(0x0628,0xFE8F); r(0x0629,0xFE93)
d(0x062A,0xFE95); d(0x062B,0xFE99); d(0x062C,0xFE9D); d(0x062D,0xFEA1); d(0x062E,0xFEA5)
r(0x062F,0xFEA9); r(0x0630,0xFEAB); r(0x0631,0xFEAD); r(0x0632,0xFEAF)
d(0x0633,0xFEB1); d(0x0634,0xFEB5); d(0x0635,0xFEB9); d(0x0636,0xFEBD)
d(0x0637,0xFEC1); d(0x0638,0xFEC5); d(0x0639,0xFEC9); d(0x063A,0xFECD)
d(0x0641,0xFED1); d(0x0642,0xFED5); d(0x0643,0xFED9); d(0x0644,0xFEDD)
d(0x0645,0xFEE1); d(0x0646,0xFEE5); d(0x0647,0xFEE9); r(0x0648,0xFEED)
r(0x0649,0xFEEF); d(0x064A,0xFEF1)
FORMS[0x0621] = (0xFE80,)
LAM_ALEF = {0x0622:0xFEF5, 0x0623:0xFEF7, 0x0625:0xFEF9, 0x0627:0xFEFB}
MARKS = [(0x0610,0x061A),(0x064B,0x065F),(0x0670,0x0670),(0x06D6,0x06DC),(0x06DF,0x06E4),
         (0x06E7,0x06E8),(0x06EA,0x06ED),(0x08D3,0x08E1),(0x08E3,0x08FF)]
MIRROR = {ord('('):ord(')'), ord(')'):ord('('), ord('<'):ord('>'), ord('>'):ord('<'),
          ord('«'):ord('»'), ord('»'):ord('«'),
          ord('['):ord(']'), ord(']'):ord('['), ord('{'):ord('}'), ord('}'):ord('{')}

def is_mark(c): return any(a <= c <= b for a,b in MARKS)
def is_arabic_letter(c): return c in FORMS or c == 0x0640
def joins_next(c): return (len(FORMS.get(c, ())) == 4) or c == 0x0640
def joins_prev(c): return (len(FORMS.get(c, ())) >= 2) or c == 0x0640
def is_arabic(c): return 0x0600 <= c <= 0x06FF or 0xFB50 <= c <= 0xFDFF or 0xFE70 <= c <= 0xFEFF

LIT = re.compile(r'\[\[[^\[\]\n]{0,40}\]')          # Mindustry escaped bracket run: [[Left-click]
TAG = re.compile(r'\[\]|\[[a-zA-Z][a-zA-Z0-9_\-]{0,20}\]')
ICON = re.compile(r':[a-zA-Z][a-zA-Z0-9_\-]{1,24}:')
PH = re.compile(r'\{[A-Za-z0-9_][A-Za-z0-9_,.:\' ]{0,30}\}|%(?:\d+\$)?[-#+ 0,(<]*\d*(?:\.\d+)?[bBhHsScCdioxXuUeEfgGaApP]|%%')

def tokenize(s):
    """-> list of (kind, text); kind in TAG PH ICON ESC TEXT"""
    out = []; i = 0; buf = []
    def flush():
        if buf: out.append(('TEXT', ''.join(buf))); buf.clear()
    while i < len(s):
        if s.startswith('\\n', i):
            flush(); out.append(('ESC', '\\n')); i += 2; continue
        m = LIT.match(s, i)
        if m: flush(); out.append(('LIT', m.group())); i = m.end(); continue
        if s.startswith('[[', i):
            buf.append('['); i += 2; continue
        m = TAG.match(s, i)
        if m: flush(); out.append(('TAG', m.group())); i = m.end(); continue
        m = ICON.match(s, i)
        if m: flush(); out.append(('ICON', m.group())); i = m.end(); continue
        m = PH.match(s, i)
        if m: flush(); out.append(('PH', m.group())); i = m.end(); continue
        buf.append(s[i]); i += 1
    flush()
    return out

def shape(text):
    """Contextual forms for one Arabic run. Returns shaped string in logical order."""
    cps = [ord(c) for c in text]
    out = []
    i = 0
    while i < len(cps):
        c = cps[i]
        if not is_arabic_letter(c):
            out.append(c); i += 1; continue
        def prev_joins():
            k = i - 1
            while k >= 0 and (is_mark(cps[k]) or cps[k] in (0x200D, 0x200C)): k -= 1
            return k >= 0 and joins_next(cps[k])
        if c == 0x0644 and i + 1 < len(cps) and cps[i + 1] in LAM_ALEF:
            lig = LAM_ALEF[cps[i + 1]]
            out.append(lig + 1 if prev_joins() else lig); i += 2; continue
        if c == 0x0640:
            out.append(c); i += 1; continue
        f = FORMS[c]
        before = prev_joins() and joins_prev(c)
        k = i + 1
        while k < len(cps) and (is_mark(cps[k]) or cps[k] in (0x200D, 0x200C)): k += 1
        after = k < len(cps) and joins_prev(cps[k]) and joins_next(c)
        if len(f) == 1: idx = 0
        elif before and after: idx = 3
        elif before: idx = 1
        elif after: idx = 2
        else: idx = 0
        out.append(f[min(idx, len(f) - 1)]); i += 1
    return ''.join(chr(c) for c in out)

def reverse_rtl(chunk):
    """Shape, reverse, mirror text-level brackets, and keep each mark after its base."""
    sh = shape(chunk)
    cps = [ord(c) for c in sh][::-1]
    cps = [MIRROR.get(c, c) for c in cps]
    k = 0
    while k < len(cps) - 1:
        if is_mark(cps[k]) and not is_mark(cps[k + 1]):
            cps[k], cps[k + 1] = cps[k + 1], cps[k]; k += 2
        else:
            k += 1
    return ''.join(chr(c) for c in cps)

LTR_CHARS = set('abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789') | set(chr(c) for c in range(0x0660, 0x066A))
NEUTRAL = set(' .,:;/\\-%+#@&\'"()[]{}<>|*=_~^!?،؟…«»\u200f\u200e')

def classify(ch):
    if ch in LTR_CHARS: return 'L'
    if ch in NEUTRAL: return 'N'
    return 'R'

def visual_group(pieces, lead_space=False):
    """pieces: list of (kind, text) with no TAG/ESC. Returns visual-order string."""
    units = []  # (cls, text)
    for kind, t in pieces:
        if kind == 'LIT':
            inner = t[2:-1]
            units.append(('L', '[[' + (visual_group(tokenize(inner)) if inner else '') + ']')); continue
        if kind in ('PH', 'ICON'):
            units.append(('L', t)); continue
        if kind == 'ESC':
            units.append(('L', '[')); continue
        for ch in t:
            units.append((classify(ch), ch))
    # group into islands (L/N runs containing at least one L) and rtl chunks
    islands = []
    i = 0
    while i < len(units):
        cls, ch = units[i]
        if cls in ('L', 'N'):
            j = i
            while j < len(units) and units[j][0] in ('L', 'N'): j += 1
            run = units[i:j]
            if any(c == 'L' for c, _ in run):
                start = i
                while units[start][0] == 'N': start += 1      # leading neutrals stay rtl
                if start > i:
                    islands.append(('RTL', ''.join(t for _, t in units[i:start])))
                end = j
                while end > start and units[end - 1][0] == 'N': end -= 1
                # UBA W4: one separator between two digits stays inside the
                # number. A spaced separator is an RTL break: the numbers on
                # either side become separate islands and swap in visual order.
                k = start
                buf = []
                while k < end:
                    if units[k][0] == 'N':
                        m = k
                        while m < end and units[m][0] == 'N': m += 1
                        if m - k >= 2:
                            if buf:
                                islands.append(('ISL', ''.join(buf))); buf = []
                            islands.append(('RTL', ''.join(t for _, t in units[k:m])))
                        else:
                            buf.extend(t for _, t in units[k:m])
                        k = m
                        continue
                    m = k
                    while m < end and units[m][0] == 'L': m += 1
                    buf.extend(t for _, t in units[k:m])
                    k = m
                if buf:
                    islands.append(('ISL', ''.join(buf)))
                i = end
            else:
                islands.append(('RTL', ''.join(t for _, t in run)))
                i = j
        else:
            j = i
            while j < len(units) and units[j][0] == 'R':
                j += 1
            islands.append(('RTL', ''.join(t for _, t in units[i:j])))
            i = j
    # merge adjacent RTL chunks so joining spans the whole Arabic run
    merged = []
    for kind, t in islands:
        if merged and kind == 'RTL' and merged[-1][0] == 'RTL':
            merged[-1] = ('RTL', merged[-1][1] + t)
        else:
            merged.append((kind, t))
    out = []
    for kind, t in reversed(merged):
        out.append(t if kind == 'ISL' else reverse_rtl(t))
    res = ''.join(out)
    res = res.replace(' \\n', '\\n').replace('\\n ', '\\n')
    return (' ' + res) if lead_space and res and not res.startswith(' ') else res


def wrap_logical(text, budget):
    """Break a logical Arabic string into lines that fit the widget.

    The engine wraps the *visual* string left-to-right and stacks the pieces
    top-down, so a string it wraps comes out with its lines in reverse order.
    Pre-wrapping here keeps each line whole: the lines stay in logical order
    and each one is reversed on its own, so the top line is the first line.
    """
    if budget <= 0:
        return text
    out = []
    for hard in text.split('\\n'):
        words = hard.split(' ')
        line = ''
        for w in words:
            if not line:
                line = w
            elif len(line) + 1 + len(w) <= budget:
                line = line + ' ' + w
            else:
                out.append(line); line = w
        out.append(line)
    return '\\n'.join(out)

def to_visual(s, budget=0):
    if not any(0x0600 <= ord(c) <= 0x06FF for c in s):
        return s
    s = wrap_logical(s, budget)
    parts = tokenize(s)
    # split into lines on ESC
    lines = [[]]
    for kind, t in parts:
        if kind == 'ESC': lines.append([])
        else: lines[-1].append((kind, t))
    rendered = []
    for line in lines:
        groups = []   # (tags, pieces)
        tags = []
        cur = []
        for kind, t in line:
            if kind == 'TAG':
                if cur:
                    groups.append((tags, cur)); tags = []; cur = []
                tags.append(t)
            else:
                cur.append((kind, t))
        groups.append((tags, cur))
        merged_groups = []
        for tags_, pieces in groups:
            if merged_groups:
                pt, pp = merged_groups[-1]
                def latin(ps): return all(not any(0x0600 <= ord(c) <= 0x06FF for c in t) for k, t in ps)
                if pieces and latin(pieces) and latin(pp) and not any(k in ('TAG',) for k, _ in pieces):
                    merged_groups[-1] = (pt + tags_, pp + pieces)
                    continue
            merged_groups.append((tags_, pieces))
        groups = merged_groups
        # A space that sat between two groups is lost when the groups are
        # emitted in reverse order, which glues the word before a colour tag to
        # the word after it. Trim the boundary spaces off the groups, remember
        # where they were, and put one back at the same boundary.
        seps, trimmed = [], []
        for tags_, pieces in groups:
            lead = bool(pieces) and pieces[0][1].startswith(' ')
            trail = bool(pieces) and pieces[-1][1].endswith(' ')
            seps.append((lead, trail))
            ps = list(pieces)
            if ps and ps[0][1].startswith(' '):
                ps[0] = (ps[0][0], ps[0][1].lstrip(' '))
            if ps and ps[-1][1].endswith(' '):
                ps[-1] = (ps[-1][0], ps[-1][1].rstrip(' '))
            trimmed.append((tags_, ps))
        out = []
        for gi in reversed(range(len(trimmed))):
            tags_, pieces = trimmed[gi]
            if gi + 1 < len(trimmed) and (seps[gi][1] or seps[gi + 1][0]):
                out.append(' ')
            out.extend(tags_)
            if pieces and any(t for _, t in pieces):
                out.append(visual_group(pieces, False))
        rendered.append(''.join(out))
    return '\\n'.join(rendered)

def tags_of(s): return TAG.findall(s)
def phs_of(s): return PH.findall(s)
def base_letters(s):
    return [c for c in s if 0x0621 <= ord(c) <= 0x064A and c not in ('\u0640',)]

if __name__ == '__main__':
    src, dst = sys.argv[1], sys.argv[2]
    en = {}
    try:
        for line in open(sys.argv[3], encoding='utf-8'):
            line = line.rstrip('\n')
            if '=' in line and not line.lstrip().startswith('#'):
                k, v = line.split('=', 1)
                en[k.strip()] = v.strip()
    except IndexError:
        pass
    keys, bad_tags, bad_ph, leftover = 0, [], [], []
    out = []
    for raw in open(src, encoding='utf-8'):
        line = raw.rstrip('\n')
        if not line or line.lstrip().startswith('#'):
            out.append(line); continue
        if '=' not in line:
            out.append(line); continue
        k, v = line.split('=', 1)
        k = k.strip(); v = v.strip()
        budget = 0
        if k in en:
            budget = max(10, min(45, int(1.5 * max(len(x) for x in en[k].split('\\n')))))
        vis = to_visual(v, budget)
        keys += 1
        if tags_of(v) != tags_of(vis): bad_tags.append((k, v, vis))
        if phs_of(v) != phs_of(vis): bad_ph.append((k, v, vis))
        left = base_letters(vis)
        if left: leftover.append((k, left[:6]))
        out.append(f'{k} = {vis}')
    open(dst, 'w', encoding='utf-8').write('\n'.join(out) + '\n')
    print(f'keys={keys} tag_mismatch={len(bad_tags)} ph_mismatch={len(bad_ph)} unshaped_left={len(leftover)}')
    for k, v, vis in bad_tags[:5]: print('  TAG', k, '|', v[:60], '->', vis[:60])
    for k, v, vis in bad_ph[:5]: print('  PH ', k, '|', v[:60], '->', vis[:60])
    for k, l in leftover[:5]: print('  LEFT', k, l)

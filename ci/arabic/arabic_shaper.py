"""Port of app/src/main/java/com/omega/arabify/ArabicShaper.kt (toVisual)."""
import re

FORMS = {}
def _r(base, iso): FORMS[base] = [iso, iso + 1]
def _d(base, iso): FORMS[base] = [iso, iso + 1, iso + 2, iso + 3]
FORMS[0x0621] = [0xFE80]
_r(0x0622,0xFE81); _r(0x0623,0xFE83); _r(0x0624,0xFE85); _r(0x0625,0xFE87)
_d(0x0626,0xFE89); _r(0x0627,0xFE8D); _d(0x0628,0xFE8F); _r(0x0629,0xFE93)
_d(0x062A,0xFE95); _d(0x062B,0xFE99); _d(0x062C,0xFE9D); _d(0x062D,0xFEA1); _d(0x062E,0xFEA5)
_r(0x062F,0xFEA9); _r(0x0630,0xFEAB); _r(0x0631,0xFEAD); _r(0x0632,0xFEAF)
_d(0x0633,0xFEB1); _d(0x0634,0xFEB5); _d(0x0635,0xFEB9); _d(0x0636,0xFEBD)
_d(0x0637,0xFEC1); _d(0x0638,0xFEC5); _d(0x0639,0xFEC9); _d(0x063A,0xFECD)
_d(0x0641,0xFED1); _d(0x0642,0xFED5); _d(0x0643,0xFED9); _d(0x0644,0xFEDD)
_d(0x0645,0xFEE1); _d(0x0646,0xFEE5); _d(0x0647,0xFEE9); _r(0x0648,0xFEED)
_r(0x0649,0xFEEF); _d(0x064A,0xFEF1)
LAM_ALEF = {0x0622:0xFEF5, 0x0623:0xFEF7, 0x0625:0xFEF9, 0x0627:0xFEFB}
PLACEHOLDER = re.compile(r"\{[^}]*\}|%(\d+\$)?[-#+ 0,(]*\d*(\.\d+)?[sdfxXc%]|\\n|\n")
MIRROR = {'(' :')', ')':'(', '<':'>', '>':'<', '«':'»', '»':'«'}

def is_mark(c): return 0x064B <= c <= 0x065F or c == 0x0670
def is_arabic_letter(c): return c in FORMS or c == 0x0640
def joins_next(c): return len(FORMS.get(c, [])) == 4 or c == 0x0640
def joins_prev(c): return len(FORMS.get(c, [])) >= 2 or c == 0x0640

def _prev_joins(cps, i):
    k = i - 1
    while k >= 0 and is_mark(cps[k]): k -= 1
    return k >= 0 and joins_next(cps[k])

def shape(t):
    cps = [ord(ch) for ch in t]
    out = []
    i = 0
    while i < len(cps):
        c = cps[i]
        if not is_arabic_letter(c):
            out.append(c); i += 1; continue
        if c == 0x0644 and i + 1 < len(cps) and cps[i + 1] in LAM_ALEF:
            lig = LAM_ALEF[cps[i + 1]]
            out.append(lig + 1 if _prev_joins(cps, i) else lig)
            i += 2; continue
        if c == 0x0640:
            out.append(c); i += 1; continue
        f = FORMS[c]
        before = _prev_joins(cps, i) and joins_prev(c)
        k = i + 1
        while k < len(cps) and is_mark(cps[k]): k += 1
        after = k < len(cps) and joins_prev(cps[k]) and joins_next(c)
        idx = 0 if len(f) == 1 else (3 if (before and after) else (1 if before else (2 if after else 0)))
        out.append(f[min(idx, len(f) - 1)])
        i += 1
    return "".join(chr(x) for x in out)

# connectors that belong to a Latin/number span: splitting an email, URL or
# version number on these reverses the parts (anukendev@gmail.com -> com.gmail@...)
CONNECTORS = set("@./:+-_%~#?=&,;'\"")

def is_arabic_digit(ch):
    c = ord(ch)
    return 0x0660 <= c <= 0x0669 or 0x06F0 <= c <= 0x06F9

def is_rtl(ch):
    c = ord(ch)
    if is_arabic_digit(ch):
        return False          # digits read left-to-right inside RTL text
    return 0x0600 <= c <= 0x06FF or 0xFB50 <= c <= 0xFDFF or 0xFE70 <= c <= 0xFEFF

def in_ltr_span(ch):
    return (not is_rtl(ch)) and (ch.isalnum() or ch in CONNECTORS)

# A backslash escape (\u26A0, \\, \n) is one unit. Reversing a line used to split
# it: \u26A0 came out as u26A0\ because the alnum part is re-reversed as an LTR
# span and the backslash is not part of it. Protect the escape before the
# reversal and put it back afterwards, so it survives as one unit and only its
# position in the line changes.
ESCAPE_RE = re.compile(r'\\u[0-9A-Fa-f]{4}|\\\\')
PROTECT_BASE = 0xE000

def reorder(t):
    protected = []

    def _protect(m):
        protected.append(m.group(0))
        return chr(PROTECT_BASE + len(protected) - 1)

    if protected is not None:
        t = ESCAPE_RE.sub(_protect, t)
    rev = t[::-1]
    out = []
    i = 0
    while i < len(rev):
        ch = rev[i]
        if in_ltr_span(ch):
            j = i
            while j < len(rev) and in_ltr_span(rev[j]): j += 1
            out.append(rev[i:j][::-1]); i = j
        else:
            out.append(MIRROR.get(ch, ch)); i += 1
    s = list("".join(out))
    k = 0
    while k < len(s) - 1:
        if is_mark(ord(s[k])) and not is_mark(ord(s[k + 1])):
            s[k], s[k + 1] = s[k + 1], s[k]; k += 2
        else:
            k += 1
    result = "".join(s)
    for i, esc in enumerate(protected):
        result = result.replace(chr(PROTECT_BASE + i), esc)
    return result

def to_visual(text):
    if not any(0x0600 <= ord(ch) <= 0x06FF for ch in text):
        return text
    return "\n".join(_visual_line(line) for line in text.split("\n"))

def _segments(line):
    segs, last = [], 0
    for m in PLACEHOLDER.finditer(line):
        if m.start() > last: segs.append((line[last:m.start()], False))
        segs.append((m.group(0), True))
        last = m.end()
    if last < len(line): segs.append((line[last:], False))
    return segs

def _has_rtl(t):
    return any(0x0600 <= ord(ch) <= 0x06FF or 0xFB50 <= ord(ch) <= 0xFDFF or 0xFE70 <= ord(ch) <= 0xFEFF for ch in t)

def _runs(line):
    """Group the line into alternating runs. A run is either a stretch of Latin
    text, placeholders and the separators between them, or a stretch that
    contains Arabic. Mindustry has no bidi, so an LTR run must stay in its own
    order and only the runs swap places; reversing inside the run is what turns
    {0}/{1} into {1}/{0} and shows a wave counter as 10/3."""
    runs, cur, cur_ltr = [], "", None
    for t, ph in _segments(line):
        ltr = ph or not _has_rtl(t)
        if cur_ltr is None or ltr == cur_ltr:
            cur += t; cur_ltr = ltr
        else:
            runs.append((cur, cur_ltr)); cur, cur_ltr = t, ltr
    if cur: runs.append((cur, cur_ltr))
    return runs

def _visual_line(line):
    out = []
    for t, ltr in reversed(_runs(line)):
        out.append(t if ltr else reorder(shape(t)))
    return "".join(out)

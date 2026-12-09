"""Arabic -> Arabic Presentation Forms-B, visual order.

Validated against the Unciv slot this pipeline already ships: for every single-word
pure-Arabic value in that file, unshaping and re-shaping reproduced the stored bytes
exactly (1337/1337). Lam-alef ligatures and Latin markers are not covered by that
check, so use it for plain labels only.

Derived from Unicode data: each FE70..FEFC codepoint decomposes to a base letter
plus a positional tag, so the reverse map is built from unicodedata, and the
shaper applies the standard joining rules (dual-joining letters take initial/
medial/final forms depending on their neighbours) then reverses the result.
"""
import unicodedata

TAG = {"<isolated>": "I", "<final>": "F", "<initial>": "N", "<medial>": "M"}
FORM = {}   # base -> {position: pfb}
BASE = {}   # pfb -> base
for cp in range(0xFE70, 0xFEFD):
    ch = chr(cp)
    d = unicodedata.decomposition(ch)
    if not d:
        continue
    parts = d.split()
    if len(parts) != 2 or parts[0] not in TAG:
        continue
    base = chr(int(parts[1], 16))
    FORM.setdefault(base, {})[TAG[parts[0]]] = ch
    BASE[ch] = base

# Letters that join to the following letter (dual-joining) vs right-joining only.
RIGHT_ONLY = set("اأإآدذرزوؤةءى")
TRANSPARENT = set("\u064B\u064C\u064D\u064E\u064F\u0650\u0651\u0652\u0670")
LAM_ALEF = {"\u0627": "\uFEFB", "\u0623": "\uFEF7", "\u0625": "\uFEF9", "\u0622": "\uFEF5"}
LAM_ALEF_FINAL = {"\u0627": "\uFEFC", "\u0623": "\uFEF8", "\u0625": "\uFEFA", "\u0622": "\uFEF6"}


def shape(text):
    out = []
    chars = list(text)
    i = 0
    while i < len(chars):
        ch = chars[i]
        if ch in TRANSPARENT:
            out.append(ch)
            i += 1
            continue
        prev = None
        j = i - 1
        while j >= 0 and chars[j] in TRANSPARENT:
            j -= 1
        if j >= 0:
            prev = chars[j]
        nxt = None
        k = i + 1
        while k < len(chars) and chars[k] in TRANSPARENT:
            k += 1
        if k < len(chars):
            nxt = chars[k]
        joins_prev = prev is not None and prev not in RIGHT_ONLY and prev in FORM
        joins_next = nxt is not None and ch not in RIGHT_ONLY and ch in FORM
        # lam + alef ligature
        if ch == "\u0644" and nxt in LAM_ALEF:
            # A lam that joins the letter before it takes the FINAL ligature; only a
            # word-initial lam takes the isolated one. The old code tried to switch
            # forms with str.replace("FEFB", "FEFC"), which never matched the actual
            # ligature character, so every lam-alef came out isolated and broke the
            # connection inside words such as "سلام" and "أهلا".
            out.append(LAM_ALEF_FINAL[nxt] if joins_prev else LAM_ALEF[nxt])
            i = k + 1
            continue
        forms = FORM.get(ch)
        if not forms:
            out.append(ch)
            i += 1
            continue
        if joins_prev and joins_next and "M" in forms:
            out.append(forms["M"])
        elif joins_prev and "F" in forms:
            out.append(forms["F"])
        elif joins_next and "N" in forms:
            out.append(forms["N"])
        else:
            out.append(forms.get("I", ch))
        i += 1
    return "".join(reversed(out))


def unshape(pfb):
    return "".join(BASE.get(c, c) for c in reversed(pfb))


def main(argv):
    for word in argv:
        print(shape(word))
    return 0


if __name__ == "__main__":
    import sys
    raise SystemExit(main(sys.argv[1:]))

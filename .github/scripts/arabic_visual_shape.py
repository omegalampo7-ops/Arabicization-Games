#!/usr/bin/env python3
"""Turn logical Arabic into the visual order a non-shaping renderer needs.

Unity's TextMeshPro draws a string left to right and does no Arabic joining or
bidi reordering, so a raw Arabic literal comes out as isolated letters in
logical order (reading backwards). This module produces the string such a
renderer needs:

  * every letter is replaced by its contextual form from Arabic Presentation
    Forms-B (U+FE80..U+FEFC): isolated, final, initial or medial, with the
    lam-alef ligatures as single characters;
  * the glyph sequence is reversed into visual order, while runs of Latin
    letters, digits and neutrals keep their own left-to-right order so numbers
    and Latin words inside Arabic are not mirrored;
  * the result is padded with spaces so it still fits the exact byte budget of
    the English literal it replaces.

Usage:
  arabic_visual_shape.py "مرحبا بك" --budget 60
"""
from __future__ import annotations

import argparse
import sys

# base letter -> (isolated, final, initial, medial); None where a form does not exist
FORMS: dict[str, tuple[str, str, str, str | None]] = {
    "\u0621": ("\ufe80", "", "", None),          # hamza
    "\u0622": ("\ufe81", "\ufe82", "", None),    # alef madda
    "\u0623": ("\ufe83", "\ufe84", "", None),    # alef hamza above
    "\u0624": ("\ufe85", "\ufe86", "", None),    # waw hamza
    "\u0625": ("\ufe87", "\ufe88", "", None),    # alef hamza below
    "\u0626": ("\ufe89", "\ufe8a", "\ufe8b", "\ufe8c"),
    "\u0627": ("\ufe8d", "\ufe8e", "", None),    # alef
    "\u0628": ("\ufe8f", "\ufe90", "\ufe91", "\ufe92"),
    "\u0629": ("\ufe93", "\ufe94", "", None),    # taa marbuta
    "\u062a": ("\ufe95", "\ufe96", "\ufe97", "\ufe98"),
    "\u062b": ("\ufe99", "\ufe9a", "\ufe9b", "\ufe9c"),
    "\u062c": ("\ufe9d", "\ufe9e", "\ufe9f", "\ufea0"),
    "\u062d": ("\ufea1", "\ufea2", "\ufea3", "\ufea4"),
    "\u062e": ("\ufea5", "\ufea6", "\ufea7", "\ufea8"),
    "\u062f": ("\ufea9", "\ufeaa", "", None),
    "\u0630": ("\ufeab", "\ufeac", "", None),
    "\u0631": ("\ufead", "\ufeae", "", None),
    "\u0632": ("\ufeaf", "\ufeb0", "", None),
    "\u0633": ("\ufeb1", "\ufeb2", "\ufeb3", "\ufeb4"),
    "\u0634": ("\ufeb5", "\ufeb6", "\ufeb7", "\ufeb8"),
    "\u0635": ("\ufeb9", "\ufeba", "\ufebb", "\ufebc"),
    "\u0636": ("\ufebd", "\ufebe", "\ufebf", "\ufec0"),
    "\u0637": ("\ufec1", "\ufec2", "\ufec3", "\ufec4"),
    "\u0638": ("\ufec5", "\ufec6", "\ufec7", "\ufec8"),
    "\u0639": ("\ufec9", "\ufeca", "\ufecb", "\ufecc"),
    "\u063a": ("\ufecd", "\ufece", "\ufecf", "\ufed0"),
    "\u0641": ("\ufed1", "\ufed2", "\ufed3", "\ufed4"),
    "\u0642": ("\ufed5", "\ufed6", "\ufed7", "\ufed8"),
    "\u0643": ("\ufed9", "\ufeda", "\ufedb", "\ufedc"),
    "\u0644": ("\ufedd", "\ufede", "\ufedf", "\ufee0"),
    "\u0645": ("\ufee1", "\ufee2", "\ufee3", "\ufee4"),
    "\u0646": ("\ufee5", "\ufee6", "\ufee7", "\ufee8"),
    "\u0647": ("\ufee9", "\ufeea", "\ufeeb", "\ufeec"),
    "\u0648": ("\ufeed", "\ufeee", "", None),
    "\u0649": ("\ufeef", "\ufef0", "", None),    # alef maksura
    "\u064a": ("\ufef1", "\ufef2", "\ufef3", "\ufef4"),
}

# lam + alef family: (isolated, final)
LAM_ALEF = {
    "\u0622": ("\ufef5", "\ufef6"),
    "\u0623": ("\ufef7", "\ufef8"),
    "\u0625": ("\ufef9", "\ufefa"),
    "\u0627": ("\ufefb", "\ufefc"),
}

# letters that never join to the following letter
NON_JOINING_FORWARD = set("اآأإؤدذرزوؤةءى")

DIACRITICS = set("\u064b\u064c\u064d\u064e\u064f\u0650\u0651\u0652\u0653\u0654\u0655\u0670")


def _joins_forward(ch: str) -> bool:
    """True when this character can connect to the character after it."""
    if ch in LAM_ALEF:
        return False
    if ch in FORMS:
        return FORMS[ch][2] != "" or ch not in NON_JOINING_FORWARD and FORMS[ch][2] != ""
    return False


def _joins_backward(ch: str) -> bool:
    """True when this character can connect to the character before it."""
    if ch in FORMS:
        return FORMS[ch][1] != ""
    return False


def shape(text: str) -> list[str]:
    """Return the contextual glyphs of a logical Arabic string, in logical order."""
    chars = [c for c in text if c not in DIACRITICS]
    glyphs: list[str] = []
    i = 0
    while i < len(chars):
        ch = chars[i]
        prev_char = chars[i - 1] if i > 0 else ""
        # lam + alef ligature
        if ch == "\u0644" and i + 1 < len(chars) and chars[i + 1] in LAM_ALEF:
            isolated, final = LAM_ALEF[chars[i + 1]]
            connected = bool(prev_char) and _joins_forward(prev_char)
            glyphs.append(final if connected else isolated)
            i += 2
            continue
        forms = FORMS.get(ch)
        if forms is None:
            glyphs.append(ch)
            i += 1
            continue
        isolated, final, initial, medial = forms
        next_char = chars[i + 1] if i + 1 < len(chars) else ""
        prev_connects = bool(prev_char) and _joins_forward(prev_char)
        next_connects = bool(next_char) and _joins_backward(next_char)
        if prev_connects and next_connects and medial:
            glyphs.append(medial)
        elif prev_connects:
            glyphs.append(final)
        elif next_connects and initial:
            glyphs.append(initial)
        else:
            glyphs.append(isolated)
        i += 1
    return glyphs


def _is_ltr_run(ch: str) -> bool:
    """Latin letters, digits and neutrals that must keep their own order."""
    return ch.isascii() and (ch.isalnum() or ch in "+-.,:/%$#@")


def to_visual(text: str) -> str:
    """Reverse into visual order, keeping Latin/digit runs left to right."""
    glyphs = shape(text)
    out: list[str] = []
    i = len(glyphs) - 1
    while i >= 0:
        if _is_ltr_run(glyphs[i]):
            j = i
            while j >= 0 and _is_ltr_run(glyphs[j]):
                j -= 1
            out.extend(glyphs[j + 1:i + 1])
            i = j
        else:
            out.append(glyphs[i])
            i -= 1
    return "".join(out)


def fit_to_budget(text: str, budget: int) -> bytes:
    encoded = text.encode("utf-8")
    if len(encoded) > budget:
        raise SystemExit(
            f"shaped text needs {len(encoded)} bytes but the slot is {budget}: {text!r}"
        )
    return encoded + b" " * (budget - len(encoded))


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("text")
    parser.add_argument("--budget", type=int)
    args = parser.parse_args()
    visual = to_visual(args.text)
    if args.budget:
        data = fit_to_budget(visual, args.budget)
        print(f"visual={visual!r} bytes={len(data)}")
    else:
        print(visual)
        print(f"bytes={len(visual.encode('utf-8'))}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

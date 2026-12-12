"""Check that each key speaks the register the register document assigns it.

docs/TRANSLATION-REGISTER.md splits the bundle in two: colloquial Egyptian for
short, in-the-moment text (hint., sector., setting., rules., confirmations) and
plain MSA for reference and diagnostic text (laccess., mod.*, asset.). Mixing the
two inside one domain reads as if two different people wrote the game.

This is a marker check, not a judge: it finds the obvious markers of the other
register. A hit is a place to look, not proof of a fault.

Usage: python3 ci/arabic/check_register.py BUNDLE.properties
Exit 1 when a domain carries markers of the other register.
"""
import re
import sys
import unicodedata

COLLOQUIAL = ('hint.', 'sector.', 'setting.', 'rules.')
COLLOQUIAL_SUFFIX = ('.confirm',)
COLLOQUIAL_EXACT = ('mod.missing',)
MSA = ('laccess.', 'mod.', 'asset.')

EGYPTIAN = re.compile(
    r'\b(مش|عشان|اللي|ده|دي|دلوقتي|بتاع|كده|عايز|عاوز|خليك|هات|حط|بص|لسه|برضه|مانفعش|مفيش)\b'
    r'|\bبيت\b|\bهيت|\bهت[شت]'
)
ARABIC_MSA = re.compile(
    r'\b(هذا|هذه|ذلك|تلك|هؤلاء|يمكنك|الذي|التي|الذين|سوف|يجب|لم يتم|قام)\b'
)


def load(path):
    out = {}
    for line in open(path, encoding='utf-8').read().split('\n'):
        if ' = ' in line and not line.lstrip().startswith('#'):
            k, v = line.split(' = ', 1)
            out[k.strip()] = v.strip()
    return out


def domain(key):
    if key in COLLOQUIAL_EXACT:
        return 'colloquial'
    for suffix in COLLOQUIAL_SUFFIX:
        if key.endswith(suffix):
            return 'colloquial'
    for prefix in COLLOQUIAL:
        if key.startswith(prefix):
            return 'colloquial'
    for prefix in MSA:
        if key.startswith(prefix):
            return 'msa'
    return None


def main(path):
    data = load(path)
    wrong_msa_in_colloquial = []
    wrong_egyptian_in_msa = []
    for key, value in data.items():
        kind = domain(key)
        if kind is None:
            continue
        flat = unicodedata.normalize('NFKC', value)
        if kind == 'colloquial' and ARABIC_MSA.search(flat):
            wrong_msa_in_colloquial.append((key, ARABIC_MSA.search(flat).group(0), value))
        if kind == 'msa' and EGYPTIAN.search(flat):
            wrong_egyptian_in_msa.append((key, EGYPTIAN.search(flat).group(0), value))
    print('%s: MSA markers in colloquial keys: %d | Egyptian markers in MSA keys: %d'
          % (path.split('/')[-1], len(wrong_msa_in_colloquial), len(wrong_egyptian_in_msa)))
    for label, rows in (('MSA in a colloquial key', wrong_msa_in_colloquial),
                        ('Egyptian in an MSA key', wrong_egyptian_in_msa)):
        for key, marker, value in rows[:12]:
            print('  [%s] %-38s %s' % (label, key, marker))
            print('      %s' % value[:100])
    return 1 if (wrong_msa_in_colloquial or wrong_egyptian_in_msa) else 0


if __name__ == '__main__':
    if len(sys.argv) != 2:
        sys.exit('usage: check_register.py BUNDLE.properties')
    sys.exit(main(sys.argv[1]))

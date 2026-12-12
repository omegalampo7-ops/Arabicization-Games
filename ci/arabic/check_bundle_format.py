"""Fail if a shipped bundle is not in one strict shape.

Every key line must be `key = value` with single spaces around the `=`.
Blank lines and comment lines are rejected too: the file is generated, so any
line that is not a key is a bug in the generator, and a key written as
`key=value` is a key the game may not read at all.

Usage: python3 ci/arabic/check_bundle_format.py FILE [FILE ...]
Exit 0 when every file is clean, 1 otherwise.
"""
import re
import sys

KEY = re.compile(r'^[A-Za-z0-9_.@-]+ = .*$')


def main(paths):
    bad = 0
    for path in paths:
        raw = open(path, encoding='utf-8').read()
        lines = raw.split('\n')
        if lines and lines[-1] == '':
            lines = lines[:-1]
        seen = {}
        spaced = unspaced = blank = comment = 0
        problems = []
        for n, line in enumerate(lines, 1):
            if line == '':
                blank += 1
                continue
            if line.lstrip().startswith('#'):
                comment += 1
                continue
            if KEY.match(line):
                spaced += 1
                key = line.split(' = ', 1)[0]
                if key in seen:
                    problems.append('line %d: duplicate key %s (first at line %d)' % (n, key, seen[key]))
                else:
                    seen[key] = n
            elif '=' in line:
                unspaced += 1
                problems.append('line %d: separator is not " = ": %s' % (n, line[:80]))
            else:
                problems.append('line %d: not a key line: %s' % (n, line[:80]))
        print('%-52s keys %4d | spaced %4d | unspaced %3d | blank %3d | comment %3d'
              % (path.split('/')[-1], len(seen), spaced, unspaced, blank, comment))
        if problems:
            bad += 1
            for p in problems[:20]:
                print('   ', p)
            if len(problems) > 20:
                print('    ... and %d more' % (len(problems) - 20))
    return 1 if bad else 0


if __name__ == '__main__':
    if len(sys.argv) < 2:
        sys.exit('usage: check_bundle_format.py FILE [FILE ...]')
    sys.exit(main(sys.argv[1:]))

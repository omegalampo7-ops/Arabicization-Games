"""Build 0.4.8: the three register deviations, nothing else."""
import hashlib
import sys

sys.path.insert(0, '/tmp/mind/ci/arabic')
from shaper2 import to_visual_v2  # noqa: E402

LOG_IN = '/tmp/mind/ci/bundle_ar-0.4.7.logical.properties'
VIS_IN = '/tmp/mind/ci/bundle_ar-0.4.7.visual.properties'
LOG_OUT = '/tmp/mind/ci/bundle_ar-0.4.8.logical.properties'
VIS_OUT = '/tmp/mind/ci/bundle_ar-0.4.8.visual.properties'

FIXES = {
    'map.delete.confirm': (
        'متأكد إنك عايز تحذف الخريطة؟ مفيش رجوع بعد كده!',
    ),
    'rules.nomusic.info': (
        'بيقفل كل تشغيل موسيقى تلقائي.\\nمفيد للخرائط اللي فيها موسيقى مخصصة شغالة بالمعالجات.',
    ),
    'rules.randomwaveai.info': (
        'بيخلي الوحدات اللي بتظهر في الموجات تستهدف مباني عشوائية بدل ما تهاجم النواة أو مولدات الطاقة على طول.',
    ),
}


def load_lines(path):
    out = []
    for ln in open(path, encoding='utf-8').read().split('\n'):
        if ln == '':
            continue
        k, v = ln.split(' = ', 1)
        out.append([k, v])
    return out


def main():
    logical = load_lines(LOG_IN)
    visual = load_lines(VIS_IN)
    vmap = dict(visual)
    seen = set()
    new_logical = []
    for k, v in logical:
        if k in FIXES:
            v = FIXES[k][0]
            seen.add(k)
            vmap[k] = to_visual_v2(v)
        new_logical.append([k, v])
    missing = set(FIXES) - seen
    if missing:
        sys.exit('keys not found: %s' % missing)
    new_visual = [[k, vmap[k]] for k, _ in new_logical]
    for path, rows in ((LOG_OUT, new_logical), (VIS_OUT, new_visual)):
        with open(path, 'w', encoding='utf-8') as f:
            f.write('\n'.join('%s = %s' % (k, v) for k, v in rows) + '\n')
        h = hashlib.sha256(open(path, 'rb').read()).hexdigest()
        print('%-52s %d keys  sha256 %s' % (path.split('/')[-1], len(rows), h))
    for k in FIXES:
        print('---', k)
        print('  LOG:', dict(new_logical)[k])
        print('  VIS:', vmap[k])


if __name__ == '__main__':
    main()

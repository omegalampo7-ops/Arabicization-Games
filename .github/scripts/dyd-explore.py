#!/usr/bin/env python3
"""Walk the path a person actually takes in discover-your-disease and photograph it.

The app's own ci/drive.py runs first and its checks still decide the lane. This probe exists
because that driver never gets back to the picker once the results screen is open: in runs
48363815029 and 48366332502 every later step (name search, common condition, suicidal ideation,
the empty search) was executed against the results screen, so those screens were never seen.
Here every step first proves the picker is on screen - an EditText is present - and presses BACK
through whatever is on top until it is.

Exit code is informational: this probe never gates the lane.
"""
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

ADB = ['adb', 'shell']
PKG = 'com.lampo.discoverdisease'
OUT = os.environ.get('OUT', 'build/demo')
SHOTS = os.path.join(OUT, 'dyd')
os.makedirs(SHOTS, exist_ok=True)

findings = []


def log(*a):
    print(*a, flush=True)


def shot(name):
    p = os.path.join(SHOTS, name + '.png')
    with open(p, 'wb') as f:
        f.write(subprocess.run(['adb', 'exec-out', 'screencap', '-p'], capture_output=True).stdout)
    log('shot %s %d bytes' % (p, os.path.getsize(p)))


def dump():
    subprocess.run(['adb', 'shell', 'timeout', '20', 'uiautomator', 'dump', '/sdcard/uiX.xml'],
                   capture_output=True)
    subprocess.run(['adb', 'pull', '/sdcard/uiX.xml', '/tmp/uiX.xml'], capture_output=True)
    try:
        with open('/tmp/uiX.xml', encoding='utf-8') as f:
            return f.read()
    except OSError:
        return ''


def nodes(xml):
    out = []
    try:
        root = ET.fromstring(xml)
    except ET.ParseError:
        return out
    for n in root.iter('node'):
        m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', n.get('bounds') or '')
        if not m:
            continue
        x1, y1, x2, y2 = map(int, m.groups())
        out.append({
            'text': (n.get('text') or '').strip(),
            'cls': n.get('class') or '',
            'center': ((x1 + x2) // 2, (y1 + y2) // 2),
        })
    return out


def find(xml, needle, exact=False):
    for n in nodes(xml):
        t = n['text']
        if (t == needle) if exact else (needle in t):
            return n
    return None


def tap(x, y):
    subprocess.run(ADB + ['input', 'tap', str(x), str(y)], capture_output=True)
    time.sleep(1.2)


def tap_text(needle, exact=False, tries=5):
    for _ in range(tries):
        n = find(dump(), needle, exact)
        if n:
            log('tap %r at %s' % (needle, n['center']))
            tap(*n['center'])
            return True
        time.sleep(1)
    log('NOT ON SCREEN: %r' % needle)
    return False


def has_edittext(xml):
    return any('EditText' in n['cls'] for n in nodes(xml))


def ensure_picker(tag):
    """Get back to the picker from anywhere: close dialogs, then BACK until an EditText shows."""
    for attempt in range(10):
        xml = dump()
        if has_edittext(xml):
            log('picker is on screen (%s, attempt %d)' % (tag, attempt + 1))
            return xml
        for closer in ('إغلاق', 'تمام', 'فهمت', 'رجوع'):
            n = find(xml, closer, exact=True)
            if n:
                log('closing %r at %s' % (closer, n['center']))
                tap(*n['center'])
                break
        else:
            subprocess.run(ADB + ['input', 'keyevent', 'KEYCODE_BACK'], capture_output=True)
            time.sleep(1.5)
    log('COULD NOT REACH THE PICKER (%s)' % tag)
    return None


def type_into_search(text):
    xml = dump()
    for n in nodes(xml):
        if 'EditText' in n['cls']:
            tap(*n['center'])
            break
    subprocess.run(ADB + ['input', 'keyevent', 'KEYCODE_MOVE_END'], capture_output=True)
    for _ in range(30):
        subprocess.run(ADB + ['input', 'keyevent', 'KEYCODE_DEL'], capture_output=True)
    for i, part in enumerate(text.split(' ')):
        if not part:
            continue
        if i:
            subprocess.run(ADB + ['input', 'keyevent', '62'], capture_output=True)
            time.sleep(0.2)
        subprocess.run(ADB + ['input', 'text', part], capture_output=True)
    time.sleep(3)


def want(xml, needles, label):
    missing = [n for n in needles if not find(xml, n)]
    log('PROBE %-38s %s' % (label, 'OK' if not missing else 'MISSING ' + str(missing)))
    findings.append((label, missing))
    return not missing


def main():
    log('== first open on a clean device')
    subprocess.run(ADB + ['pm', 'clear', PKG], capture_output=True)
    time.sleep(1)
    t0 = time.time()
    started = subprocess.run(ADB + ['am', 'start', '-W', '-n', PKG + '/.MainActivity'],
                             capture_output=True, text=True)
    wall = time.time() - t0
    for line in (started.stdout or '').splitlines():
        if 'TotalTime' in line or 'WaitTime' in line or 'Status' in line:
            log('cold start: %s' % line.strip())
    log('cold start wall clock: %.2fs' % wall)
    time.sleep(6)
    xml = dump()
    shot('x0-home')
    log('home screen text: %r' % [n['text'] for n in nodes(xml) if n['text']][:14])

    if find(xml, 'فهمت', exact=True):
        tap_text('فهمت', exact=True)
    t_index = time.time()
    for _ in range(120):
        if has_edittext(dump()):
            log('the picker appeared %.0fs after the first frame' % (time.time() - t_index))
            break
        time.sleep(2)
    else:
        log('the picker never loaded within 240s')
        return 1

    log('== A. the name search: influenza')
    xml = ensure_picker('A')
    if xml is None:
        return 1
    type_into_search('influenza')
    xml = dump()
    shot('x1-influenza-search')
    want(xml, ['أمراض فيها', 'إنفلونزا'], 'name search finds إنفلونزا')
    want(xml, ['حالة شائعة', 'ويكيداتا'], 'name search marks it a common condition')
    if tap_text('إنفلونزا', exact=True):
        time.sleep(2)
        xml = dump()
        shot('x2-influenza-card')
        want(xml, ['حالة شائعة', 'ويكيداتا'], 'common condition card')

    log('== B. suicidal ideation alone, with one ordinary symptom')
    xml = ensure_picker('B')
    if xml is None:
        return 1
    type_into_search('suicidal')
    if not tap_text('أفكار إيذاء النفس أو الانتحار', exact=True):
        log('could not pick suicidal ideation')
    type_into_search('cough')
    if not tap_text('كحة', exact=True):
        log('could not pick cough')
    if tap_text('شوف الأمراض اللي فيها نفس أعراضك'):
        time.sleep(4)
        xml = dump()
        shot('x3-suicidal-results')
        want(xml, ['08008880700'], 'mental-health support card and its number')
        log('results text: %r' % [n['text'] for n in nodes(xml) if n['text']][:10])

    log('== C. a search that matches nothing')
    xml = ensure_picker('C')
    if xml is None:
        return 1
    type_into_search('zzzzqqqq')
    xml = dump()
    shot('x4-no-match')
    want(xml, ['مفيش تطابق في القاعدة'], 'no-match line')

    log('== D. can the harness type Arabic into the search box')
    xml = ensure_picker('D')
    if xml is None:
        return 1
    # letter by letter, the way a person types, with a frame after the third letter
    xml = dump()
    for n in nodes(xml):
        if 'EditText' in n['cls']:
            tap(*n['center'])
            break
    subprocess.run(ADB + ['input', 'keyevent', 'KEYCODE_MOVE_END'], capture_output=True)
    for _ in range(30):
        subprocess.run(ADB + ['input', 'keyevent', 'KEYCODE_DEL'], capture_output=True)
    for i, ch in enumerate('إنفلونزا'):
        subprocess.run(ADB + ['input', 'text', ch], capture_output=True)
        time.sleep(0.5)
        if i == 2:
            mid = dump()
            log('after 3 letters the box holds: %r'
                % [n['text'] for n in nodes(mid) if 'EditText' in n['cls']])
            shot('x5a-arabic-typing-3')
    time.sleep(2)
    xml = dump()
    shot('x5-arabic-typing')
    box = [n['text'] for n in nodes(xml) if 'EditText' in n['cls']]
    log('search box after typing Arabic: %r' % box)
    want(xml, ['إنفلونزا'], 'Arabic text landed in the search box')

    log('== E. scroll the long symptom list to its end')
    xml = ensure_picker('E')
    if xml is None:
        return 1
    type_into_search('')
    xml = dump()
    note_line = [n['text'] for n in nodes(xml) if 'عرض' in n['text'] or 'بيّن' in n['text']]
    log('count line before scrolling: %r' % note_line)
    shot('x6-list-start')
    t0 = time.time()
    stuck = 0
    prev = None
    for i in range(60):
        subprocess.run(ADB + ['input', 'swipe', '540', '1900', '540', '500', '60'], capture_output=True)
        time.sleep(0.35)
        if i % 10 == 9:
            x = dump()
            rows = [n['text'] for n in nodes(x) if n['text']]
            if rows == prev:
                stuck += 1
            prev = rows
            log('after %d flings (%.0fs) first rows: %r' % (i + 1, time.time() - t0, rows[:4]))
    elapsed = time.time() - t0
    xml = dump()
    shot('x7-list-end')
    rows = [n['text'] for n in nodes(xml) if n['text']]
    log('after 60 flings in %.0fs the screen reads: %r' % (elapsed, rows[:10]))
    log('PROBE scroll: %d rounds where the screen did not change' % stuck)
    findings.append(('long list scrolls without hanging', [] if stuck < 3 else ['screen froze %d times' % stuck]))

    log('== F. my history after a saved test')
    xml = ensure_picker('F')
    if xml is None:
        return 1
    if tap_text('سجلي', exact=True):
        time.sleep(3)
        xml = dump()
        shot('x8-history')
        want(xml, ['سجل الاختبارات'], 'history screen opens')
        log('history text: %r' % [n['text'] for n in nodes(xml) if n['text']][:12])
    else:
        log('NO «سجلي» ON THE PICKER')

    log('== G. the disease directory and a disease detail screen (2.8)')
    xml = ensure_picker('G')
    if xml is None:
        return 1
    if find(xml, 'دليل الأمراض'):
        tap_text('دليل الأمراض')
        time.sleep(3)
        xml = dump()
        shot('x9-browse')
        log('browse text: %r' % [n['text'] for n in nodes(xml) if n['text']][:10])
        type_into_search('diabetes')
        xml = dump()
        shot('x10-browse-search')
        want(xml, ['سكري'], 'the directory search finds سكري')
        if tap_text('سكري'):
            time.sleep(3)
            xml = dump()
            shot('x11-disease-detail')
            log('disease detail text: %r' % [n['text'] for n in nodes(xml) if n['text']][:14])
    else:
        log('no «دليل الأمراض» on this build')

    log('== PROBE SUMMARY')
    for label, missing in findings:
        log('  %-38s %s' % (label, 'OK' if not missing else 'MISSING ' + str(missing)))
    return 0


if __name__ == '__main__':
    sys.exit(main())

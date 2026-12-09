#!/usr/bin/env python3
"""Open a disease detail in Discover Your Disease and tap the official-source button.

The question this answers is whether «افتح المصدر الرسمي» really hands off to a browser on this
image, and to which one. The screen is read before and after, and the focused window is printed, so
the answer comes from what the system did rather than from the tap landing.
"""
import subprocess, sys, time, re, os, xml.etree.ElementTree as ET

ADB = ['adb', 'shell']
PKG = 'com.lampo.discoverdisease'


def dump():
    for _ in range(6):
        subprocess.run(['adb', 'shell', 'uiautomator', 'dump', '/sdcard/uiS.xml'],
                       capture_output=True, text=True)
        out = subprocess.run(['adb', 'shell', 'cat', '/sdcard/uiS.xml'], capture_output=True, text=True).stdout
        if '<hierarchy' in out:
            return out
        time.sleep(1)
    return ''


def nodes(xml):
    out = []
    try:
        root = ET.fromstring(xml.strip())
    except Exception:
        return out
    for n in root.iter('node'):
        b = n.get('bounds') or ''
        m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', b)
        if not m:
            continue
        x1, y1, x2, y2 = map(int, m.groups())
        out.append({'text': n.get('text') or '', 'desc': n.get('content-desc') or '',
                    'cls': n.get('class') or '', 'center': ((x1 + x2) // 2, (y1 + y2) // 2)})
    return out


def find(xml, needle):
    for n in nodes(xml):
        if needle in n['text'] or needle in n['desc']:
            return n
    return None


def tap(x, y):
    subprocess.run(ADB + ['input', 'tap', str(x), str(y)], capture_output=True)
    time.sleep(1.2)


def tap_text(needle, tries=8, label=None):
    for _ in range(tries):
        n = find(dump(), needle)
        if n:
            print('tap %r at %s' % (needle, n['center']))
            tap(*n['center'])
            return True
        time.sleep(1)
    print('NOT FOUND on screen: %r' % (label or needle))
    return False


def shot(name):
    os.makedirs('shots', exist_ok=True)
    p = 'shots/%s.png' % name
    with open(p, 'wb') as f:
        f.write(subprocess.run(['adb', 'exec-out', 'screencap', '-p'], capture_output=True).stdout)
    print('shot', p, os.path.getsize(p), 'bytes')


def type_into_search(text):
    for n in nodes(dump()):
        if 'EditText' in n['cls']:
            tap(*n['center'])
            break
    subprocess.run(ADB + ['input', 'keyevent', 'KEYCODE_MOVE_END'], capture_output=True)
    for _ in range(24):
        subprocess.run(ADB + ['input', 'keyevent', 'KEYCODE_DEL'], capture_output=True)
    subprocess.run(ADB + ['input', 'text', text], capture_output=True)
    time.sleep(2)


def wait_for(needle, timeout=90):
    end = time.time() + timeout
    while time.time() < end:
        if find(dump(), needle):
            return True
        time.sleep(2)
    return False


def focus():
    out = subprocess.run(['adb', 'shell', 'dumpsys', 'window'], capture_output=True, text=True).stdout
    lines = [l.strip() for l in out.splitlines() if 'mCurrentFocus' in l or 'mFocusedApp' in l]
    return ' | '.join(lines)


def browsers():
    out = subprocess.run(['adb', 'shell', 'pm', 'list', 'packages'], capture_output=True, text=True).stdout
    hits = [l.strip() for l in out.splitlines()
            if re.search(r'browser|chrome|firefox|webview|opera|brave|edge', l, re.I)]
    return hits


print('browser packages on this image:', browsers() or 'NONE')
subprocess.run(ADB + ['shell', 'pm', 'clear', PKG], capture_output=True)
subprocess.run(['adb', 'shell', 'am', 'start', '-W', '-n', PKG + '/.MainActivity'], capture_output=True)
time.sleep(8)
shot('09-relaunch')
tap_text('فهمت')
if not wait_for('دوّر على العرض'):
    print('the picker never appeared')
    sys.exit(1)
type_into_search('fever')
if not tap_text('سخونية'):
    sys.exit(1)
if not tap_text('شوف الأمراض المحتملة'):
    sys.exit(1)
time.sleep(3)
shot('10-results-before-detail')

opened = tap_text('المصدر: Orphanet', tries=4) or tap_text('المصدر: OMIM', tries=4)
time.sleep(2)
shot('11-detail')
before = focus()
print('FOCUS BEFORE:', before)

if not tap_text('افتح المصدر الرسمي', tries=4):
    print('SOURCE BUTTON NOT FOUND')
    sys.exit(1)
time.sleep(12)
shot('12-source-page')
after = focus()
print('FOCUS AFTER:', after)

same = after.split('}')[0].split(' ')[0] if after else ''
print('HANDOFF', 'NO - the app is still in front' if PKG in after else 'YES - another app came to the front')

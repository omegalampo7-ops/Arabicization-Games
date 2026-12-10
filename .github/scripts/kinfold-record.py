#!/usr/bin/env python3
"""Install Kinfold: Egypt Edition through Aurora Store (anonymous) and look at what it shows.

Why this exists: the game is on Google Play only, the emulator has no Google account, and the
owner allowed Aurora Store in anonymous mode from the project's own release channel. Nothing here
signs in to anything: Aurora's anonymous session is the default, and if it ever asks for an account
this script stops instead of guessing.

The first job is not the recording. It is to prove three things: that the app can be installed at
all on this image, that the listing belongs to AmAStudio, and that the game's own interface is
Arabic. Every step dumps the screen, logs its text and takes a frame, so a failure can be read
instead of guessed.
"""
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

ADB = ['adb', 'shell']
OUT = os.environ.get('OUT', 'build/demo')
DIR = os.path.join(OUT, 'kinfold')
os.makedirs(DIR, exist_ok=True)

AURORA_URL = 'https://f-droid.org/repo/com.aurora.store_77.apk'
AURORA_SHA = os.environ.get('AURORA_SHA', '')
AURORA_PKG = 'com.aurora.store'

steps = []


def log(*a):
    print(*a, flush=True)


def dump():
    subprocess.run(['adb', 'shell', 'timeout', '20', 'uiautomator', 'dump', '/sdcard/kf.xml'],
                   capture_output=True)
    subprocess.run(['adb', 'pull', '/sdcard/kf.xml', '/tmp/kf.xml'], capture_output=True)
    try:
        with open('/tmp/kf.xml', encoding='utf-8') as f:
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
        b = n.get('bounds') or ''
        m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', b)
        if not m:
            continue
        x1, y1, x2, y2 = map(int, m.groups())
        out.append({'text': (n.get('text') or '').strip(),
                    'desc': (n.get('content-desc') or '').strip(),
                    'cls': n.get('class') or '',
                    'pkg': n.get('package') or '',
                    'center': ((x1 + x2) // 2, (y1 + y2) // 2),
                    'y': y1,
                    'bounds': (x1, y1, x2, y2)})
    return out


def texts(xml):
    return [n['text'] or n['desc'] for n in nodes(xml) if (n['text'] or n['desc'])]


def shot(name):
    p = os.path.join(DIR, name + '.png')
    with open(p, 'wb') as f:
        f.write(subprocess.run(['adb', 'exec-out', 'screencap', '-p'], capture_output=True).stdout)
    log('shot %s %d bytes' % (p, os.path.getsize(p)))


def look(tag):
    """Dump the screen, log its text and take a frame."""
    xml = dump()
    ts = texts(xml)
    log('%s: %r' % (tag, ts[:30]))
    shot(tag)
    return xml, ts


def tap_node(n, why=''):
    log('tap %r at %s %s' % ((n['text'] or n['desc'])[:40], n['center'], why))
    subprocess.run(ADB + ['input', 'tap', str(n['center'][0]), str(n['center'][1])],
                   capture_output=True)


def tap_any(*cands, timeout=8.0):
    """Tap the first node whose text or description contains any candidate, retrying while a page
    settles. Returns the text that was tapped, or None."""
    end = time.time() + timeout
    while time.time() < end:
        ns = nodes(dump())
        for c in cands:
            for n in ns:
                hay = n['text'] or n['desc']
                if hay and c.lower() in hay.lower():
                    tap_node(n)
                    return hay
        time.sleep(1)
    return None


def sh(cmd):
    return subprocess.run(ADB + cmd, capture_output=True, text=True)


def install_aurora():
    apk = 'build/aurora.apk'
    log('downloading %s' % AURORA_URL)
    r = subprocess.run(['curl', '--fail', '--location', '--retry', '3', '--max-time', '300',
                        '-o', apk, AURORA_URL], capture_output=True, text=True)
    if r.returncode != 0:
        log('download failed: %s' % (r.stderr or '').strip()[:300])
        return False
    sha = subprocess.run(['sha256sum', apk], capture_output=True, text=True).stdout.split()[0]
    log('aurora apk %d bytes sha %s' % (os.path.getsize(apk), sha))
    if AURORA_SHA and sha != AURORA_SHA:
        log('REFUSING: aurora sha %s is not the pinned %s' % (sha, AURORA_SHA))
        return False
    r = subprocess.run(['adb', 'install', '-r', apk], capture_output=True, text=True)
    log('adb install aurora: %s %s' % (r.stdout.strip(), r.stderr.strip()[:200]))
    return 'Success' in (r.stdout or '')


def main():
    log('=== kinfold: install through Aurora, then look at the game ===')
    log('device language: %s' % sh(['getprop', 'persist.sys.locale']).stdout.strip())
    log('installed before: %d packages'
        % len(sh(['pm', 'list', 'packages', '-3']).stdout.split()))

    if not install_aurora():
        log('Aurora could not be installed; stopping here')
        return 1

    sh(['am', 'start', '-n', AURORA_PKG + '/.MainActivity'])
    time.sleep(8)
    xml, ts = look('a1-first-screen')

    # Aurora's first run: welcome, then the session chooser (anonymous is the default), then a
    # possible Play-protect notice. Tap through whatever of that is there, and stop if it ever
    # asks to sign in with an account.
    for i in range(8):
        ns = nodes(dump())
        joined = ' '.join(n['text'] or n['desc'] for n in ns)
        if re.search(r'sign in|log in|تسجيل الدخول', joined, re.I):
            log('Aurora is asking for an account; stopping as instructed')
            look('a-account-asked')
            return 2
        hit = tap_any('Continue', 'Next', 'Got it', 'Accept', 'Allow', 'Anonymous',
                      'Start', 'Done', 'OK', 'متابعة', 'التالي', 'موافق', timeout=3)
        if not hit:
            break
        log('onboarding tap: %r' % hit)
        time.sleep(4)
    xml, ts = look('a2-home')

    # search
    ns = nodes(xml)
    field = None
    for n in ns:
        if n['cls'].endswith('EditText') or 'search' in (n['text'] or '').lower() \
                or 'search' in (n['desc'] or '').lower() or 'بحث' in (n['text'] or ''):
            field = n
            break
    if field is None:
        log('no search field found on the Aurora home screen')
        return 3
    tap_node(field, 'search field')
    time.sleep(2)
    sh(['input', 'text', 'Kinfold'])
    time.sleep(1)
    sh(['input', 'keyevent', 'KEYCODE_ENTER'])
    time.sleep(6)
    xml, ts = look('a3-search-results')

    if not any('kinfold' in t.lower() for t in ts):
        log('Kinfold did not show up in the Aurora search results')
        return 4

    hit = None
    for n in nodes(xml):
        if 'kinfold' in (n['text'] or '').lower():
            hit = n
            break
    tap_node(hit, 'the Kinfold result')
    time.sleep(7)
    xml, ts = look('a4-listing')
    joined = ' '.join(ts)
    log('developer line present: %s' % ('AmAStudio' in joined))
    if 'AmAStudio' not in joined:
        log('REFUSING: this listing does not name AmAStudio; not installing')
        return 5

    install_label = None
    for n in nodes(xml):
        t = (n['text'] or '')
        if t.lower() in ('install', 'تثبيت') or t.lower().startswith('install'):
            install_label = n
            break
    if install_label is None:
        log('no install button on the listing')
        return 6
    tap_node(install_label, 'install')
    time.sleep(6)
    xml, ts = look('a5-after-install-tap')

    # the system installer dialog, and possibly the "install unknown apps" permission
    for i in range(6):
        xml = dump()
        ts = texts(xml)
        log('installer round %d: %r' % (i + 1, ts[:12]))
        if any(t.lower() in ('install', 'تثبيت') for t in ts):
            tap_any('Install', 'تثبيت', timeout=2)
            time.sleep(5)
            continue
        if any('unknown' in t.lower() or 'مصدر' in t for t in ts):
            tap_any('Settings', 'الإعدادات', 'Allow', 'السماح', timeout=2)
            time.sleep(4)
            continue
        break

    # what got installed?
    before = set(sh(['pm', 'list', 'packages', '-3']).stdout.split())
    time.sleep(10)
    after = set(sh(['pm', 'list', 'packages', '-3']).stdout.split())
    new = sorted(after - before)
    log('new packages: %r' % new)
    xml, ts = look('a6-after-install')
    if not new:
        log('nothing new was installed')
        return 7

    pkg = [p.replace('package:', '') for p in new][0]
    log('installed package: %s' % pkg)
    with open(os.path.join(DIR, 'package.txt'), 'w', encoding='utf-8') as f:
        f.write(pkg + '\n')

    sh(['monkey', '-p', pkg, '-c', 'android.intent.category.LAUNCHER', '1'])
    time.sleep(12)
    xml, ts = look('k1-game-first-screen')
    arabic = sum(1 for t in ts if re.search(r'[\u0600-\u06ff]', t))
    latin = sum(1 for t in ts if re.search(r'[A-Za-z]', t))
    log('GAME UI: %d Arabic strings, %d Latin strings' % (arabic, latin))
    log('game text: %r' % ts[:25])
    for i in range(3):
        time.sleep(4)
        xml, ts = look('k%d-game-%d' % (i + 2, i + 2))
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except Exception:
        import traceback
        traceback.print_exc()
        shot('k-exception')
        sys.exit(9)

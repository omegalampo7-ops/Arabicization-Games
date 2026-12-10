#!/usr/bin/env python3
"""Install Kinfold: Egypt Edition through Aurora Store (anonymous) and look at what it shows.

Why this exists: the game is on Google Play only, the emulator has no Google account, and the
owner allowed Aurora Store in anonymous mode from an official release channel. Nothing here signs
in to anything: if a screen ever asks for an email address or a password the script stops instead
of guessing.

Three things have to be proven before any recording: that the game installs at all on this image,
that the listing belongs to AmAStudio, and that the game's own interface is Arabic. Every step
dumps the screen, logs its text and takes a frame, so a failure can be read instead of guessed.

The screen dumps are filtered to the package that should own them. An earlier version trusted the
dump blindly and read the demo app's own screen while Aurora was never in the foreground, which
produced a confident and completely false "developer line present: False".
"""
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

OUT = os.environ.get('OUT', 'build/demo')
DIR = os.path.join(OUT, 'kinfold')
os.makedirs(DIR, exist_ok=True)

AURORA_URL = 'https://f-droid.org/repo/com.aurora.store_77.apk'
AURORA_SHA = os.environ.get('AURORA_SHA', '')
AURORA_PKG = 'com.aurora.store'
LOCALE = os.environ.get('DEVICE_LOCALE', 'ar-EG')
GAME_NAME = 'Kinfold'
DEV_NAME = 'AmAStudio'

PKG_INSTALLER = ('com.android.packageinstaller', 'com.google.android.packageinstaller',
                 'com.android.permissioncontroller')


def log(*a):
    print(*a, flush=True)


def sh(cmd, timeout=180):
    try:
        return subprocess.run(['adb', 'shell'] + cmd, capture_output=True, text=True,
                              timeout=timeout)
    except subprocess.TimeoutExpired:
        return subprocess.CompletedProcess(cmd, 1, '', 'timeout')


def dump():
    subprocess.run(['adb', 'shell', 'timeout', '25', 'uiautomator', 'dump', '/sdcard/kf.xml'],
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
                    'clickable': n.get('clickable') == 'true',
                    'center': ((x1 + x2) // 2, (y1 + y2) // 2),
                    'bounds': (x1, y1, x2, y2)})
    return out


def texts(xml):
    return [n['text'] or n['desc'] for n in nodes(xml) if (n['text'] or n['desc'])]


def own(xml, pkg):
    """Nodes belonging to one package. System dialogs are allowed when asked for explicitly."""
    want = (pkg,) if isinstance(pkg, str) else tuple(pkg)
    return [n for n in nodes(xml) if n['pkg'] in want]


def shot(name):
    p = os.path.join(DIR, name + '.png')
    with open(p, 'wb') as f:
        f.write(subprocess.run(['adb', 'exec-out', 'screencap', '-p'], capture_output=True).stdout)
    log('shot %s %d bytes' % (p, os.path.getsize(p)))


def look(tag):
    xml = dump()
    ts = texts(xml)
    log('%s: %r' % (tag, ts[:28]))
    shot(tag)
    return xml, ts


def focus_lines():
    r = subprocess.run(['adb', 'shell', 'dumpsys', 'window'], capture_output=True, text=True)
    keep = [l.strip() for l in r.stdout.splitlines()
            if 'mCurrentFocus' in l or 'mFocusedApp' in l]
    return keep


def focus_pkg():
    for line in focus_lines():
        m = re.search(r'([A-Za-z][A-Za-z0-9_.]*)/[A-Za-z0-9_.$]+', line)
        if m:
            return m.group(1)
    return ''


def wait_focus(pkg, timeout=45):
    end = time.time() + timeout
    while time.time() < end:
        p = focus_pkg()
        if p == pkg:
            log('focus is %s after %.0fs' % (pkg, timeout - (end - time.time())))
            return True
        time.sleep(2)
    log('focus never became %s; it is %r' % (pkg, focus_pkg()))
    return False


def tap_node(n, why=''):
    log('tap %r at %s %s' % ((n['text'] or n['desc'])[:40], n['center'], why))
    sh(['input', 'tap', str(n['center'][0]), str(n['center'][1])])


def tap_any(*cands, timeout=8.0, pkg=None):
    end = time.time() + timeout
    while time.time() < end:
        xml = dump()
        ns = own(xml, pkg) if pkg else nodes(xml)
        for c in cands:
            for n in ns:
                hay = n['text'] or n['desc']
                if hay and c.lower() in hay.lower():
                    tap_node(n)
                    return hay
        time.sleep(1)
    return None


def wait_boot(timeout=240):
    end = time.time() + timeout
    while time.time() < end:
        if sh(['getprop', 'sys.boot_completed']).stdout.strip() == '1':
            return True
        time.sleep(3)
    return False


def locale_now():
    return sh(['getprop', 'persist.sys.locale']).stdout.strip()


def set_locale():
    """The recipe the Mindustry lanes already proved on this image: write the locale, reboot,
    then read the config back. The Settings UI route needs a search field that is not an
    EditText until it is tapped, and a root path is impossible on a Play image."""
    cur = locale_now()
    log('locale before: %r' % cur)
    if cur.startswith('ar'):
        log('LOCALE: already Arabic')
        return True
    for attempt in (1, 2):
        sh(['setprop', 'persist.sys.locale', LOCALE])
        sh(['settings', 'put', 'system', 'system_locales', LOCALE])
        subprocess.run(['adb', 'reboot'], capture_output=True)
        time.sleep(8)
        subprocess.run(['adb', 'wait-for-device'], capture_output=True)
        wait_boot()
        time.sleep(30)
        cfg = sh(['am', 'get-config']).stdout.strip()
        log('locale attempt %d: persist=%r config=%r' % (attempt, locale_now(), cfg[:140]))
        if 'ar-rEG' in cfg or locale_now().startswith('ar'):
            log('LOCALE: Arabic is on')
            return True
    log('LOCALE: FAILED, still %r' % locale_now())
    return False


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


def allow_unknown_sources():
    """Aurora is not a system installer, so it needs this switch before it can install anything."""
    sh(['am', 'start', '-a', 'android.settings.MANAGE_UNKNOWN_APP_SOURCES',
        '-d', 'package:' + AURORA_PKG])
    time.sleep(4)
    xml, ts = look('u1-unknown-sources')
    hit = tap_any('Allow from this source', 'السماح من هذا المصدر', timeout=6)
    log('unknown sources: %r' % hit)
    time.sleep(2)
    sh(['input', 'keyevent', 'KEYCODE_BACK'])
    time.sleep(2)


def launch_aurora():
    brief = [l.strip() for l in sh(['cmd', 'package', 'resolve-activity', '--brief',
                                    AURORA_PKG]).stdout.splitlines() if '/' in l]
    comp = brief[-1] if brief else ''
    log('aurora launchable activity: %r' % comp)
    if comp:
        r = sh(['am', 'start', '-n', comp])
        log('am start: %r %r' % (r.stdout.strip()[:160], r.stderr.strip()[:160]))
    if not wait_focus(AURORA_PKG, 40):
        log('retrying with monkey')
        sh(['monkey', '-p', AURORA_PKG, '-c', 'android.intent.category.LAUNCHER', '1'])
        if not wait_focus(AURORA_PKG, 30):
            log('Aurora never came to the foreground; refusing to read another app\'s screen')
            look('a0-not-foreground')
            return False
    return True


def main():
    log('=== kinfold: install through Aurora, then look at the game ===')
    log('focus at start: %r' % focus_lines())
    log('installed before: %d third-party packages'
        % len(sh(['pm', 'list', 'packages', '-3']).stdout.split()))

    locale_ok = set_locale()
    if not locale_ok:
        log('WARNING: the device is not in Arabic; the game is still checked, but the system bars '
            'may be English')

    if not install_aurora():
        log('Aurora could not be installed; stopping here')
        return 1

    allow_unknown_sources()

    if not launch_aurora():
        return 10

    time.sleep(8)
    xml, ts = look('a1-first-screen')

    # Aurora's first run: welcome pages, then a permissions screen with several Grant
    # buttons and a Finish. Anonymous is the default session; an email or password field
    # is the line this must never cross. Progress is tracked by the screen's own text, so a
    # control that does nothing cannot loop forever.
    prev_hash = ''
    same = 0
    for i in range(18):
        if focus_pkg() != AURORA_PKG:
            log('focus left Aurora (%r); coming back' % focus_pkg())
            sh(['input', 'keyevent', 'KEYCODE_BACK'])
            time.sleep(3)
            if focus_pkg() != AURORA_PKG:
                launch_aurora()
            continue
        xml = dump()
        ns = own(xml, AURORA_PKG)
        joined = ' '.join(n['text'] or n['desc'] for n in ns)
        h = str(hash(joined))
        same = same + 1 if h == prev_hash else 0
        prev_hash = h
        if same >= 3:
            log('the screen stopped changing during onboarding; moving on')
            break
        if re.search(r'email|password|البريد|كلمة المرور', joined, re.I) and \
                any(n['cls'].endswith('EditText') for n in ns):
            log('Aurora is asking for an account; stopping as instructed')
            look('a-account-asked')
            return 2
        if 'Anonymous' in joined or 'مجهول' in joined:
            hit = tap_any('Anonymous', 'مجهول', timeout=4, pkg=AURORA_PKG)
            log('anonymous session tap: %r' % hit)
            time.sleep(5)
            continue
        hit = None
        for label in ('Finish', 'Grant', 'Skip', 'Next', 'Continue', 'Let', 'Got it', 'Accept',
                      'Allow', 'OK', 'Done', 'متابعة', 'التالي', 'موافق', 'تخطي'):
            cand = None
            for n in ns:
                t = (n['text'] or n['desc'] or '').strip()
                if t.lower().startswith(label.lower()):
                    cand = n
                    break
            if cand is not None:
                tap_node(cand, 'onboarding')
                hit = label
                break
        if hit is None:
            log('no onboarding control left; assuming the home screen')
            break
        log('onboarding tap: %r' % hit)
        time.sleep(4)

    if focus_pkg() != AURORA_PKG:
        log('Aurora left the foreground during onboarding (%r); stopping' % focus_pkg())
        look('a1b-left-foreground')
        return 10
    xml, ts = look('a2-home')

    # search: tap the search entry, then the real text field on the next screen
    ns = own(xml, AURORA_PKG)
    entry = None
    for n in ns:
        hay = (n['text'] or '') + ' ' + (n['desc'] or '')
        if n['cls'].endswith('EditText') or re.search(r'search|بحث', hay, re.I):
            entry = n
            break
    if entry is None:
        log('no search entry on the Aurora home screen')
        return 3
    tap_node(entry, 'search entry')
    time.sleep(3)
    xml, ts = look('a2b-search-open')
    field = None
    for n in own(xml, AURORA_PKG):
        if n['cls'].endswith('EditText'):
            field = n
            break
    if field is None:
        field = entry
    tap_node(field, 'search field')
    time.sleep(1)
    sh(['input', 'text', GAME_NAME])
    time.sleep(2)
    look('a3-typed')
    sh(['input', 'keyevent', 'KEYCODE_ENTER'])
    time.sleep(8)
    xml, ts = look('a3-search-results')

    if not any(GAME_NAME.lower() in t.lower() for t in ts):
        log('Kinfold did not show up in the Aurora search results')
        return 4

    hit = None
    for n in own(xml, AURORA_PKG):
        if GAME_NAME.lower() in (n['text'] or '').lower():
            hit = n
            break
    tap_node(hit, 'the Kinfold result')
    time.sleep(8)
    xml, ts = look('a4-listing')
    joined = ' '.join(ts)
    log('developer line present: %s' % (DEV_NAME in joined))
    log('listing text: %r' % ts[:20])
    if DEV_NAME not in joined:
        log('REFUSING: this listing does not name %s; not installing' % DEV_NAME)
        return 5

    before = set(sh(['pm', 'list', 'packages', '-3']).stdout.split())
    log('packages before install: %d' % len(before))

    install_label = None
    for n in own(xml, AURORA_PKG):
        t = (n['text'] or '')
        if t.lower() in ('install', 'تثبيت') or t.lower().startswith('install'):
            install_label = n
            break
    if install_label is None:
        log('no install button on the listing')
        return 6
    tap_node(install_label, 'install')
    time.sleep(8)
    xml, ts = look('a5-after-install-tap')

    for i in range(8):
        xml = dump()
        ts = texts(xml)
        log('installer round %d: %r' % (i + 1, ts[:12]))
        if any(t.lower() in ('install', 'تثبيت') for t in ts):
            tap_any('Install', 'تثبيت', timeout=3)
            time.sleep(6)
            continue
        if any('unknown' in t.lower() or 'مصدر' in t for t in ts):
            tap_any('Settings', 'الإعدادات', 'Allow', 'السماح', timeout=3)
            time.sleep(5)
            continue
        break

    after = set(sh(['pm', 'list', 'packages', '-3']).stdout.split())
    new = sorted(after - before)
    log('new packages: %r' % new)
    xml, ts = look('a6-after-install')
    if not new:
        log('nothing new was installed')
        return 7

    pkg = new[0].replace('package:', '')
    log('installed package: %s' % pkg)
    with open(os.path.join(DIR, 'package.txt'), 'w', encoding='utf-8') as f:
        f.write(pkg + '\n')

    sh(['monkey', '-p', pkg, '-c', 'android.intent.category.LAUNCHER', '1'])
    time.sleep(15)
    xml, ts = look('k1-game-first-screen')
    arabic = sum(1 for t in ts if re.search(r'[\u0600-\u06ff]', t))
    latin = sum(1 for t in ts if re.search(r'[A-Za-z]', t))
    log('GAME UI: %d Arabic strings, %d Latin strings' % (arabic, latin))
    log('game text: %r' % ts[:25])
    for i in range(4):
        time.sleep(5)
        xml, ts = look('k%d-game' % (i + 2))
        log('k%d text: %r' % (i + 2, ts[:15]))
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except Exception:
        import traceback
        traceback.print_exc()
        shot('k-exception')
        sys.exit(9)

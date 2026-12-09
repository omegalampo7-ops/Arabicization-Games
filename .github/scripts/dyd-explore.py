#!/usr/bin/env python3
"""Walk the path a person actually takes in discover-your-disease and photograph it.

The app's own ci/drive.py runs first and its checks still decide the lane. This probe exists
because that driver never gets back to the picker once the results screen is open, and because the
owner needs two numbers the driver does not measure: the time from `am start` to the symptom list
on a cleared install, and the same time on a second open without clearing.

Every step first proves the picker is on screen - an EditText is present - and presses BACK
through whatever is on top until it is. Each step is wrapped so one failure does not lose the rest.

Exit code is informational: this probe never gates the lane.
"""
import os
import re
import subprocess
import sys
import threading
import time
import traceback
import xml.etree.ElementTree as ET

ADB = ['adb', 'shell']
PKG = 'com.lampo.discoverdisease'
OUT = os.environ.get('OUT', 'build/demo')
SHOTS = os.path.join(OUT, 'dyd')
os.makedirs(SHOTS, exist_ok=True)

findings = []
timings = {}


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


def has_picker(xml):
    """The symptom picker, not the disease directory: both carry a search box."""
    if not has_edittext(xml):
        return False
    return any(find(xml, h) for h in ('شوف النتيجة', 'كل الأعراض'))


def box_text(xml):
    return [n['text'] for n in nodes(xml) if 'EditText' in n['cls']]


SEARCH_HINT = 'دوّر بعرض أو باسم مرض'


def wait_for(cond, timeout):
    end = time.time() + timeout
    while time.time() < end:
        x = dump()
        if cond(x):
            return x
        time.sleep(1)
    return None


SCREEN = {}


def screen_sig():
    """A cheap signature of the screen: an 8x16 grid of average luminance from a raw screencap.
    Costs a fraction of a uiautomator dump, so it can sample while the app opens."""
    raw = subprocess.run(['adb', 'exec-out', 'screencap'], capture_output=True).stdout
    if len(raw) < 16:
        return None
    w = int.from_bytes(raw[0:4], 'little')
    h = int.from_bytes(raw[4:8], 'little')
    fmt = int.from_bytes(raw[8:12], 'little')
    if fmt not in (1, 2) or w <= 0 or h <= 0:
        return None
    stride = w * 4
    if len(raw) < 12 + stride * h:
        return None
    cells = []
    for gy in range(8):
        row = 12 + int((gy + 0.5) * h / 8) * stride
        for gx in range(16):
            i = row + int((gx + 0.5) * w / 16) * 4
            r, g, b = raw[i], raw[i + 1], raw[i + 2]
            cells.append((r * 299 + g * 587 + b * 114) // 1000)
    return cells


def sig_delta(a, b):
    if not a or not b or len(a) != len(b):
        return 999
    return max(abs(x - y) for x, y in zip(a, b))


def screen_watch(t0, tag, seconds=45):
    """Sample the screen from the moment of am start: when the first thing appears, and when it
    stops moving. This is the number a person sees, without my dump cost in it."""
    base = None
    prev = None
    first = None
    while time.time() - t0 < seconds and not DIAG_STOP.is_set():
        sig = screen_sig()
        el = time.time() - t0
        if sig is not None:
            if base is None:
                base = sig
                log('%s: screen baseline taken at %.1fs' % (tag, el))
            else:
                d = sig_delta(base, sig)
                if first is None and d > 12:
                    first = el
                    log('%s: FIRST VISIBLE CHANGE AT %.1fs (delta %d)' % (tag, el, d))
                    shot('t-%s-firstchange' % tag)
                elif first is not None and prev is not None and sig_delta(prev, sig) <= 3:
                    log('%s: SCREEN SETTLED AT %.1fs' % (tag, el))
                    SCREEN[tag] = (first, el)
                    return
            prev = sig
        time.sleep(0.2)
    if first is not None:
        log('%s: first visible change at %.1fs, never settled inside the window' % (tag, first))
        SCREEN[tag] = (first, None)


def app_reported(tag):
    """The app's own timings from its DYD lines. They do not include my dump cost, so they are the
    numbers a person actually experiences."""
    trace = subprocess.run(['adb', 'logcat', '-d', '-s', 'DYD:V', 'StrictMode:V'],
                           capture_output=True, text=True).stdout or ''
    path = os.path.join(OUT, 'dyd-trace-%s.txt' % tag)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(trace)
    lines = [l for l in trace.splitlines() if l.strip() and 'beginning of' not in l]
    log('%s: %d DYD/StrictMode lines, saved to %s' % (tag, len(lines), path))
    for l in lines[:150]:
        log('  ' + l)
    marks = {}
    for l in lines:
        if '(+' in l and 'ms since onCreate' in l:
            msg, _, tail = l.partition('(+')
            m = re.match(r'(\d+) ms', tail)
            if m:
                marks[msg.split('DYD     :')[-1].strip()] = int(m.group(1))
    for msg in sorted(marks, key=marks.get):
        log('APP-REPORTED %s: %s at +%d ms since onCreate' % (tag, msg, marks[msg]))
    for want_mark in ('list bound', 'disclaimer shown'):
        for msg in marks:
            if want_mark in msg:
                timings['%s app %s' % (tag, want_mark)] = marks[msg] / 1000.0
    return marks


DIAG_STOP = threading.Event()


def cold_diagnostics(seconds=40):
    """Sample the app while the first open is stuck: which thread burns CPU, which files it holds
    open, and Java stacks from SIGQUIT. This is the evidence for whatever the 33 s window is."""
    pid = subprocess.run(['adb', 'shell', 'pidof', PKG], capture_output=True, text=True).stdout.strip()
    if not pid:
        log('diagnostics: the app has no pid yet')
        return
    uid = subprocess.run(ADB + ['id', '-u'], capture_output=True, text=True).stdout.strip()
    log('diagnostics: pid %s, adb shell uid %s' % (pid, uid))
    t0 = time.time()
    while time.time() - t0 < seconds and not DIAG_STOP.is_set():
        el = time.time() - t0
        top = subprocess.run(['adb', 'shell', 'top -H -b -n 1 -p %s | head -14' % pid],
                             capture_output=True, text=True).stdout
        rows = [l.strip() for l in top.splitlines() if l.strip()][-8:]
        log('diag %.0fs cpu: %s' % (el, ' || '.join(rows)))
        fds = subprocess.run(['adb', 'shell', 'ls -l /proc/%s/fd' % pid],
                             capture_output=True, text=True).stdout
        opened = sorted({l.split('->')[-1].strip() for l in fds.splitlines() if '->' in l})
        keep = [f for f in opened if not f.startswith('/dev/') and 'anon_inode' not in f
                and 'socket' not in f and 'pipe' not in f]
        log('diag %.0fs open files: %s' % (el, keep[:12]))
        r = subprocess.run(ADB + ['kill', '-3', pid], capture_output=True, text=True)
        if r.stderr.strip():
            log('diag %.0fs SIGQUIT refused: %s' % (el, r.stderr.strip()))
        time.sleep(4)
    ls = subprocess.run(['adb', 'shell', 'ls -t /data/anr'], capture_output=True, text=True).stdout.split()
    log('diag: /data/anr holds %s' % (ls[:4],))
    for name in ls[:3]:
        dest = os.path.join(SHOTS, 'anr-' + name)
        subprocess.run(['adb', 'pull', '/data/anr/' + name, dest], capture_output=True)
        log('diag: pulled /data/anr/%s -> %s (%d bytes)'
            % (name, dest, os.path.getsize(dest) if os.path.exists(dest) else -1))


def open_and_time(clear, tag):
    """Time the cleared open in phases, because the first run puts a disclaimer dialog over the
    picker and uiautomator only ever reports the top window.

    Waiting for the picker before dismissing that dialog measures nothing but the wait itself: it
    burned 30 s on every earlier run and made a 3 s open look like 37 s. So: poll for the picker or
    the disclaimer, whichever shows first, dismiss the disclaimer the moment it is there, then
    count to the list.
    """
    if clear:
        subprocess.run(ADB + ['pm', 'clear', PKG], capture_output=True)
        time.sleep(1)
    subprocess.run(ADB + ['am', 'force-stop', PKG], capture_output=True)
    time.sleep(1)
    t0 = time.time()
    diag = None
    subprocess.run(['adb', 'logcat', '-c'], capture_output=True)
    DIAG_STOP.clear()
    if clear:
        diag = threading.Thread(target=cold_diagnostics, args=(45,), daemon=True)
        diag.start()
    watch = threading.Thread(target=screen_watch, args=(t0, tag), daemon=True)
    watch.start()
    started = subprocess.run(ADB + ['am', 'start', '-W', '-n', PKG + '/.MainActivity'],
                             capture_output=True, text=True)
    for line in (started.stdout or '').splitlines():
        if 'TotalTime' in line or 'WaitTime' in line or 'Status' in line:
            log('%s start: %s' % (tag, line.strip()))
    log('%s: am start returned at %.1fs' % (tag, time.time() - t0))

    xml = None
    saw_dialog = None
    deadline = time.time() + 150
    while time.time() < deadline:
        xml = dump()
        if has_picker(xml):
            log('%s: picker on screen at %.1fs, no disclaimer on this build' % (tag, time.time() - t0))
            break
        n = find(xml, 'فهمت', exact=True) or find(xml, 'فهمت')
        if n:
            saw_dialog = time.time() - t0
            log('%s: DISCLAIMER VISIBLE AT %.1fs' % (tag, saw_dialog))
            tap(*n['center'])
            log('%s: tapped the disclaimer at %.1fs' % (tag, time.time() - t0))
            break
        time.sleep(0.4)
    if saw_dialog is not None:
        timings[tag + ' disclaimer'] = saw_dialog
        shot('t-%s-disclaimer' % tag)
    elif xml is not None and not has_picker(xml):
        log('%s: neither the picker nor the disclaimer appeared in 150s' % tag)

    x = wait_for(has_picker, 180)
    dt = time.time() - t0
    if diag is not None:
        DIAG_STOP.set()
        diag.join(90)
    DIAG_STOP.set()
    watch.join(60)
    app_reported(tag)
    if x is None:
        log('%s: THE SYMPTOM LIST NEVER APPEARED (%.1fs and counting)' % (tag, dt))
        timings[tag] = None
        return None
    log('%s: SYMPTOM LIST ON SCREEN %.1fs AFTER am start (%.1fs of that after the disclaimer)'
        % (tag, dt, dt - (saw_dialog or 0)))
    timings[tag] = dt
    shot('t-%s' % tag)
    return x


def ensure_picker(tag):
    for attempt in range(10):
        xml = dump()
        if has_picker(xml):
            log('picker is on screen (%s, attempt %d)' % (tag, attempt + 1))
            return xml
        if not nodes(xml):
            log('ensure_picker(%s): uiautomator returned no window at all, attempt %d' % (tag, attempt + 1))
        else:
            log('ensure_picker(%s): top window reads %r'
                % (tag, [n['text'] for n in nodes(xml) if n['text']][:4]))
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


def type_arabic(text):
    """Arabic through ADBKeyBoard's broadcast; `input text` cannot carry non-ASCII."""
    r = subprocess.run(ADB + ['am', 'broadcast', '-a', 'ADB_INPUT_TEXT', '--es', 'msg', text],
                       capture_output=True, text=True)
    tail = (r.stdout or '').strip().splitlines()
    log('ADBKeyBoard broadcast for %r: %s' % (text, tail[-1] if tail else '(no output)'))
    return 'Broadcast completed' in (r.stdout or '')


def ime_state(where):
    out = subprocess.run(['adb', 'shell',
                          'dumpsys input_method | grep -E "mCurMethodId|mInputShown|mServedView|mCurId|mBoundToMethod"'],
                         capture_output=True, text=True).stdout.strip()
    log('input method at %s: %s' % (where, ' | '.join(out.splitlines()[:6])))


def type_into_search(text, per_letter=False, mid_shot=None):
    arabic = any(ord(c) > 127 for c in text)
    if arabic:
        # ADBKeyBoard's receiver lives in its IME service, and that service is only created once an
        # editor asks for the keyboard. With the soft keyboard suppressed it never binds, so the
        # broadcast lands nowhere. Let it show for this step, then put it back.
        subprocess.run(ADB + ['settings', 'put', 'secure', 'show_ime_with_hard_keyboard', '1'],
                       capture_output=True)
    xml = dump()
    for n in nodes(xml):
        if 'EditText' in n['cls']:
            tap(*n['center'])
            break
    if arabic:
        time.sleep(2)
        ime_state('before typing')
    subprocess.run(ADB + ['input', 'keyevent', 'KEYCODE_MOVE_END'], capture_output=True)
    for _ in range(30):
        subprocess.run(ADB + ['input', 'keyevent', 'KEYCODE_DEL'], capture_output=True)
    if per_letter:
        for i, ch in enumerate(text):
            if arabic:
                type_arabic(ch)
            else:
                subprocess.run(ADB + ['input', 'text', ch], capture_output=True)
            time.sleep(0.6)
            if mid_shot and i == 2:
                log('after 3 letters the box holds: %r'
                    % [n['text'] for n in nodes(dump()) if 'EditText' in n['cls']])
                shot(mid_shot)
    else:
        for i, part in enumerate(text.split(' ')):
            if not part:
                continue
            if i:
                subprocess.run(ADB + ['input', 'keyevent', '62'], capture_output=True)
                time.sleep(0.2)
            subprocess.run(ADB + ['input', 'text', part], capture_output=True)
    time.sleep(3)
    if arabic:
        ime_state('after typing')
        subprocess.run(ADB + ['settings', 'put', 'secure', 'show_ime_with_hard_keyboard', '0'],
                       capture_output=True)


def want(xml, needles, label):
    missing = [n for n in needles if not find(xml, n)]
    log('PROBE %-42s %s' % (label, 'OK' if not missing else 'MISSING ' + str(missing)))
    findings.append((label, missing))
    return not missing


def cta():
    for label in ('شوف النتيجة', 'شوف الأمراض اللي فيها نفس أعراضك'):
        if find(dump(), label):
            return label
    return None


def step(name, fn):
    log('== %s' % name)
    try:
        return fn()
    except Exception:
        log('STEP FAILED: %s' % name)
        log(traceback.format_exc())
        return None


def main():
    r = subprocess.run(['adb', 'root'], capture_output=True, text=True)
    log('adb root: %s' % ((r.stdout or '').strip() + ' ' + (r.stderr or '').strip()).strip())
    subprocess.run(['adb', 'wait-for-device'], capture_output=True)
    time.sleep(2)
    log('adb shell uid after root: %s'
        % subprocess.run(ADB + ['id', '-u'], capture_output=True, text=True).stdout.strip())
    step('1. first open on a cleared install', lambda: open_and_time(True, 'cold'))
    xml = dump()
    shot('x0-home')
    log('home text: %r' % [n['text'] for n in nodes(xml) if n['text']][:6])
    xml = ensure_picker('home')
    if xml is not None:
        shot('x-picker')

    def arabic():
        ime = subprocess.run(ADB + ['settings', 'get', 'secure', 'default_input_method'],
                             capture_output=True, text=True).stdout.strip()
        log('the IME in use is %s' % ime)
        xml = ensure_picker('arabic')
        if xml is None:
            return
        type_into_search('إنفلونزا', per_letter=True, mid_shot='x5a-arabic-typing-3')
        xml = dump()
        shot('x5-arabic-typing')
        box = box_text(xml)
        log('search box after Arabic typing: %r' % box)
        log('picker labels as they are on this build: %r'
            % [n['text'] for n in nodes(xml) if n['text']][:40])
        typed = [t for t in box if t and SEARCH_HINT not in t]
        ok = any('إنفلونزا' in t for t in typed)
        log('PROBE %-42s %s' % ('Arabic letters landed in the search box',
                                'OK' if ok else 'MISSING (the box still holds only its placeholder; IME was %s)' % ime))
        findings.append(('Arabic letters landed in the search box',
                         [] if ok else ['box stayed empty']))
    step('2. typing Arabic letter by letter', arabic)

    def disease_under_symptoms():
        xml = ensure_picker('disease-below')
        if xml is None:
            return
        type_into_search('fever')
        time.sleep(2)
        xml = dump()
        shot('x13-fever-layout')
        seq = sorted([(n['center'][1], n['text']) for n in nodes(xml) if n['text']])
        log('vertical order after typing fever (y, text): %r' % (seq[:26],))
        hdr = [y for y, t in seq if 'أمراض اسمها فيه' in t or 'من دليل الأمراض' in t]
        sym = [y for y, t in seq if t in ('تأخر عام في النمو', 'تشنجات (نوبة)', 'إعاقة ذهنية',
                                          'ضيق نفس شديد', 'طفح جلدي', 'وجع في المفاصل')]
        if hdr and sym:
            ok = min(hdr) > min(sym)
            log('PROBE %-42s %s' % ('the disease section sits below the symptoms',
                                    'OK' if ok else 'FAILED (header y=%d, symptoms start y=%d)'
                                    % (min(hdr), min(sym))))
            findings.append(('the disease section sits below the symptoms', [] if ok else ['wrong order']))
        else:
            log('PROBE %-42s %s' % ('the disease section sits below the symptoms',
                                    'MISSING (header %r, symptom rows %r)' % (hdr, sym)))
    step('2b. where the disease section sits after typing a symptom', disease_under_symptoms)

    def name_search():
        xml = ensure_picker('name search')
        if xml is None:
            return
        type_into_search('influenza')
        xml = dump()
        shot('x1-influenza-search')
        want(xml, ['أمراض اسمها فيه', 'إنفلونزا'], 'name search finds إنفلونزا')
        if tap_text('إنفلونزا', exact=True):
            time.sleep(2)
            xml = dump()
            shot('x2-influenza-card')
            want(xml, ['حالة شائعة', 'ويكيداتا'], 'common-condition card for إنفلونزا')
            for closer in ('تمام', 'إغلاق'):
                if find(xml, closer, exact=True):
                    tap_text(closer, exact=True)
                    break
    step('3. the name search', name_search)

    def results():
        xml = ensure_picker('results')
        if xml is None:
            return
        type_into_search('suicidal')
        if not tap_text('أفكار إيذاء النفس أو الانتحار', exact=True):
            log('could not pick suicidal ideation')
        type_into_search('cough')
        if not tap_text('كحة', exact=True):
            log('could not pick cough')
        label = cta()
        if label and tap_text(label):
            time.sleep(4)
            xml = dump()
            shot('x3-results')
            want(xml, ['08008880700'], 'mental-health card and its number')
            want(xml, ['علامات خطر'], 'red-flag card on the results')
            log('results text: %r' % [n['text'] for n in nodes(xml) if n['text']][:10])
            if find(xml, 'إزاي بنحسب النتيجة'):
                tap_text('إزاي بنحسب النتيجة')
                time.sleep(2)
                xml2 = dump()
                shot('x3b-results-explained')
                log('after tapping the explanation: %r'
                    % [n['text'] for n in nodes(xml2) if 'شرح' in n['text'] or 'نحسب' in n['text']])
                want(xml2, ['إخفاء الشرح'], 'the explanation toggle flips to إخفاء الشرح')
            else:
                log('no «إزاي بنحسب النتيجة» on the results screen')
        else:
            log('no primary button found to open the results')
    step('4. the results screen', results)

    def history():
        xml = ensure_picker('history')
        if xml is None:
            return
        if tap_text('سجلي', exact=True):
            time.sleep(3)
            xml = dump()
            shot('x8-history')
            if not nodes(xml):
                log('the history screen came up with no text at all; waiting 5s and looking again')
                time.sleep(5)
                xml = dump()
                shot('x8b-history-later')
                log('second look: %r' % [n['text'] for n in nodes(xml) if n['text']][:8])
            want(xml, ['سجل الاختبارات'], 'history screen opens')
            log('history text: %r' % [n['text'] for n in nodes(xml) if n['text']][:10])
            subprocess.run(ADB + ['input', 'keyevent', 'KEYCODE_BACK'], capture_output=True)
            time.sleep(2)
        else:
            log('NO «سجلي» ON THE PICKER')
    step('5. my history after a saved test', history)

    def about():
        xml = ensure_picker('about')
        if xml is None:
            return
        if tap_text('عن التطبيق', exact=True):
            time.sleep(3)
            xml = dump()
            shot('x12-about')
            want(xml, ['عن التطبيق والمصادر'], 'the About pill actually opens About')
            subprocess.run(ADB + ['input', 'keyevent', 'KEYCODE_BACK'], capture_output=True)
            time.sleep(2)
        else:
            log('NO «عن التطبيق» ON THE PICKER')
    step('6. the About pill', about)

    def directory():
        xml = ensure_picker('directory')
        if xml is None:
            return
        if not find(xml, 'دليل الأمراض'):
            log('no «دليل الأمراض» on this build')
            return
        tap_text('دليل الأمراض')
        time.sleep(3)
        xml = dump()
        shot('x9-browse')
        log('browse text: %r' % [n['text'] for n in nodes(xml) if n['text']][:10])
        type_into_search('diabetes')
        for _ in range(20):
            xml = dump()
            if find(xml, 'سكري') or not find(xml, 'بحمّل'):
                break
            time.sleep(1)
        shot('x10-browse-search')
        want(xml, ['سكري'], 'the directory search finds سكري')
        if tap_text('سكري'):
            time.sleep(3)
            xml = dump()
            shot('x11-disease-detail')
            log('disease detail text: %r' % [n['text'] for n in nodes(xml) if n['text']][:14])
            want(xml, ['علامات ومصطلحات مرتبطة في المصدر'], 'the detail section carries its new title')
    step('7. the disease directory and a detail screen', directory)

    def scroll():
        xml = ensure_picker('scroll')
        if xml is None:
            return
        type_into_search('')
        xml = dump()
        log('count line before scrolling: %r'
            % [n['text'] for n in nodes(xml) if 'عرض' in n['text'] or 'بيّن' in n['text']])
        shot('x6-list-start')
        t0 = time.time()
        stuck = 0
        prev = None
        for i in range(60):
            subprocess.run(ADB + ['input', 'swipe', '540', '1900', '540', '500', '60'],
                           capture_output=True)
            time.sleep(0.35)
            if i % 15 == 14:
                x = dump()
                rows = [n['text'] for n in nodes(x) if n['text']]
                if rows == prev:
                    stuck += 1
                prev = rows
                log('after %d flings (%.0fs) first rows: %r' % (i + 1, time.time() - t0, rows[:4]))
        xml = dump()
        shot('x7-list-end')
        log('after 60 flings in %.0fs the screen reads: %r'
            % (time.time() - t0, [n['text'] for n in nodes(xml) if n['text']][:8]))
        log('PROBE scroll: %d rounds where the screen did not change' % stuck)
        findings.append(('long list scrolls without hanging',
                         [] if stuck < 3 else ['screen froze %d times' % stuck]))
    step('8. scrolling the long symptom list', scroll)

    step('9. second open on the same install, no clearing',
         lambda: open_and_time(False, 'warm'))

    log('== PROBE SUMMARY')
    for label, missing in findings:
        log('  %-42s %s' % (label, 'OK' if not missing else 'MISSING ' + str(missing)))
    for tag in ('cold', 'warm'):
        v = timings.get(tag)
        log('  %-42s %s' % ('open time (%s)' % tag, 'never' if v is None else '%.1fs' % v))
    return 0


if __name__ == '__main__':
    sys.exit(main())

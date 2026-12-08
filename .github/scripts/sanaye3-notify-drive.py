#!/usr/bin/env python3
"""Sign the debuggable sanaye3 build in through its own login screen, then wait
for the pushed notification.

No credentials are injected into SharedPreferences: the login goes through the
screen, as a person would do it. Every step leaves a dump and a screenshot in
build/demo/, so a missed tap is evidence instead of a silent failure.

Once the app says «متصل», this sends the customer request itself from inside
this same run (no marker file, no second workflow), then watches the system's
own notification record for «طلب جديد».
"""
import os, re, subprocess, time
import xml.etree.ElementTree as ET

PKG = "com.omegalampo.sanaye3"
EMAIL = "qa-plumber@sanaye3.test"
PASSWORD = "Sanaye3!2026"
OUT = "build/demo"
# A view-only run signs in, looks at the list and sends nothing.
VIEW_ONLY = os.path.exists(".github/sanaye3-view.txt")
os.makedirs(OUT, exist_ok=True)


def sh(*args, cwd=None):
    return subprocess.run(args, capture_output=True, text=True, cwd=cwd)


def dump(tag):
    sh("adb", "shell", "uiautomator", "dump", "/sdcard/ui.xml")
    sh("adb", "pull", "/sdcard/ui.xml", OUT + "/" + tag + ".xml")
    with open(OUT + "/" + tag + ".png", "wb") as f:
        subprocess.run(["adb", "exec-out", "screencap", "-p"], stdout=f)
    try:
        return ET.parse(OUT + "/" + tag + ".xml").getroot()
    except Exception:
        return None


def center(b):
    m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", b or "")
    if not m:
        return None
    x1, y1, x2, y2 = map(int, m.groups())
    return (x1 + x2) // 2, (y1 + y2) // 2


def all_text(root):
    if root is None:
        return ""
    return " ".join((n.get("text") or "") for n in root.iter("node"))


def tap_text(root, pattern, label):
    if root is None:
        print("NOTIFY no dump for " + label)
        return False
    for n in root.iter("node"):
        t = n.get("text") or ""
        if t and re.search(pattern, t):
            c = center(n.get("bounds"))
            if c:
                sh("adb", "shell", "input", "tap", str(c[0]), str(c[1]))
                print("NOTIFY tapped " + label + " at " + str(c) + " text=" + t[:40])
                return True
    print("NOTIFY not found: " + label + " pattern=" + pattern)
    return False


def fill(index, value, tag):
    root = dump(tag)
    if root is None:
        return False
    edits = [n for n in root.iter("node") if (n.get("class") or "").endswith("EditText")]
    print("NOTIFY " + tag + ": " + str(len(edits)) + " fields")
    if index < 0:
        index = len(edits) + index
    if index < 0 or len(edits) <= index:
        return False
    c = center(edits[index].get("bounds"))
    sh("adb", "shell", "input", "tap", str(c[0]), str(c[1]))
    time.sleep(1)
    sh("adb", "shell", "input", "text", value)
    return True


def fire_request():
    """Send the customer request from inside this same run, in the same second.

    No marker file and no second workflow: the login, the trigger and the
    notification watch all happen here, so the log carries one timeline.
    """
    print("NOTIFY firing the customer request")
    r = sh("python3", ".github/scripts/sanaye3-new-request.py")
    out = (r.stdout or "") + (r.stderr or "")
    with open(OUT + "/notify-trigger.txt", "w") as f:
        f.write(out)
    print("NOTIFY trigger rc=" + str(r.returncode))
    for line in out.strip().splitlines():
        print("NOTIFY trigger | " + line)
    return r.returncode == 0


def main():
    sh("adb", "install", "-r", "build/test-game/sanaye3-test.apk")
    sh("adb", "shell", "pm", "grant", PKG, "android.permission.POST_NOTIFICATIONS")
    sh("adb", "shell", "am", "force-stop", PKG)
    sh("adb", "logcat", "-c")
    sh("adb", "shell", "am", "start", "-n", PKG + "/.Main")
    time.sleep(10)

    root = dump("notify-01-start")
    print("NOTIFY screen 01: " + all_text(root)[:400])
    tap_text(root, "^أنا صنايعي", "role-provider")
    time.sleep(5)

    root = dump("notify-02-trade")
    print("NOTIFY screen 02: " + all_text(root)[:400])
    tap_text(root, "سباك", "trade-plumber")
    time.sleep(5)

    root = dump("notify-03-login")
    print("NOTIFY screen 03: " + all_text(root)[:400])
    fill(0, EMAIL, "notify-03-login")
    fill(-1, PASSWORD, "notify-04-password")
    root = dump("notify-05-filled")
    print("NOTIFY screen 05: " + all_text(root)[:400])
    tap_text(root, "دخول", "login-button")
    time.sleep(10)

    root = dump("notify-06-after-login")
    print("NOTIFY screen 06: " + all_text(root)[:400])

    root = dump("notify-06b-trade-after-login")
    if "اختار صنعتك" in all_text(root) or "اختار الصنعة" in all_text(root):
        tap_text(root, "سباك", "trade-plumber-after-login")
        time.sleep(4)
        dump("notify-06c-after-trade")

    connected = 0
    i = 0
    for i in range(40):
        time.sleep(3)
        root = dump("notify-07-wait")
        if "متصل" in all_text(root):
            connected = 1
            break
    print("NOTIFY connected=" + str(connected) + " polls=" + str(i))
    dump("notify-08-connected")
    if connected and VIEW_ONLY:
        print("NOTIFY view-only run: no request sent")
    elif connected:
        fire_request()
    else:
        print("NOTIFY not connected; no request sent, the app never showed «متصل»")

    got = 0
    if VIEW_ONLY:
        dump("notify-10-screen")
        print("NOTIFY view-only: list captured, nothing sent")
        return
    for i in range(90):
        r = sh("adb", "shell", "dumpsys", "notification", "--noredact")
        lines = [l for l in r.stdout.splitlines() if PKG in l or "طلب جديد" in l]
        rec = "\n".join(lines)
        with open(OUT + "/notify-record.txt", "w") as f:
            f.write(rec)
        with open(OUT + "/notify-record-full.txt", "w") as f:
            f.write(r.stdout[-20000:])
        if "طلب جديد" in rec:
            got = 1
            break
        time.sleep(2)
    print("NOTIFY record seen=" + str(got) + " polls=" + str(i))

    sh("adb", "shell", "cmd", "statusbar", "expand-notifications")
    time.sleep(2)
    dump("notify-09-shade")
    sh("adb", "shell", "cmd", "statusbar", "collapse")
    time.sleep(2)
    dump("notify-10-screen")

    lg = sh("adb", "logcat", "-d", "-v", "time")
    keep = [l for l in lg.stdout.splitlines() if PKG in l or "FATAL" in l or "ocket" in l]
    with open(OUT + "/notify-logcat.txt", "w") as f:
        f.write("\n".join(keep[-300:]))
    print("NOTIFY done")


if __name__ == "__main__":
    main()

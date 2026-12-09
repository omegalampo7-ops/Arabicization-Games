#!/usr/bin/env python3
"""Generate fixtures/pixelwheels/ar.po: the hand-written Arabic catalogue.

Keys come from upstream's de.po (msgctxt + msgid are identical across the
catalogues); every value here is written by hand for an Arabic player, not
translated word for word. Placeholders (%s, %d, %#, \\n) are preserved exactly.
"""
import re
import sys
from pathlib import Path

sys.path.insert(0, "/tmp/apkshot3/.github/scripts")
import arabic_pfb  # noqa: E402

ARABIC = re.compile("[\u0600-\u06FF]")
EDGES = re.compile("^([^\u0600-\u06FF]*)(.*?)([^\u0600-\u06FF]*)$", re.S)


def visual(text):
    """Shape Arabic into presentation forms and lay the words out right to left.

    The game draws every string left to right with no shaping and no bidi, so a
    label has to arrive already shaped and already in visual order. Arabic words
    are shaped one by one; a run of Latin words stays in its own order as one
    unit (reversing "Pixel Wheels" to "Wheels Pixel" would be wrong), and the
    unit order is reversed. A sentence-final punctuation mark moves to the left
    end, where the end of an Arabic sentence belongs.
    """
    text = "".join(c for c in text if not ("\u064b" <= c <= "\u0652" or c == "\u0670"))
    if not ARABIC.search(text):
        return text
    units = []
    latin = []
    for word in text.split(" "):
        if not ARABIC.search(word):
            latin.append(word)
            continue
        if latin:
            units.append(" ".join(latin))
            latin = []
        lead, core, trail = EDGES.match(word).groups()
        units.append(trail + arabic_pfb.shape(core) + lead)
    if latin:
        units.append(" ".join(latin))
    units.reverse()
    # The sentence ends at the left edge. Whatever punctuation closes the last
    # logical unit is moved there, in front of the whole line.
    lead_mark = ""
    tail = re.search(r"([.!\u061f\u060c:;]+)$", units[0])
    if tail:
        lead_mark = tail.group(1)
        units[0] = units[0][: tail.start()].rstrip()
    return lead_mark + " ".join(units)


SOURCE = Path("/tmp/pw/android/assets/po/de.po")
OUT = Path("/tmp/apkshot3/fixtures/pixelwheels/ar.po")

EXPR = "n==0?0:n==1?1:n==2?2:n%100>=3&&n%100<=10?3:n%100>=11&&n%100<=99?4:5"

T = {
    # championships and tracks
    "Country Life": "حياة الريف",
    "Welcome!": "أهلاً!",
    "River": "النهر",
    "Flood": "الطوفان",
    "Square Mountains": "جبال المربعات",
    "Let it snow": "خلّيها تثلج",
    "Don't slip!": "ماتزحلقش!",
    "Up, up, up... and down!": "فوق فوق فوق... ونازل!",
    "Pix Cities": "مدن البكسل",
    "Blocky Town": "مدينة المكعبات",
    "Tiny sur Mer": "تيني سير مير",
    "The Island": "الجزيرة",
    # credits screen
    "Pixel Wheels": "Pixel Wheels",
    "An open-source racing game": "لعبة سباقات مفتوحة المصدر",
    "Code": "الكود",
    "Pixels": "الرسومات",
    "Music": "الموسيقى",
    "Menu:": "القائمة:",
    "Victory:": "الفوز:",
    "Country Life championship:": "بطولة حياة الريف:",
    "Square Mountains championship:": "بطولة جبال المربعات:",
    "Pix Cities championship:": "بطولة مدن البكسل:",
    "Sound Effects": "المؤثرات الصوتية",
    "Other sound effects": "مؤثرات صوتية أخرى",
    "Fonts": "الخطوط",
    "Translations": "الترجمات",
    "German:": "الألمانية:",
    "Spanish:": "الإسبانية:",
    "Basque:": "الباسكية:",
    "Galician:": "الجاليكية:",
    "French:": "الفرنسية:",
    "Polish:": "البولندية:",
    "Swedish:": "السويدية:",
    "Russian:": "الروسية:",
    "Bengali:": "البنغالية:",
    "Chinese:": "الصينية:",
    "Esperanto:": "الإسبرانتو:",
    "Hungarian:": "الهنغارية:",
    "Turkish:": "التركية:",
    "Italian:": "الإيطالية:",
    "Dutch:": "الهولندية:",
    "Indonesian:": "الإندونيسية:",
    "Video Editing": "مونتاج الفيديو",
    "Special Thanks": "شكر خاص",
    "All bug reporters": "كل من أبلغ عن مشكلة",
    "All supporters on Patreon, Ko-fi and Paypal": "كل الداعمين على Patreon وKo-fi وPaypal",
    "Made with": "اتعملت بـ",
    # in-game screens
    "Settings affecting game play have been modified, scores won't be saved":
        "الإعدادات اللي بتأثر على اللعب اتغيرت، فالنتائج مش هتتحفظ",
    "RESTART": "إعادة",
    "BACK TO MENU": "رجوع للقائمة",
    "CONTINUE": "متابعة",
    "Gamepad config": "إعداد يد التحكم",
    "Game": "اللعبة",
    "Menu": "القائمة",
    "Activate": "تفعيل",
    "Trigger": "الزناد",
    "Back": "رجوع",
    "Brake": "الفرامل",
    "Pause": "إيقاف مؤقت",
    "Keyboard config": "إعداد لوحة المفاتيح",
    "ONE PLAYER": "لاعب واحد",
    "MULTI PLAYER": "عدة لاعبين",
    "QUICK RACE": "سباق سريع",
    "CHAMPIONSHIP": "البطولة",
    "SETTINGS": "الإعدادات",
    "SUPPORT": "الدعم",
    "Select Your Vehicles": "اختر مركباتك",
    "Some controllers are missing": "فيه يد تحكم مش متوصلة",
    "Paused": "إيقاف مؤقت",
    "RESUME": "متابعة",
    "QUIT TO MENU": "خروج للقائمة",
    "Select Championship": "اختر البطولة",
    "Select Game Mode": "اختر نمط اللعب",
    "Select Language": "اختر اللغة",
    "Select Players": "اختر اللاعبين",
    "2 PLAYERS": "لاعبان",
    "3 PLAYERS": "3 لاعبين",
    "4 PLAYERS": "4 لاعبين",
    "Select Track": "اختر الحلبة",
    "Best Lap": "أفضل لفة",
    "Best Total": "أفضل مجموع",
    "Select Your Vehicle": "اختر مركبتك",
    "Support": "الدعم",
    "Buy nice Pixel Wheels themed goodies!": "اشتري حاجات حلوة بطابع Pixel Wheels!",
    "SHOP": "المتجر",
    "Support Pixel Wheels development.": "ادعم تطوير Pixel Wheels.",
    "SUPPORT PAGE": "صفحة الدعم",
    # vehicles: descriptive names in Arabic, model names left as they are
    "2-Deuch": "2-Deuch",
    "Ant On-1": "Ant On-1",
    "Broster Truck": "Broster Truck",
    "C15 Vindieu": "C15 Vindieu",
    "Dark M": "Dark M",
    "Harvester": "الحاصدة",
    "Jeep": "Jeep",
    "Miramar": "Miramar",
    "BRGP42": "BRGP42",
    "Pickup": "بيك أب",
    "Highway Patrol": "دورية الطريق",
    "Red Lightning": "البرق الأحمر",
    "Roadster": "رودستر",
    "Rocket": "الصاروخ",
    "Santa Truck": "شاحنة بابا نويل",
    # misc
    "Share via": "شارك عبر",
    "Hit a bug? Use this button to report it.": "لقيت مشكلة؟ استخدم الزر ده للإبلاغ عنها.",
    "REPORT BUG": "أبلغ عن مشكلة",
    "Gamepad": "يد التحكم",
    "Keyboard": "لوحة المفاتيح",
    "Pie buttons": "أزرار دائرية",
    "Side buttons": "أزرار جانبية",
    "Casual": "عادي",
    "Pro": "محترف",
    "Legendary": "أسطوري",
    "Championship Rankings": "ترتيب البطولة",
    "Race Results": "نتائج السباق",
    "Congratulations, great race!": "مبروك، سباق رائع!",
    "You've got some serious driving skills!": "عندك مهارات سواقة حقيقية!",
    "You're a champ!": "أنت بطل!",
    "Congrats for this performance!": "مبروك على الأداء ده!",
    "Impressive!": "أداء مبهر!",
    "#": "#",
    "Best lap": "أفضل لفة",
    "Racer": "المتسابق",
    "Total time": "الوقت الكلي",
    "Points": "النقاط",
    "Race time": "وقت السباق",
    "Finish third or better at %s championship": "احتل المركز الثالث أو أفضل في بطولة %s",
    "Finish second or better at %s championship": "احتل المركز الثاني أو أفضل في بطولة %s",
    "Finish first at %s championship": "احتل المركز الأول في بطولة %s",
    "Finish third or better at %s championship in %s league": "احتل المركز الثالث أو أفضل في بطولة %s في دوري %s",
    "Finish second or better at %s championship in %s league": "احتل المركز الثاني أو أفضل في بطولة %s في دوري %s",
    "Finish first at %s championship in %s league": "احتل المركز الأول في بطولة %s في دوري %s",
    "About": "حول اللعبة",
    "Pixel Wheels %s": "Pixel Wheels %s",
    "CREDITS": "المساهمون",
    "WEB SITE": "الموقع",
    "Under the hood": "تفاصيل تقنية",
    "DEV. OPTIONS": "خيارات المطوّر",
    "Controls": "التحكم",
    "P%d": "لاعب %d",
    "Player #%d:": "اللاعب %d:",
    "Controls:": "التحكم:",
    "General": "عام",
    "Language:": "اللغة:",
    "Can't change while racing": "مش هينفع تغيّرها وأنت بتسابق",
    "Audio": "الصوت",
    "Sound FX:": "المؤثرات الصوتية:",
    "Music:": "الموسيقى:",
    "Video": "الصورة",
    "Fullscreen:": "ملء الشاشة:",
    "Rotate camera:": "تدوير الكاميرا:",
    "CONFIGURE": "إعداد",
    "Automatic": "تلقائي",
    "Zoom:": "التكبير:",
    "Thank you for playing!": "شكراً على لعبك!",
    "League": "الدوري",
    "P%d: %s": "لاعب %d: %s",
    "Player #%d: %s": "اللاعب %d: %s",
    "MAIN MENU": "القائمة الرئيسية",
    "[Locked]": "[مقفلة]",
    "CPU": "CPU",
    "New vehicle unlocked!": "فتحت مركبة جديدة!",
    "New championship unlocked!": "فتحت بطولة جديدة!",
    "Steer left": "لف يسار",
    "Steer right": "لف يمين",
    "Screenshot": "لقطة شاشة",
    "Up": "فوق",
    "Down": "تحت",
    "Left": "يسار",
    "Right": "يمين",
    "1st": "الأول",
    "2nd": "الثاني",
    "3rd": "الثالث",
    "4th": "الرابع",
    "5th": "الخامس",
    "6th": "السادس",
    "Disconnected": "غير متصل",
    "OPEN LOG FILE FOLDER": "افتح مجلد ملف السجل",
}

# plural entries, keyed by msgid_plural; six Arabic forms in the order the po
# header declares them (zero, one, two, few, many, other)
P = {
    "Hit %# vehicles with a missile": [
        "ضربت مركبة بصاروخ",
        "ضربت مركبة بصاروخ",
        "ضربت مركبتين بصاروخ",
        "ضربت %# مركبات بصاروخ",
        "ضربت %# مركبة بصاروخ",
        "ضربت %# مركبة بصاروخ",
    ],
    "Leave road %# times": [
        "خرجت عن الطريق",
        "خرجت عن الطريق مرة",
        "خرجت عن الطريق مرتين",
        "خرجت عن الطريق %# مرات",
        "خرجت عن الطريق %# مرة",
        "خرجت عن الطريق %# مرة",
    ],
    "Drive in the sand %# times": [
        "سقت على الرمل",
        "سقت على الرمل مرة",
        "سقت على الرمل مرتين",
        "سقت على الرمل %# مرات",
        "سقت على الرمل %# مرة",
        "سقت على الرمل %# مرة",
    ],
    "Pick %# bonuses": [
        "جمعت مكافآت",
        "جمعت مكافأة",
        "جمعت مكافأتين",
        "جمعت %# مكافآت",
        "جمعت %# مكافأة",
        "جمعت %# مكافأة",
    ],
}

# Names, brands and proper nouns that stay Latin.
KEEP = {
    "Aurélien Gâteau", "Antonin Gâteau", "Thomas Tripon", "FoxSynergy", "Tom Haigh", "domasx2",
    "Severin Meyer", "Tup Wanders", "Google", "Christian Schrötter", "Victor Hck", "Josu Igoa",
    "Un Galego Mais", "PandaCoderPL, Marek Szumny", "Sanchez", "Nickoriginal", "Oymate", "Lu Xu",
    "Jorge Maldonado Ventura", "Balázs Úr", "nxjoseph", "Dario Canossi", "Heimen Stoffels",
    "Neko Nekowazarashi", "Clara Gâteau", "Guillaume Roche", "Ethan Chapman", "Marek Szumny",
    "LibGDX", "Tiled", "Aseprite", "SFXR Qt", "Android Studio", "Xolonium", "Kwajong", "Noto",
    "-",
    # music and sound titles keep their own names, quotes included
    '\\"Lightspeed\\"', '\\"Core Descent (16-bit) v0.9\\"', '\\"Cosmo Blast v1.0\\"',
    '\\"Lunar Harvest v1.0\\"', '\\"Bouncing Baal v0.95\\"', '\\"Car tire squeal skid loop\\"',
    '\\"Racing car engine sound loops\\"',
}


def main():
    text = SOURCE.read_text()
    blocks = re.split(r"\n\n+", text)
    header = (
        'msgid ""\nmsgstr ""\n'
        '"Content-Type: text/plain; charset=UTF-8\\n"\n'
        '"Language: ar\\n"\n'
        '"Plural-Forms: nplurals=6; plural=' + EXPR + ';\\n"\n'
    )
    entries, missing = [], []
    for block in blocks:
        msgid_m = re.search(r'^msgid "((?:[^"\\]|\\.)*)"', block, re.M)
        if not msgid_m or not msgid_m.group(1):
            continue
        msgid = msgid_m.group(1)
        context = re.search(r'^msgctxt "((?:[^"\\]|\\.)*)"', block, re.M)
        lines = []
        if context:
            lines.append('msgctxt "%s"' % context.group(1))
        lines.append('msgid "%s"' % msgid)
        plural = re.search(r'^msgid_plural "((?:[^"\\]|\\.)*)"', block, re.M)
        if plural:
            key = plural.group(1)
            forms = P.get(key)
            if forms is None:
                missing.append(key)
                forms = [msgid] * 6
            lines.append('msgid_plural "%s"' % key)
            lines.extend('msgstr[%d] "%s"' % (i, visual(f)) for i, f in enumerate(forms))
        else:
            value = T.get(msgid)
            if value is None and msgid in KEEP:
                value = msgid
            if value is None:
                missing.append(msgid)
                value = msgid
            lines.append('msgstr "%s"' % visual(value))
        entries.append("\n".join(lines))

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(header + "\n" + "\n\n".join(entries) + "\n")
    print("wrote", OUT, "entries:", len(entries))
    if missing:
        print("MISSING (%d):" % len(missing))
        for m in missing:
            print("  ", m)


if __name__ == "__main__":
    main()

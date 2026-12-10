import re, sys, json
from collections import Counter
sys.path.insert(0,'/tmp/shape')
from proportional import retag_proportional, spans, TAG
from shaper2 import to_visual_v2
ANCHOR=re.compile(r'\{\d+\}|[@:]?[A-Za-z][A-Za-z0-9_.:/@-]*')

def load_cont(p):
    raw=open(p,encoding='utf-8').read().split('\n'); d={}; i=0
    while i<len(raw):
        ln=raw[i]
        if ' = ' in ln and not ln.lstrip().startswith('#'):
            k,v=ln.split(' = ',1)
            while v.endswith('\\') and i+1<len(raw) and not re.match(r'^[A-Za-z0-9_.@-]+ = ', raw[i+1]):
                i+=1; v=v[:-1]+raw[i]
            d[k.strip()]=v.strip()
        i+=1
    return d

HAND2={
 'asset.image.size':'[accent]الحجم: [lightgray]{0}x{1}',
 'asset.image.toolarge':'الصورة ([lightgray]{0}x{1}[]) كبيرة جدًا. أقصى حجم {2}x{3}.',
 'asset.image.name':'[accent]اسم الملف: [lightgray]{0}',
 'asset.image.region.name':'[accent]اسم المنطقة: [lightgray]{0}',
 'asset.image.path':'[accent]المسار: [lightgray]{0}',
 'asset.image.env':'[accent]بيستخدم أطلس البيئة: [lightgray]{0}',
 'asset.image.filesize':'[accent]حجم الملف: [lightgray]{0}',
 'landing.import':'أقصى إجمالي استيراد: {0} [accent]{1}[lightgray]/دقيقة',
 'wave.cap':'[accent]الموجة {0}/{1}',
 'bar.powerbuffer':'بطاريات: {0}/{1}',
 'bar.powerstored':'مخزن: {0}/{1}',
 'bar.powerlines':'توصيلات: {0}/{1}',
 'server.version':'[gray]نسخة {0} {1}',
 'schematic.flip':'[accent][[{0}][]/[accent][[{1}][]: اقلب المخطط',
 'split.pickup':'فيه مباني وحدة النواة تقدر تشيلها.\\nقف فوق [accent]الحاوية[] دي، شيلها وحطها على [accent]منصة التحميل[].\\n(الأزرار الافتراضية [accent][[[] و [accent]][] عشان تشيل وتنزل)',
 'schematic.disabled':'[scarlet]المخططات مقفولة[]\\nمش مسموح تستخدم مخططات على [accent]الخريطة[] أو [accent]السيرفر[] ده.',
 'sector.lost':'القطاع [accent]{0}[] ضاع!',
 'sector.capture':'القطاع [accent]{0}[] اتاخد!',
 'bar.strength':'[stat]{0}[lightgray]x قوة',
 'editor.savechanges':'[scarlet]عندك تغييرات مش محفوظة!\\n\\n[]عايز تحفظها؟',
 'campaign.rework.serpulo':'[accent]⚠ حملة سيربولو اتعملت من جديد.[]\\n\\nأماكن القطاعات وصعوبتها اتغيرت. ممكن تقابل مشاكل من حفظات حملة قديمة على التخطيط القديم.\\n\\nلتجربة أنضف، فكر في تصفير حفظات الحملة من الإعدادات.',
 'save.assets.missing.info':'[scarlet]⚠ الحفظ ده فيه أصول ناقصة![]\\n\\n[lightgray]ده غالبًا لأن ملف الحفظ ما اتصدّرش صح.\\n[lightgray]لما تشارك حفظات، صدّرها من واجهة اللعبة بس. متنسخش ملفات الحفظ مباشرة.\\n[lightgray]لو لازم تنقل ملفات، اتأكد إن مجلد [accent]assetCache[] بيتنقل معاها.',
 'frontier.tutorial1':'The :additive-reconstructor: [accent]معيد تركيب تجميعي[]\\nبيرقي وحدات المستوى 1 للمستوى 2\\nبـ:silicon: سيليكون و:graphite: جرافيت.\\n\\n[accent]ركّب []:dagger:[accent] خنجر\\nعلى []:mace:[accent] دبّوس.',
 'setting.uiscale.description':'بيغيّر حجم واجهة الاستخدام.\\nيحتاج إعادة تشغيل ليُطبَّق.',
 'setting.macnotch.description':'على أجهزة ماك اللي فيها نوتش، بينزّل الواجهة تحت عشان متتغطاش.\\nيحتاج إعادة تشغيل ليُطبَّق.',
 'credits.text':'من صنع [royal]Anuken[] - [sky]anukendev@gmail.com[]',
 'sector.lost':'القطاع [accent]{0}[white] ضاع!',
 'sector.capture':'القطاع [accent]{0}[white] اتاخد!',
 'bullet.splashdamage':'[stat]{0}[lightgray] ضرر مساحي ~ [stat]{1}[lightgray] بلاطة',
 'bullet.suppression':'[stat]{0}[lightgray] ثانية تعطيل إصلاح ~ [stat]{1}[lightgray] بلاطة',
 'bullet.empboost':'[stat]{0}%[lightgray] دفع زائد ~ [stat]{1}[lightgray]',
 'bullet.empslowdown':'[stat]{0}%[lightgray] دفع زائد لطاقة العدو ~ [stat]{1}[lightgray]',
 'bullet.lightning':'[stat]{0}x[lightgray] برق ~ [stat]{1}[lightgray] ضرر',
 'bullet.lightninginterval':'[stat]{0}[lightgray] بلاطة فاصلة ~ [stat]{1}[lightgray] بلاطة طول',
 'mods.browser.latest':'[lightgray]الأحدث',
 'mod.installed':'[lightgray]مثبت',
 'nearpoint':'[scarlet]اسيب نقطة الإنزال فورا[]\\nالفناء قريب',
 'respawn':'[accent]{0}[] عشان ترجع للحياة',
 'cancelbuilding':'[accent]{0}[] عشان تلغي الخطة',
 'selectschematic':'[accent]{0}[] عشان تختار وتنسخ',
 'pausebuilding':'[accent]{0}[] عشان توقف البناء',
 'resumebuilding':'[scarlet]{0}[] عشان تكمل البناء',
 'enablebuilding':'[scarlet]{0}[] عشان تفعل البناء',
 'mod.installed':'مثبت',
 'showui':'الواجهة مخفية.\\nدوس [accent]{0}[] عشان تظهرها.',
 'placement.blockselectkeys':'\\n[lightgray]مفتاح: [{0},',
 'locales.info':'هنا تقدر تضيف حزم ترجمة للغات معينة لخريطتك. في حزم الترجمة، كل خاصية ليها اسم وقيمة. معالجات العالم والأهداف بتستخدم الخصائص دي بأسمائها. وبتدعم تنسيق النص (استبدال العناصر النائبة بالقيم الحقيقية).\\n\\n[cyan]مثال خاصية:\\n[]name: [accent]timer[]\\nvalue: [accent]مؤقت مثال، الوقت الباقي: {0}[]\\n\\n[cyan]الاستخدام:\\n[]حطها كنص الهدف: [accent]@timer\\n\\n[]اطبعها في معالج عالم:\\n[accent]localeprint "timer"\\nformat time\\n[gray](حيث time متغير محسوب لوحده)',
 'be.update':'يتوفر إصدار Bleeding Edge جديد:',
 'link.google-play.description':'صفحة متجر Google Play',
 'onset.arcfurnace':'فرن القوس محتاج :sand: [accent]رمل[] و:graphite: [accent]جرافيت[] عشان يعمل :silicon: [accent]سيليكون[].\\n[accent]ومحتاج[] طاقة كمان.',
}

def colours(s): return [t[1:-1] for t in TAG.findall(s) if t!='[]']

def plain(s): return TAG.sub('',s)

def sig(v):
    """Where each colour tag sits, as (name, words of text before it) per line."""
    res=[]
    for line in v.split('\\n'):
        parts=[]; words=0; pos=0
        for m in TAG.finditer(line):
            words+=len(line[pos:m.start()].split())
            if m.group(0)[1:-1]:            # a reset [] colours nothing, ignore it
                parts.append((m.group(0)[1:-1], words))
            pos=m.end()
        res.append(parts)
    return res

def names_per_line(v):
    return [[t[1:-1] for t in TAG.findall(l) if t!='[]'] for l in v.split('\\n')]

def eff_tags(s):
    """Colour tags that colour something: a tag with text after it before the next tag."""
    out=Counter()
    for line in s.split('\\n'):
        for m in TAG.finditer(line):
            after=line[m.end():]; nxt=TAG.search(after)
            text=after[:nxt.start()] if nxt else after
            name=m.group(0)[1:-1]
            if name and text.strip(): out[name]+=1
    return out

def lost_keys(d, E):
    return set(k for k in d if k in E and (eff_tags(E[k])-eff_tags(d[k])))

def extra_keys(d, E):
    return set(k for k in d if k in E and (eff_tags(d[k])-eff_tags(E[k])))

def visual_names_ok(vis,en):
    a=names_per_line(vis); b=names_per_line(en)
    if len(a)!=len(b): return False
    return all(list(reversed(x))==y for x,y in zip(a,b))

def retag_anchor(ar,en):
    plain=TAG.sub('',ar); esp=[(c,t) for c,t in spans(en) if c]
    if not esp: return ar,True
    placed=[]
    for c,t in esp:
        pos=None
        for a in ANCHOR.findall(t):
            p=plain.find(a)
            if p>=0: pos=(p,p+len(a)); break
        if pos is None: return ar,False
        placed.append((c,pos))
    placed.sort(key=lambda x:x[1][0]); out=[];last=0
    for c,(s,e) in placed:
        if s<last: return ar,False
        out.append(plain[last:s]); out.append('[%s]%s[]'%(c,plain[s:e])); last=e
    out.append(plain[last:]); return ''.join(out),True

def main():
    IN  = sys.argv[1] if len(sys.argv)>1 else '/tmp/shape/work/logical-0.4.properties'
    OUTL= sys.argv[2] if len(sys.argv)>2 else IN
    OUTV= sys.argv[3] if len(sys.argv)>3 else '/tmp/shape/work/visual-0.4.properties'
    L=load_cont(IN)
    E=load_cont('/tmp/pub031/stock-base.properties')
    ORIG=load_cont('/downloads/bundle_ar-0.3.logical.properties')
    for _k,_v in ORIG.items():
        if _k not in L: L[_k]='\\n'.join(reversed(_v.split('\\n')))
    rep={'hand2':0,'colour_fixed':0,'colour_left':[],'colour_hand_kept':0}
    out={}
    for k,v in L.items():
        hand = k in HAND2
        if hand: v=HAND2[k]; rep['hand2']+=1
        en=E.get(k)
        if en and hand:
            rep['colour_hand_kept']+=1
        elif en and sig(v)!=sig(en):
            cand=None
            nv,ok=retag_anchor(v,en)
            if ok and sig(nv)==sig(en) and plain(nv)==plain(v): cand=nv
            else:
                p=retag_proportional(v,en)
                if p and sig(p)==sig(en) and plain(p)==plain(v): cand=p
            if cand is not None: v=cand; rep['colour_fixed']+=1
            else: rep['colour_left'].append(k)
        out[k]=v
    with open(OUTL,'w',encoding='utf-8') as f:
        for k,v in out.items(): f.write(f'{k} = {v}\n')
    with open(OUTV,'w',encoding='utf-8') as f:
        for k,v in out.items(): f.write(f'{k} = {to_visual_v2(v)}\n')
    print(json.dumps({k:(len(v) if isinstance(v,list) else v) for k,v in rep.items()},ensure_ascii=False))
    print('colour_left',rep['colour_left'][:12])
    # final scan
    PH=re.compile(r'\{\d+\}')
    print('ph multiset diffs:',len([k for k in out if k in E and sorted(PH.findall(out[k]))!=sorted(PH.findall(E[k]))]))
    print('ph order diffs:',len([k for k in out if k in E and PH.findall(out[k])!=PH.findall(E[k])]))
    print('colour seq diffs (logical):',len([k for k in out if k in E and colours(out[k])!=colours(E[k])]))
    print('colour position diffs (logical):',len([k for k in out if k in E and sig(out[k])!=sig(E[k])]))
    V={k:to_visual_v2(v) for k,v in out.items()}
    print('VISUAL colour multiset diffs:',len([k for k in V if k in E and sorted(colours(V[k]))!=sorted(colours(E[k]))]))
    print('VISUAL colour name order diffs:',len([k for k in V if k in E and not visual_names_ok(V[k],E[k])]))
    print('VISUAL ph multiset diffs:',len([k for k in V if k in E and sorted(PH.findall(V[k]))!=sorted(PH.findall(E[k]))]))
    print('VISUAL line count diffs:',len([k for k in V if k in E and V[k].count('\\n')!=E[k].count('\\n')]))
    # Hard gate: the file that ships is the visual one. If building it loses more
    # colour tags than the logical file already had, the build is wrong.
    lost_log=lost_keys(out,E); lost_vis=lost_keys(V,E)
    print('LOST colour tags (effective): logical %d keys, visual %d keys' % (len(lost_log),len(lost_vis)))
    print('EXTRA colour tags (effective): visual %d keys' % len(extra_keys(V,E)))
    if len(lost_vis) > len(lost_log):
        sys.exit('BUILD FAILED: the visible bundle loses colour tags in %d keys, '
                 'the logical source in %d. Fix the builder, do not ship.' % (len(lost_vis), len(lost_log)))
    print('GATE ok: visual lost %d <= logical lost %d' % (len(lost_vis), len(lost_log)))
    print('line count diffs:',len([k for k in out if k in E and out[k].count('\\n')!=E[k].count('\\n')]))
    print('unbalanced brackets:',[k for k in out if k in E and (out[k].replace('[[','').count('[')!=out[k].replace(']]','').count(']'))][:5])
main()

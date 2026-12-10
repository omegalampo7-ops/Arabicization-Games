import re, sys, json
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
 'schematic.flip':'[accent]{0}[lightgray]/[accent]{1}[lightgray]: اقلب المخطط',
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
    L=load_cont('/tmp/shape/work/logical-0.4.properties')
    E=load_cont('/tmp/pub031/stock-base.properties')
    ORIG=load_cont('/downloads/bundle_ar-0.3.logical.properties')
    for _k,_v in ORIG.items():
        if _k not in L: L[_k]='\\n'.join(reversed(_v.split('\\n')))
    rep={'hand2':0,'colour_fixed':0,'colour_left':[]}
    out={}
    for k,v in L.items():
        if k in HAND2: v=HAND2[k]; rep['hand2']+=1
        en=E.get(k)
        if en and colours(v)!=colours(en):
            nv,ok=retag_anchor(v,en)
            if ok: v=nv; rep['colour_fixed']+=1
            else:
                p=retag_proportional(v,en)
                if p: v=p; rep['colour_fixed']+=1
                else: rep['colour_left'].append(k)
        out[k]=v
    with open('/tmp/shape/work/logical-0.4.properties','w',encoding='utf-8') as f:
        for k,v in out.items(): f.write(f'{k} = {v}\n')
    with open('/tmp/shape/work/visual-0.4.properties','w',encoding='utf-8') as f:
        for k,v in out.items(): f.write(f'{k} = {to_visual_v2(v)}\n')
    print(json.dumps({k:(len(v) if isinstance(v,list) else v) for k,v in rep.items()},ensure_ascii=False))
    print('colour_left',rep['colour_left'][:12])
    # final scan
    PH=re.compile(r'\{\d+\}')
    print('ph multiset diffs:',len([k for k in out if k in E and sorted(PH.findall(out[k]))!=sorted(PH.findall(E[k]))]))
    print('ph order diffs:',len([k for k in out if k in E and PH.findall(out[k])!=PH.findall(E[k])]))
    print('colour seq diffs:',len([k for k in out if k in E and colours(out[k])!=colours(E[k])]))
    print('line count diffs:',len([k for k in out if k in E and out[k].count('\\n')!=E[k].count('\\n')]))
    print('unbalanced brackets:',[k for k in out if k in E and (out[k].replace('[[','').count('[')!=out[k].replace(']]','').count(']'))][:5])
main()

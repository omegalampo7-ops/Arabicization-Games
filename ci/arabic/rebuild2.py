"""0.4 logical: top-down lines, three text fixes, batch-file authority, EN-driven tags."""
import re, sys, json
sys.path.insert(0,'/tmp/shape')
from proportional import retag_proportional, spans, TAG

ANCHOR = re.compile(r'\{\d+\}|[@:]?[A-Za-z][A-Za-z0-9_.:/@-]*')

def load_kv(p):
    d={}
    for ln in open(p,encoding='utf-8').read().split('\n'):
        if ' = ' in ln:
            k,v=ln.split(' = ',1); d[k.strip()]=v.strip()
    return d

def load_lines(p):
    out=[]
    for ln in open(p,encoding='utf-8').read().split('\n'):
        if ' = ' in ln:
            k,v=ln.split(' = ',1); out.append([k.strip(), v.strip()])
        else:
            out.append([None, ln])
    return out


HAND = {
 'lst.format': 'استبدل العنصر النائب الجاي في مخزن النص بقيمة.\\nمبيعملش حاجة لو الشكل غلط.\\nشكل العنصر النائب: "{[accent]رقم 0-9[]}"\\nمثال:\\n[accent]print "test {0}"\\nformat "example"',
 'gz.conveyors': 'ابحث وحط :conveyor: [accent]سيور[] تنقل الموارد المعدنة\\nمن المثاقيب للنواة.\\n\\nاسحب عشان تحط كذا سير ورا بعض.\\nلف [accent]العجلة[] عشان تدوّر.',
}

def flip_lines(v):
    return v if '\\n' not in v else '\\n'.join(reversed(v.split('\\n')))

FIX = {
 'schematic.info': ('{1}x{0}، {2} مبنى', '{0}x{1}، {2} مبنى'),
 'bar.heatpercent': ('الحرارة: {1}( {0}%(', 'الحرارة: {0} ({1}%)'),
}

def retag_anchor(ar, en):
    plain=TAG.sub('',ar)
    esp=[(c,t) for c,t in spans(en) if c]
    if not esp: return ar, True
    placed=[]
    for c,t in esp:
        pos=None
        for a in ANCHOR.findall(t):
            p=plain.find(a)
            if p>=0: pos=(p,p+len(a)); break
        if pos is None: return ar, False
        placed.append((c,pos))
    placed.sort(key=lambda x:x[1][0])
    out=[];last=0
    for c,(s,e) in placed:
        if s<last: return ar, False
        out.append(plain[last:s]); out.append('[%s]%s[]'%(c,plain[s:e])); last=e
    out.append(plain[last:])
    return ''.join(out), True

def main():
    L=load_lines('/downloads/bundle_ar-0.3.logical.properties')
    E=load_kv('/tmp/pub031/stock-base.properties')
    B={}
    for i in range(1,7): B.update(load_kv(f'/tmp/batch{i}.properties'))
    out=[]; rep={'text_fixed':[], 'from_batch':0, 'anchor':0, 'proportional':0, 'left_short':[], 'flipped':0}
    for k,v in L:
        if k is None: out.append(v); continue
        src=v
        if k in HAND: nv=HAND[k]; rep.setdefault('hand',0); rep['hand']=rep.get('hand',0)+1
        elif k in B and (any(0x0600<=ord(c)<=0x06FF for c in B[k]) or not any(0x0600<=ord(c)<=0x06FF for c in v)):
            nv=B[k]; rep['from_batch']+=1
        else:
            nv=flip_lines(v)
            if nv!=v: rep['flipped']+=1
            if k in FIX and nv==FIX[k][0]:
                nv=FIX[k][1]; rep['text_fixed'].append(k)
        en=E.get(k)
        if en and len(TAG.findall(nv))<len(TAG.findall(en)):
            nv2,ok=retag_anchor(nv,en)
            if ok: nv=nv2; rep['anchor']+=1
            else:
                p=retag_proportional(nv,en)
                if p: nv=p; rep['proportional']+=1
                else: rep['left_short'].append(k)
        out.append(k+' = '+nv)
    open('/tmp/shape/work/logical-0.4.properties','w',encoding='utf-8').write('\n'.join(out)+'\n')
    print(json.dumps({k:(len(v) if isinstance(v,list) else v) for k,v in rep.items()},ensure_ascii=False))
    print('left_short',rep['left_short'][:20])

main()

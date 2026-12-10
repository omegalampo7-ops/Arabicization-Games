import re, sys, json
sys.path.insert(0,'/tmp/shape')
from proportional import retag_proportional, spans, TAG
ANCHOR=re.compile(r'\{\d+\}|[@:]?[A-Za-z][A-Za-z0-9_.:/@-]*')

def load_kv(p):
    d={}
    for ln in open(p,encoding='utf-8').read().split('\n'):
        if ' = ' in ln:
            k,v=ln.split(' = ',1); d[k.strip()]=v.strip()
    return d

def tag_seq(s): return TAG.findall(s)

def retag_anchor(ar,en):
    plain=TAG.sub('',ar)
    esp=[(c,t) for c,t in spans(en) if c]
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
    L=load_kv('/tmp/shape/work/logical-0.4.properties')
    E=load_kv('/tmp/pub031/stock-base.properties')
    rep={'matched':0,'anchor':0,'proportional':0,'stripped':[],'still_diff':[]}
    out={}
    for k,v in L.items():
        en=E.get(k)
        if not en: out[k]=v; continue
        # normalise to EN's colour sequence, counting only colour names
        def colours(s): return [t[1:-1] for t in tag_seq(s) if t!='[]']
        if colours(v)==colours(en): out[k]=v; rep['matched']+=1; continue
        nv,ok=retag_anchor(v,en)
        if ok: out[k]=nv; rep['anchor']+=1; continue
        p=retag_proportional(v,en)
        if p: out[k]=p; rep['proportional']+=1
        else:
            out[k]=TAG.sub('',v); rep['stripped'].append(k); continue
        if colours(out[k])!=colours(en): rep['still_diff'].append(k)
    with open('/tmp/shape/work/logical-0.4.properties','w',encoding='utf-8') as f:
        for k,v in out.items(): f.write(f'{k} = {v}\n')
    print(json.dumps({k:(len(v) if isinstance(v,list) else v) for k,v in rep.items()},ensure_ascii=False))
    print('stripped',rep['stripped'][:10])

main()

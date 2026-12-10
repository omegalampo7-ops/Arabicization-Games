import re, sys
sys.path.insert(0,'/tmp/shape')
import arabic_shaper as S
TAG=re.compile(r'\[[a-z#0-9]*\]')

def spans(text):
    res=[];cur=None;buf='';i=0
    while i<len(text):
        m=TAG.match(text,i)
        if m:
            if buf: res.append((cur,buf))
            buf=''; name=m.group(0)[1:-1]; cur=None if name=='' else name
            i=m.end(); continue
        buf+=text[i]; i+=1
    if buf: res.append((cur,buf))
    return res

def line_visual(line):
    # A tag at the end of a logical line colours everything to the end of that
    # line. After reversal it belongs at the front, so move it there instead of
    # letting spans() drop it. A trailing reset [] is left alone.
    moved=[]
    while True:
        m=re.search(r'(\[[a-z#0-9]+\])\s*$', line)
        if not m: break
        moved.insert(0, m.group(1)); line=line[:m.start()]
    line=''.join(moved)+line
    sp=spans(line)
    # strip each span and remember whether whitespace separated it from its neighbour
    texts=[t for _,t in sp]
    cols=[c for c,_ in sp]
    seps=[]
    for i in range(len(texts)-1):
        sep=' ' if (texts[i]!=texts[i].rstrip() or texts[i+1]!=texts[i+1].lstrip()) else ''
        seps.append(sep)
    stripped=[t.strip() for t in texts]
    has_ar=[any(0x0600<=ord(ch)<=0x06FF for ch in t) for t in stripped]
    # Group neighbouring spans that carry no Arabic into one LTR run. Mindustry
    # has no bidi: runs swap places, but the order inside a run must survive, or
    # two placeholders either side of a colour tag come out swapped.
    groups=[]; cur=[]
    for i in range(len(sp)):
        if has_ar[i]:
            if cur: groups.append(cur); cur=[]
            groups.append([i])
        else:
            cur.append(i)
    if cur: groups.append(cur)
    def emit(i):
        t=stripped[i]; c=cols[i]
        vis=S._visual_line(t) if has_ar[i] else t
        return ('[%s]%s[]'%(c,vis)) if c else vis
    out=[]
    for gi in range(len(groups)-1,-1,-1):
        g=groups[gi]
        for k,i in enumerate(g):
            if k>0: out.append(seps[i-1])
            out.append(emit(i))
        if gi>0: out.append(seps[g[0]-1])
    return re.sub(r' {2,}',' ',''.join(out))

def to_visual_v2(value):
    if not any(0x0600<=ord(ch)<=0x06FF for ch in value): return value
    return '\\n'.join(line_visual(l) for l in value.split('\\n'))

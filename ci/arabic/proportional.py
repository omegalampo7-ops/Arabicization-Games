import re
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
def words(s):
    return s.split(' ')
def retag_proportional(ar, en):
    e_lines=en.split('\\n'); a_lines=ar.split('\\n')
    if len(e_lines)!=len(a_lines): return None
    out_lines=[]
    for el,al in zip(e_lines,a_lines):
        e_sp=[(c,t) for c,t in spans(el) if c]
        if not e_sp:
            out_lines.append(TAG.sub('',al)); continue
        aw=words(TAG.sub('',al))
        ew=words(TAG.sub('',el))
        # word index ranges of coloured spans in EN
        idx=0; ranges=[]
        for c,t in spans(el):
            n=len(words(t)) if t.strip() else 0
            if c: ranges.append((c,idx,idx+n))
            idx+=n
        tot=max(1,len(ew)); atot=max(1,len(aw))
        if not aw: return None
        marks=[]
        for c,s,e in ranges:
            s2=round(s*atot/tot); e2=max(s2+1, round(e*atot/tot))
            s2=min(s2,atot-1); e2=min(e2,atot)
            if e2<=s2:
                # never write a tag with nothing to colour: an English tag that
                # opens the line colours the whole line, any other tag takes the
                # nearest word
                if s==0: s2,e2=0,atot
                else: e2=min(atot,s2+1)
            marks.append((c,s2,e2))
        marks.sort(key=lambda x:x[1])
        res=[];last=0
        for c,s,e in marks:
            if s<last: continue
            res.append(' '.join(aw[last:s]))
            res.append('[%s]%s[]'%(c,' '.join(aw[s:e])))
            last=e
        res.append(' '.join(aw[last:]))
        out_lines.append(re.sub(r' {2,}',' ',' '.join(x for x in res if x!='')).strip())
    return '\\n'.join(out_lines)

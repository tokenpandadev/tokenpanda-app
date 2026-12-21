# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
# Code quality measures: file and function sizes, complexity, nesting, repeated code. Usage: python3 -I measure.py <repo> <out.json>
import os,re,sys,json,hashlib
from collections import defaultdict
root=sys.argv[1]; out=sys.argv[2]
def files(dirs):
    for d in dirs:
        for dp,dn,fn in os.walk(os.path.join(root,d)):
            if '.build' in dp or 'Generated' in dp: continue
            for f in fn:
                if f.endswith('.swift'): yield os.path.join(dp,f)
def strip(src):
    # blank out strings and comments, keep newlines; also count comment lines
    o=[];i=0;n=len(src);cl=set();line=1
    while i<n:
        c=src[i]
        if src.startswith('//',i):
            cl.add(line)
            while i<n and src[i]!='\n': o.append(' ');i+=1
        elif src.startswith('/*',i):
            depth=0
            while i<n:
                if src.startswith('/*',i): depth+=1;o.append('  ');i+=2;continue
                if src.startswith('*/',i):
                    depth-=1;o.append('  ');i+=2
                    if depth==0: break
                    continue
                if i<n:
                    if src[i]=='\n': line+=1;o.append('\n')
                    else: cl.add(line);o.append(' ')
                    i+=1
        elif src.startswith('"""',i):
            o.append('"""');i+=3
            while i<n and not src.startswith('"""',i):
                o.append('\n' if src[i]=='\n' else ' ');line+=src[i]=='\n';i+=1
            o.append('"""');i+=3
        elif c=='"':
            o.append('"');i+=1
            while i<n and src[i]!='"' and src[i]!='\n':
                if src[i]=='\\': o.append(' ');i+=1
                o.append(' ');i+=1
            o.append('"');i+=1
        else:
            if c=='\n': line+=1
            o.append(c);i+=1
    return ''.join(o),cl
DEC=re.compile(r'\b(if|guard|for|while|repeat|case|catch)\b|&&|\|\||\?\?|\?(?=\s)')
FN=re.compile(r'\b(func\s+[A-Za-z_][\w]*|(?<![.\w])init[?!]?(?!\w)|var\s+body\s*:\s*some\s+View|subscript\b)')
def body_open(s,at,kind):
    # the brace that opens the body: the first one after the closing parenthesis of the parameter list, so a closure
    # default argument in the signature (`= { _ in nil }`) is not taken for the body; -1 when there is no body
    p=s.find('(',at); k=s.find('{',at); e=s.find(';',at)
    if not kind.startswith('var') and p!=-1 and (k==-1 or p<k) and (e==-1 or p<e):
        d=0;j=p
        while j<len(s):
            if s[j]=='(': d+=1
            elif s[j]==')':
                d-=1
                if d==0: break
            j+=1
        at=j
        k=s.find('{',at); e=s.find(';',at)
    if k==-1 or (e!=-1 and e<k): return -1
    # a declaration with no body (a protocol requirement) ends at its line end: the next brace is then another
    # declaration's, so a brace counts only when no line break ends the declaration before it
    j=at
    while True:
        nl=s.find('\n',j,k)
        if nl==-1: return k
        if not re.search(r'(->|\bwhere|,|\()\s*$',s[j:nl]) and not re.match(r'\s*(->|throws\b|rethrows\b|async\b|where\b)',s[nl+1:k+1]): return -1
        j=nl+1
res={'files':[],'funcs':[]}
for part,dirs in [('src',['Sources']),('tests',['Tests'])]:
    for f in files(dirs):
        src=open(f,encoding='utf-8',errors='replace').read()
        s,cl=strip(src); lines=src.split('\n'); slines=s.split('\n')
        code=sum(1 for l in slines if l.strip())
        rel=os.path.relpath(f,root)
        res['files'].append(dict(part=part,file=rel,debug=src.lstrip().startswith('#if DEBUG'),lines=len(lines),code=code,comment=len(cl)))
        if part!='src': continue
        pos=0
        for m in FN.finditer(s):
            if m.start()<pos: continue
            start=body_open(s,m.end(),m.group(1))
            if start<0: continue
            pos=start+1; d=0; j=start
            while j<len(s):
                if s[j]=='{': d+=1
                elif s[j]=='}':
                    d-=1
                    if d==0: break
                j+=1
            body=s[start:j+1]
            l0=s.count('\n',0,m.start())+1; l1=s.count('\n',0,j)+1
            cc=1+sum(1 for x in DEC.finditer(body) if not (x.group(0)=='case' and False))
            # nesting
            mx=0;dd=0
            for ch in body:
                if ch=='{': dd+=1;mx=max(mx,dd)
                elif ch=='}': dd-=1
            name=re.sub(r'\s+',' ',m.group(1))
            res['funcs'].append(dict(debug=src.lstrip().startswith('#if DEBUG'),file=rel,line=l0,name=name,len=l1-l0+1,cc=cc,nest=mx-1))
# duplication: 8 normalized code lines window, src only
W=8;idx=defaultdict(list);norm={}
for fr in res['files']:
    if fr['part']!='src': continue
    src=open(os.path.join(root,fr['file']),encoding='utf-8',errors='replace').read()
    s,_=strip(src)
    nl=[(i+1,re.sub(r'\s+',' ',l.strip())) for i,l in enumerate(s.split('\n'))]
    nl=[(i,l) for i,l in nl if l and l not in ('{','}','})',')','],',']','},','} else {','default:','break','return')]
    norm[fr['file']]=nl
    for k in range(len(nl)-W+1):
        h=hashlib.md5('\n'.join(l for _,l in nl[k:k+W]).encode()).hexdigest()
        idx[h].append((fr['file'],nl[k][0]))
dupl=set()
groups=[]
for h,locs in idx.items():
    if len(locs)>1:
        groups.append(locs)
        for f,l in locs: dupl.add((f,l))
# count duplicated lines: lines covered by any duplicated window
cov=set()
for f,nl in norm.items():
    for k in range(len(nl)-W+1):
        if (f,nl[k][0]) in dupl:
            for i,_ in nl[k:k+W]: cov.add((f,i))
res['dup_lines']=len(cov); res['dup_groups']=len(groups)
# merge groups into file pairs
pairs=defaultdict(int)
for locs in groups:
    fs=sorted(set(f for f,_ in locs))
    key=' | '.join(fs) if len(fs)>1 else fs[0]+' (within file)'
    pairs[key]+=1
res['dup_pairs']=sorted(pairs.items(),key=lambda x:-x[1])[:25]
json.dump(res,open(out,'w'))

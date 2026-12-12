# Kept as used for Mio's fishing frames, 2026-12-12 (the user: the hands' colours broke the stray-colour rule).
"""Mio's back fishing frames: dark specks (not part of the hair mass or the outline) and odd single pixels on the
jacket and obi take their neighbours' region colour (majority of the non-dark 8-neighbours, repeated)."""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage
for f in sys.argv[1:]:
    a=np.asarray(Image.open(f).convert('RGBA')).astype(int).copy()
    al=a[...,3]>0
    lum=a[...,:3].max(2)
    dark=al&(lum<50)
    lab,n=ndimage.label(dark,structure=np.ones((3,3)))
    sizes=ndimage.sum(dark,lab,range(1,n+1))
    outside=ndimage.binary_dilation(~al)
    bad=np.zeros_like(dark)
    for i in range(1,n+1):
        m=lab==i
        if sizes[i-1]<=12 and not (m&outside).any():
            ys,xs=np.nonzero(m)
            if 52<=ys.min() and ys.max()<=80: bad|=m
    # yellow-green single pixels (obi blended into the jacket)
    r,g,b=a[...,0],a[...,1],a[...,2]
    bad|=al&(g>150)&(r<g)&(b<90)
    tot=int(bad.sum())
    for _ in range(6):
        ys,xs=np.nonzero(bad)
        if not len(ys): break
        for y,x in zip(ys,xs):
            nb=[tuple(a[y+dy,x+dx,:3]) for dy in (-1,0,1) for dx in (-1,0,1) if (dy or dx) and not bad[y+dy,x+dx] and al[y+dy,x+dx] and lum[y+dy,x+dx]>=50]
            if len(nb)>=2:
                # the commonest neighbour by rounded colour
                key=lambda c:(c[0]//24,c[1]//24,c[2]//24)
                ks=[key(c) for c in nb]; k=max(set(ks),key=ks.count)
                a[y,x,:3]=[c for c in nb if key(c)==k][0]; bad[y,x]=False
    print(f,'fixed',tot,'left',int(bad.sum()))
    Image.fromarray(a.astype(np.uint8)).save(f)

# the obi's top edge carried on smoothly: a column whose top yellow row stands above both neighbours' gets the
# jacket's colour from just above down to the neighbours' line
for f in sys.argv[1:]:
    a=np.asarray(Image.open(f).convert('RGBA')).astype(int).copy()
    r,g,b=a[...,0],a[...,1],a[...,2]
    Y=(a[...,3]>0)&(r>180)&(g>120)&(b<60)
    Y[:60]=False; Y[80:]=False
    cols=[x for x in range(128 if a.shape[1]>100 else a.shape[1]) if x<a.shape[1] and Y[:,x].any()]
    top={x:int(np.nonzero(Y[:,x])[0].min()) for x in cols}
    n=0
    for x in cols:
        win=[top[c] for c in range(x-3,x+4) if c in top and c!=x]
        if len(win)<2: continue
        med=int(np.median(win))
        if top[x]<med:
            for y in range(top[x],med):
                a[y,x,:3]=a[top[x]-1,x,:3]; n+=1
    print(f,'obi top smoothed',n)
    Image.fromarray(a.astype(np.uint8)).save(f)

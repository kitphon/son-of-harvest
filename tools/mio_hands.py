# Kept as used for Mio's fishing frames, 2026-12-12 (the user: the hands' colours broke the stray-colour rule).
"""Mio's fishing hands: the fists one solid skin shape (navy holes closed, stray obi yellow and lone pixels
taken back to their neighbours' region). Front frames only; region = around the hands' skin."""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

def skin(a): r,g,b=a[...,0],a[...,1],a[...,2]; return (a[...,3]>0)&(r>200)&(r>b+40)&(g>120)&(g<200)
def yel(a): r,g,b=a[...,0],a[...,1],a[...,2]; return (a[...,3]>0)&(r>180)&(g>130)&(b<40)
def rod(a): r,g,b=a[...,0],a[...,1],a[...,2]; return (a[...,3]>0)&(r>150)&(r<200)&(g>110)&(g<160)&(b>50)&(b<100)
def navy(a): r,g,b=a[...,0],a[...,1],a[...,2]; return (a[...,3]>0)&(b>r+15)

for f in sys.argv[1:]:
    a=np.asarray(Image.open(f).convert('RGBA')).astype(int).copy()
    S=skin(a)
    lab,n=ndimage.label(S)
    # the hands: the skin component(s) lying in rows 64-80 (not the face above)
    hand=np.zeros_like(S)
    for i in range(1,n+1):
        ys,xs=np.nonzero(lab==i)
        if ys.min()>=60 and ys.max()<=84 and len(ys)>=3: hand|=lab==i
    ys,xs=np.nonzero(hand); y0,y1,x0,x1=ys.min()-2,ys.max()+3,xs.min()-2,xs.max()+3
    box=np.zeros_like(S); box[y0:y1,x0:x1]=True
    sk=tuple(int(v) for v in np.median(a[hand][:,:3],0))
    # 1 closing: navy / yellow pixels inside the hand's closed shape become skin
    clo=ndimage.binary_closing(hand,structure=np.ones((3,3)),iterations=1)
    clo=ndimage.binary_fill_holes(clo)
    # gaps between skin along a row (up to 6) or a column (up to 4) inside the hands
    for y in range(y0,y1):
        xs=[x for x in range(x0,x1) if hand[y,x]]
        for u,v in zip(xs,xs[1:]):
            if 1<v-u<=7: clo[y,u+1:v]=True
    for x in range(x0,x1):
        ys_=[y for y in range(y0,y1) if hand[y,x]]
        for u,v in zip(ys_,ys_[1:]):
            if 1<v-u<=5: clo[u+1:v,x]=True
    fill=clo&~hand&(navy(a)|yel(a))&box&~rod(a)
    for y,x in zip(*np.nonzero(fill)): a[y,x,:3]=sk
    # 2 yellow specks left in the box touching skin or rod: the jacket's navy beside them
    Y=yel(a)&box; lab2,n2=ndimage.label(Y)
    nv=a[navy(a)&box][:,:3]; nvc=tuple(int(v) for v in np.median(nv,0))
    for i in range(1,n2+1):
        m=lab2==i
        if m.sum()<=8:
            for y,x in zip(*np.nonzero(m)): a[y,x,:3]=nvc
    # 3 lone skin pixels (one or no skin 4-neighbour) in the box: their neighbours' colour
    S=skin(a)
    for y,x in zip(*np.nonzero(S&box)):
        nb=[(y+dy,x+dx) for dy,dx in ((1,0),(-1,0),(0,1),(0,-1))]
        if sum(S[p] for p in nb)<=1 and not any(rod(a)[p] for p in nb):
            others=[tuple(a[p][:3]) for p in nb if not S[p] and a[p][3]>0]
            if others: a[y,x,:3]=max(set(others),key=others.count)
    print(f,'filled',int(fill.sum()),'yellow specks',n2)
    Image.fromarray(a.astype(np.uint8)).save(f)

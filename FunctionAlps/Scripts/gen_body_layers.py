"""Turns the raw Z-Anatomy muscle renders into the layers the workout pages draw (2026-12-22).

  python3 Scripts/gen_body_layers.py <folder with the raw body_<side>_<key>.webp> <output folder>

Each muscle becomes a solid, outlined shape (holes filled, the render's fibre shading kept), in two tones: `body_<side>_<key>`
for a main muscle and `body_<side>_<key>_soft` for a helping one. The base loses its stray lines. Only the muscles that
can be seen from a side are written, in the order `BodyLayers` draws them (deep first).
The raw renders are the `body_*.webp` of commit 6dde560. Needs pillow, numpy and scipy.
"""
import os,sys
from multiprocessing import Pool
from PIL import Image, ImageFilter
import numpy as np
from scipy import ndimage as nd

src,out_dir=sys.argv[1:3]
ORDER={"front":"neck hip_flexors abductors adductors quads abs obliques chest side_delts front_delts biceps forearms tibialis".split(),
       "back":"neck abductors adductors lower_back upper_back lats traps triceps side_delts rear_delts forearms glutes hamstrings calves".split()}
def load(s,k): return Image.open(f"{src}/body_{s}_{k}.webp").convert("RGBA")
def clean(im):
    a=np.array(im.getchannel("A")); m=Image.fromarray(((a>40)*255).astype("uint8"))
    m=m.filter(ImageFilter.MinFilter(5)).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MaxFilter(9))
    im=im.copy(); im.putalpha(Image.fromarray(np.where(np.array(m)>0,a,0).astype("uint8"))); return im
T=lambda *c:[np.array(x,float) for x in c]
MAIN=T((182,76,28),(248,138,72),(255,206,164)); MAIN_LINE=np.array((148,58,20.))
SOFT=T((208,134,94),(248,190,152),(255,220,196)); SOFT_LINE=np.array((176,98,58.))
G=nd.gaussian_filter
def job(a):
    side,key=a; full=load(side,key); bx=full.getbbox(); W,H=full.size
    bx=(max(0,bx[0]-24),max(0,bx[1]-24),min(W,bx[2]+24),min(H,bx[3]+24))
    im=np.array(full.crop(bx)).astype(float); base=np.array(clean(load(side,"base")).crop(bx)).astype(float)
    a=im[...,3]/255; m=a>.12
    m=nd.binary_closing(np.pad(m,12),iterations=6)[12:-12,12:-12]
    lab,n=nd.label(~m); sz=nd.sum(~m,lab,range(1,n+1)); kill=[i for i,s in enumerate(sz,1) if s<1500]
    m|=np.isin(lab,kill); m=nd.binary_opening(m,iterations=1)
    m=G(m.astype(float),1.6)>.5                                   # smooth, clean contour
    lum=im[...,:3]@[.3,.59,.11]; bl=base[...,:3]@[.3,.59,.11]
    def norm(l):
        w=np.maximum(G(m.astype(float),12),1e-3); mu=G(np.where(m,l,0.),12)/w
        return np.clip((l-mu)/28,-1,1)
    d=norm(np.where(a>.12,lum,bl))*.3+norm(bl)*.7
    dist=nd.distance_transform_edt(m); dome=np.sqrt(np.clip(G(dist,2)/24,0,1))
    t=np.clip(.16+.44*dome+.34*d,0,1)[...,None]
    line=np.clip(1-(dist-1.2)/1.8,0,1)[...,None]*.85              # the muscle's own outline
    for suf,(LO,MID,HI),LN in(("",MAIN,MAIN_LINE),("_soft",SOFT,SOFT_LINE)):
        col=np.where(t<.5,LO+(MID-LO)*(t*2),MID+(HI-MID)*(t*2-1)); col=col*(1-line)+LN*line
        out=Image.new("RGBA",(W,H),tuple(int(v) for v in MID)+(0,))
        out.paste(Image.fromarray(np.dstack([col,G(m.astype(float),.7)*250]).round().clip(0,255).astype("uint8"),"RGBA"),bx[:2])
        out.save(f"{out_dir}/body_{side}_{key}{suf}.webp",quality=86,method=4)

if __name__=="__main__":
    os.makedirs(out_dir,exist_ok=True)
    for s in ORDER: clean(load(s,"base")).save(f"{out_dir}/body_{s}_base.webp",quality=88,method=4)
    with Pool(4) as p: p.map(job,[(s,k) for s in ORDER for k in ORDER[s]])

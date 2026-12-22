"""Moments V5: deterministic CPU non-photorealistic rendering prototype.
Requires numpy, scipy, opencv-python, scikit-image, Pillow.
Run: python art_redraw_prototype_v5.py --out ./v5
Optional: --input cutout.png (RGBA, alpha used as mask), repeatable.
No model, no remote service. Demo masks are manually specified in V3 for comparison.
"""
import argparse, time
from pathlib import Path
import cv2 as cv
import numpy as np
from scipy.ndimage import gaussian_filter, distance_transform_edt, gaussian_filter1d
from skimage import data
from skimage.morphology import skeletonize
from PIL import Image, ImageDraw, ImageFont
S=448
BG=np.array([250,247,239],np.float32)
PAPER=np.array([249,246,236],np.float32)
MODES=['simple','ink','pencil','water','crayon']
NAMES=['Minimal line','Hand-drawn ink','Colored pencil','Watercolor','Wax crayon']

def prep(im,mask):
    x,y,w,h=cv.boundingRect((mask>0).astype(np.uint8)); pad=5
    x0=max(0,x-pad);y0=max(0,y-pad);x1=min(im.shape[1],x+w+pad);y1=min(im.shape[0],y+h+pad)
    im=im[y0:y1,x0:x1];mask=mask[y0:y1,x0:x1]
    scale=(S-42)/max(im.shape[:2]); size=(max(1,round(im.shape[1]*scale)),max(1,round(im.shape[0]*scale)))
    out=np.broadcast_to(BG.astype(np.uint8),(S,S,3)).copy();a=np.zeros((S,S),np.uint8)
    x=(S-size[0])//2;y=(S-size[1])//2
    out[y:y+size[1],x:x+size[0]]=cv.resize(im,size,interpolation=cv.INTER_AREA if scale<1 else cv.INTER_CUBIC)
    a[y:y+size[1],x:x+size[0]]=cv.resize(mask,size,interpolation=cv.INTER_LINEAR)
    return out,a

def demo():
    cases=[('Coffee',data.coffee(),[(177,69),(197,45),(244,25),(302,18),(351,28),(384,44),(400,67),(418,68),(425,83),(420,110),(438,139),(463,187),(478,230),(476,272),(457,311),(417,344),(365,372),(315,388),(252,389),(189,376),(140,352),(106,316),(85,273),(75,226),(82,181),(101,142),(134,112),(171,88)]),('Cat',data.chelsea(),[(20,299),(20,223),(40,156),(68,102),(101,57),(124,28),(141,45),(177,67),(206,73),(252,63),(295,32),(315,15),(332,70),(346,115),(370,144),(390,174),(411,211),(440,245),(450,298)])]
    for name,im,p in cases:
        m=np.zeros(im.shape[:2],np.uint8);cv.fillPoly(m,[np.asarray(p,np.int32)],255);yield name,*prep(im,m)

def field(n, sigma):
    x=gaussian_filter(n,sigma);return x/max(x.std(),1e-5)

def analyze(im,alpha,k=10):
    valid=alpha>127
    if not valid.any():raise ValueError('Empty alpha mask')
    idx=distance_transform_edt(~valid,return_distances=False,return_indices=True)
    filled=im[idx[0],idx[1]]
    # Reduce photographic microtexture while keeping the main shapes.
    low=cv.resize(filled,(224,224),interpolation=cv.INTER_AREA)
    low=cv.pyrMeanShiftFiltering(low,14,29,maxLevel=1)
    low=cv.bilateralFilter(low,9,30,9)
    smooth=cv.resize(low,(S,S),interpolation=cv.INTER_CUBIC)
    lab=cv.cvtColor(smooth,cv.COLOR_RGB2LAB).astype(np.float32)
    # Cluster in perceptual color space, slightly de-emphasizing brightness.
    features=lab.copy();features[:,:,0]*=.82
    pts=features[valid][::3];k=min(k,len(pts));cv.setRNGSeed(73)
    _,_,cent=cv.kmeans(pts,k,None,(cv.TERM_CRITERIA_EPS+cv.TERM_CRITERIA_MAX_ITER,30,.15),3,cv.KMEANS_PP_CENTERS)
    dist=((features[:,:,None,:]-cent[None,None,:,:])**2).sum(3)
    labels=dist.argmin(2).astype(np.uint8); labels=cv.medianBlur(labels,9); labels[~valid]=255
    for i in range(k):
        count,cc,stats,_=cv.connectedComponentsWithStats((labels==i).astype(np.uint8))
        for j in range(1,count):
            if stats[j,cv.CC_STAT_AREA]>=180:continue
            region=cc==j;ring=(cv.dilate(region.astype(np.uint8),np.ones((7,7),np.uint8))>0)&~region&valid
            other=labels[ring];other=other[other!=i]
            if len(other):labels[region]=np.bincount(other,minlength=k).argmax()
    # Actual source hue rather than a blanket brown paper tint.
    palette=[]
    for i in range(k):
        v=filled[(labels==i)&valid]
        if len(v):palette.append(np.median(v,axis=0))
        else:
            c=cent[i].copy();c[0]/=.82;palette.append(cv.cvtColor(np.uint8(np.clip(c,0,255))[None,None,:],cv.COLOR_LAB2RGB)[0,0])
    pal=np.asarray(palette,np.float32)
    base=pal[np.minimum(labels,k-1)]
    gray=cv.cvtColor(cv.bilateralFilter(filled,11,36,9),cv.COLOR_RGB2GRAY).astype(np.float32)/255
    gray=gaussian_filter(gray,2.0)
    gx=cv.Sobel(gray,cv.CV_32F,1,0,ksize=3);gy=cv.Sobel(gray,cv.CV_32F,0,1,ksize=3)
    # A smoothed structure-tensor tangent field (not a full FDoG implementation).
    jxx=gaussian_filter(gx*gx,5);jyy=gaussian_filter(gy*gy,5);jxy=gaussian_filter(gx*gy,5)
    ang=.5*np.arctan2(2*jxy,jxx-jyy)+np.pi/2
    coher=np.sqrt((jxx-jyy)**2+4*jxy*jxy)/(jxx+jyy+1e-5)
    return valid,labels,pal,base,smooth,ang,coher

def trace_graph(skel):
    """Trace each undirected skeleton edge once, with no double contour outlines."""
    points=set(map(tuple,np.argwhere(skel)))
    offsets=[(-1,-1),(-1,0),(-1,1),(0,-1),(0,1),(1,-1),(1,0),(1,1)]
    adj={}
    for y,x in points:
        adj[(y,x)]=sorted((y+dy,x+dx) for dy,dx in offsets if (y+dy,x+dx) in points and not (dy and dx and ((y+dy,x) in points or (y,x+dx) in points)))
    used=set();paths=[]
    def edge(a,b):return (a,b) if a<b else (b,a)
    def walk(a,b):
        seq=[a,b];used.add(edge(a,b))
        while len(adj[b])==2:
            c=next(q for q in adj[b] if q!=a)
            if edge(b,c) in used:break
            seq.append(c);used.add(edge(b,c));a,b=b,c
            if b==seq[0]:break
        return np.asarray(seq,np.float32)[:,::-1]
    for a in sorted(points):
        if len(adj[a])!=2:
            for b in adj[a]:
                if edge(a,b) not in used:paths.append(walk(a,b))
    for a in sorted(points):
        for b in adj[a]:
            if edge(a,b) not in used:paths.append(walk(a,b))
    return paths

def resample(p,closed=False,step=1.5):
    if closed:p=np.vstack([p,p[0]])
    d=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]
    keep=np.r_[True,np.diff(d)>1e-6];p=p[keep];d=d[keep]
    if len(d)<2 or d[-1]<2:return p
    t=np.linspace(0,d[-1],max(3,int(d[-1]/step)+1))
    q=np.stack([np.interp(t,d,p[:,0]),np.interp(t,d,p[:,1])],1)
    q=gaussian_filter1d(q,1.25,axis=0,mode='nearest')
    if closed:q[-1]=q[0]
    return q

def line_paths(alpha,smooth,im):
    m=(alpha>127).astype(np.uint8)*255
    inside=cv.erode(m,np.ones((13,13),np.uint8))>0
    idx=distance_transform_edt(m==0,return_distances=False,return_indices=True)
    gray=cv.cvtColor(im[idx[0],idx[1]],cv.COLOR_RGB2GRAY)
    fine=cv.GaussianBlur(cv.bilateralFilter(gray,9,32,7),(0,0),1.7)
    broad=cv.GaussianBlur(fine,(0,0),3.0)
    e1=cv.Canny(fine,35,82)>0; e2=cv.Canny(broad,24,56)>0
    e=(e1 & (cv.dilate(e2.astype(np.uint8),np.ones((9,9),np.uint8))>0)) & inside
    e |= e2 & inside
    # Chromatic transitions can carry structure even at similar luminance.
    lab=cv.cvtColor(cv.GaussianBlur(im[idx[0],idx[1]],(0,0),2.0),cv.COLOR_RGB2LAB)
    chroma=(cv.Canny(lab[:,:,1],24,56)>0)|(cv.Canny(lab[:,:,2],24,56)>0)
    chroma &= inside
    e |= chroma & (cv.dilate(e1.astype(np.uint8),np.ones((13,13),np.uint8))>0)
    e=cv.morphologyEx(e.astype(np.uint8),cv.MORPH_CLOSE,np.ones((3,3),np.uint8))>0
    gradient=cv.magnitude(cv.Sobel(fine,cv.CV_32F,1,0),cv.Sobel(fine,cv.CV_32F,0,1))
    candidates=[]
    for p in trace_graph(skeletonize(e)):
        length=np.linalg.norm(np.diff(p,axis=0),axis=1).sum()
        if length<19:continue
        xy=p.astype(int); strength=np.percentile(gradient[xy[:,1],xy[:,0]],65)
        q=cv.approxPolyDP(p[:,None,:],2.1,False)[:,0,:]
        if len(q)>1:
            score=(min(length,180)**.60)*(strength+8)**.90
            candidates.append((score,length,resample(q),False))
    candidates.sort(key=lambda v:-v[0])
    budget=1.65*np.sqrt(float(np.count_nonzero(m))) * 2.8
    paths=[]; used=0
    for score,length,q,outer in candidates:
        if used>budget or len(paths)>=19:break
        paths.append((q,outer));used+=length
    # Recover a few coherent boundaries from the flattened color abstraction.
    # This can preserve a handle or a muzzle that is weak at the coarse scale.
    flat=cv.GaussianBlur(cv.cvtColor(smooth,cv.COLOR_RGB2GRAY),(5,5),.8)
    secondary=(cv.Canny(flat,29,70)>0)&inside
    occupied=np.zeros((S,S),np.uint8)
    for q,_ in paths:cv.polylines(occupied,[np.rint(q).astype(np.int32)],False,255,12)
    extras=[]
    for p in trace_graph(skeletonize(secondary)):
        length=np.linalg.norm(np.diff(p,axis=0),axis=1).sum()
        if length<27:continue
        xy=p.astype(int); novelty=np.mean(occupied[xy[:,1],xy[:,0]]==0)
        if novelty<.78:continue
        q=cv.approxPolyDP(p[:,None,:],2.4,False)[:,0,:]
        if len(q)>1:extras.append((length*novelty,resample(q)))
    extras.sort(key=lambda z:-z[0])
    paths.extend((q,False) for _,q in extras[:3])
    # Preserve compact dark landmarks (e.g. pupils), not all photographic shadows.
    local=cv.GaussianBlur(fine.astype(np.float32),(0,0),11)
    dark=((fine.astype(np.float32)<local-24)&(fine<92)&inside).astype(np.uint8)
    dark=cv.morphologyEx(dark,cv.MORPH_OPEN,np.ones((3,3),np.uint8))
    marks=[]
    cs,_=cv.findContours(dark,cv.RETR_EXTERNAL,cv.CHAIN_APPROX_SIMPLE)
    for c in cs:
        area=cv.contourArea(c); perimeter=cv.arcLength(c,True)
        if 34<area<750 and perimeter>0 and 4*np.pi*area/perimeter**2>.40:
            marks.append(c)
    cs,_=cv.findContours(m,cv.RETR_EXTERNAL,cv.CHAIN_APPROX_SIMPLE)
    for c in cs:
        if cv.contourArea(c)<20:continue
        q=cv.approxPolyDP(c,2.6,True)[:,0,:].astype(np.float32)
        if len(q)>2:paths.append((resample(q,True),True))
    return paths,marks

def draw_lines(paths,marks,alpha):
    rr=np.random.default_rng(711);ss=3;layer=np.zeros((S*ss,S*ss),np.uint8)
    for p,outer in paths:
        if len(p)<3:continue
        tangent=np.gradient(p,axis=0);normal=np.stack([-tangent[:,1],tangent[:,0]],1);normal/=np.maximum(np.linalg.norm(normal,axis=1,keepdims=True),1e-4)
        wobble=gaussian_filter1d(rr.normal(0,1,len(p)),3.0)*.70
        if outer:
            p=gaussian_filter1d(p,2.2,axis=0,mode="nearest")
            center=np.mean(p,axis=0); inward=center-p; inward/=np.maximum(np.linalg.norm(inward,axis=1,keepdims=True),1e-4)
            p=p+inward*1.65
        p=p+normal*wobble[:,None]
        width=2.65; q=np.rint(p*ss).astype(np.int32)
        breaks=[]
        if len(p)>45:
            for z in range(20,len(p)-20,45):
                if rr.random()<.20:breaks.append(z)
        start=0
        for end in breaks+[len(q)]:
            part=q[start:end]
            if len(part)>1:
                cv.polylines(layer,[part],False,250,round(width*ss),cv.LINE_AA)
                for a in [part[0],part[-1]]:cv.circle(layer,tuple(a),round(width*ss/2),250,-1,cv.LINE_AA)
            start=end+2
    for c in marks:
        cv.fillPoly(layer,[c*ss],235,cv.LINE_AA)
    return cv.resize(layer,(S,S),interpolation=cv.INTER_AREA).astype(np.float32)/255

def stylized_palette(base,mode):
    # Keep hue and chroma; tame harsh highlights/shadows with a bounded value curve.
    hsv=cv.cvtColor(np.uint8(np.clip(base,0,255)),cv.COLOR_RGB2HSV).astype(np.float32)
    if mode=='ink':
        v=hsv[:,:,2];hsv[:,:,2]=np.clip(43+v*.78+np.maximum(0,110-v)*.36,0,255)
        hsv[:,:,1]=np.clip(hsv[:,:,1]*.98,0,255)
    elif mode=='water':
        hsv[:,:,2]=np.clip(hsv[:,:,2]*.94+10,0,255);hsv[:,:,1]=np.clip(hsv[:,:,1]*1.05,0,255)
    elif mode=='pencil':
        hsv[:,:,2]=np.clip(hsv[:,:,2]*.92+5,0,255);hsv[:,:,1]=np.clip(hsv[:,:,1]*1.10,0,255)
    else:
        hsv[:,:,2]=np.clip(hsv[:,:,2]*.96+3,0,255);hsv[:,:,1]=np.clip(hsv[:,:,1]*1.08,0,255)
    return cv.cvtColor(hsv.astype(np.uint8),cv.COLOR_HSV2RGB).astype(np.float32)

def soft_regions(labels,colors,valid,sigma):
    accum=np.zeros((S,S,3),np.float32);weight=np.zeros((S,S),np.float32)
    for i,c in enumerate(colors):
        r=gaussian_filter((labels==i).astype(np.float32),sigma)
        weight+=r;accum+=r[:,:,None]*c
    return np.where(weight[:,:,None]>1e-5,accum/np.maximum(weight[:,:,None],1e-5),PAPER)

def flow_strokes(labels,pal,ang,coher,valid,mode,fine,coarse):
    rr=np.random.default_rng(92 if mode=='pencil' else 93);canvas=np.broadcast_to(PAPER,(S,S,3)).copy()
    wax=mode=='crayon'; step=3.1 if wax else 2.6
    # A fairly rich base pigment, then two real stroke layers on top.
    colors=stylized_palette(pal[None,:,:],mode)[0]
    for i,col in enumerate(colors):
        region=(labels==i)&valid
        if not region.any():continue
        dist=cv.distanceTransform(region.astype(np.uint8),cv.DIST_L2,3)
        base_coverage=(.38 if wax else .24) + .018*coarse
        a=np.clip(base_coverage,0,1)*region;canvas=canvas*(1-a[:,:,None])+col*a[:,:,None]
        ys,xs=np.where(dist>.6);n=len(xs)
        if n==0:continue
        for passno in range(2):
            stroke=np.zeros((S,S),np.uint8)
            count=max(1,int(n/(48 if wax else 46)*(1 if passno==0 else .54)))
            for j in rr.integers(0,n,size=count):
                x,y=float(xs[j]),float(ys[j]);start=(x,y);p=[start]
                length=rr.uniform(19,44) if wax else rr.uniform(27,58)
                default=-.75+(i%3)*.20+(passno*.43)
                # Follow the local tangent where coherent, otherwise use a stable hatch direction.
                a0=ang[int(y),int(x)] if coher[int(y),int(x)]>.3 else default
                v=np.array([np.cos(a0),np.sin(a0)])
                for sign in (-1,1):
                    q=np.array(start);prev=v*sign;half=[]
                    for _ in range(max(2,int(length/step/2))):
                        xi,yi=np.clip(q.astype(int),0,S-1)
                        direction=ang[yi,xi] if coher[yi,xi]>.32 else default
                        vv=np.array([np.cos(direction),np.sin(direction)])
                        if np.dot(vv,prev)<0:vv=-vv
                        vv=.65*prev+.35*vv;vv/=max(np.linalg.norm(vv),1e-5)
                        q=q+vv*step;xx,yy=np.rint(q).astype(int)
                        if not (0<=xx<S and 0<=yy<S and region[yy,xx]):break
                        half.append(q.copy());prev=vv
                    if sign==-1:p=list(reversed(half))+p
                    else:p+=half
                if len(p)<2:continue
                path=np.rint(np.array(p)*4).astype(np.int32)
                width=int(rr.choice([3,4,5])) if wax else 1
                cv.polylines(stroke,[path],False,int(rr.uniform(150,250)),width,cv.LINE_AA,shift=2)
            tooth=np.clip((.92 if wax else .96)+fine*(.075 if wax else .035),.65,1)
            a=stroke.astype(np.float32)/255*region*tooth*(.98 if wax else .94)
            pigment=col*(.89 if passno==1 else 1.)
            canvas=canvas*(1-a[:,:,None])+pigment*a[:,:,None]
    return canvas

def render_all(im,alpha):
    valid,labels,pal,base,smooth,ang,coher=analyze(im,alpha)
    rr=np.random.default_rng(321);n=rr.normal(0,1,(S,S)).astype(np.float32);fine=field(n,.45);coarse=field(n,16);paper=PAPER+fine[:,:,None]*1.2
    paths,marks=line_paths(alpha,smooth,im);line=draw_lines(paths,marks,alpha)
    # Identical pen geometry in both; color is a separate layer.
    ink=np.array([42,29,24],np.float32);pen=(line*np.clip(.99+fine*.012,.94,1))[:,:,None]
    simple=paper*(1-pen)+ink*pen
    solid=soft_regions(labels,stylized_palette(pal[None,:,:],'ink')[0],valid,.65)
    fill=.99+coarse*.004+fine*.002
    illustration=paper+(solid-paper)*np.clip(fill[:,:,None],0,1)
    illustration=illustration*(1-pen)+ink*pen
    pencil=flow_strokes(labels,pal,ang,coher,valid,'pencil',fine,coarse)
    crayon=flow_strokes(labels,pal,ang,coher,valid,'crayon',fine,coarse)
    # Wet-in-wet blending, medium-scale pigment wash, gentle pigment-colored edge accumulation.
    colors=stylized_palette(pal[None,:,:],'water')[0]
    wet=soft_regions(labels,colors,valid,.7)
    # Controlled local detail from an edge-preserving abstraction, not raw photo.
    near=distance_transform_edt(~valid,return_distances=False,return_indices=True)
    full=im[near[0],near[1]]
    detail=cv.bilateralFilter(full,11,28,7).astype(np.float32)
    detail=cv.GaussianBlur(detail,(0,0),.75)
    wet=.64*wet+.36*stylized_palette(detail,'water')
    deposit=np.zeros((S,S),np.float32)
    for i in range(len(pal)):
        reg=(labels==i);d=cv.distanceTransform(reg.astype(np.uint8),cv.DIST_L2,3)
        deposit[reg]=np.exp(-d[reg]/3.8)*.14
    deposit=gaussian_filter(deposit,.9)
    wash=np.clip(.86+.036*coarse+.014*fine+deposit,.72,1)
    water=paper+(wet-paper)*wash[:,:,None]
    results=[simple,illustration,pencil,water,crayon]
    # Source alpha immutable; stylize only the output edge band.
    dist=cv.distanceTransform(valid.astype(np.uint8),cv.DIST_L2,5)
    edge_noise=field(rr.normal(0,1,(S,S)).astype(np.float32),3.0)
    rendered=[]
    for mode,x in zip(MODES,results):
        if mode in ('simple','ink'):
            edge=np.clip((dist+.55*edge_noise+.45)/1.6,0,1)
        else:
            edge=np.clip((dist+.75*edge_noise+.35)/(2.7 if mode=='water' else 2.2),0,1)
        edge=np.where(dist>=5,1,edge)
        a=np.rint(alpha.astype(np.float32)*edge).astype(np.uint8)
        rendered.append(np.dstack([np.uint8(np.clip(x,0,255)),a]))
    return rendered,line

def composite(rgba):
    a=rgba[:,:,3:4].astype(np.float32)/255
    return Image.fromarray(np.uint8(np.clip(rgba[:,:,:3]*a+BG*(1-a),0,255)))

def main():
    parser=argparse.ArgumentParser();parser.add_argument('--out',type=Path,default=Path('v5'));parser.add_argument('--input',action='append',type=Path);args=parser.parse_args();args.out.mkdir(parents=True,exist_ok=True)
    if args.input:
        samples=[]
        for path in args.input:
            image=np.asarray(Image.open(path).convert('RGBA'));samples.append((path.stem,*prep(image[:,:,:3],image[:,:,3])))
    else:samples=list(demo())
    font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',19);title=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',27)
    sheets={}
    for key,indices in [('all',range(6)),('line-and-ink',[0,1,2]),('pigments',[0,3,4,5])]:
        sheet=Image.new('RGB',(len(indices)*S,len(samples)*(S+44)+70),tuple(BG.astype(int)));d=ImageDraw.Draw(sheet);d.text((20,18),'Moments / V5 · '+{'all':'Five drawing media','line-and-ink':'One linework, two finishes','pigments':'Pigment only · no black outline'}[key],fill=(66,48,36),font=title);sheets[key]=(sheet,d,list(indices))
    for row,(name,im,a) in enumerate(samples):
        t=time.perf_counter();outputs,line=render_all(im,a);repeat,_=render_all(im,a)
        for output,again in zip(outputs,repeat):assert np.all(output[:,:,3]<=a) and np.array_equal(output,again)
        core=cv.distanceTransform((a>127).astype(np.uint8),cv.DIST_L2,5)>=5
        assert all(np.array_equal(output[:,:,3][core],a[core]) for output in outputs)
        assert len({x.tobytes() for x in outputs})==5
        source=np.dstack([im,a]);imgs=[source]+outputs
        for mode,output in zip(MODES,outputs):Image.fromarray(output).save(args.out/f'{name.lower()}-{mode}.png')
        for sheet,d,indices in sheets.values():
            y=68+row*(S+44)
            for col,j in enumerate(indices):
                sheet.paste(composite(imgs[j]),(col*S,y));d.text((col*S+16,y+S+6),name+' · '+(['Source']+NAMES)[j],font=font,fill=(66,48,36))
        print(f'{name}: five outputs + repeat verification {time.perf_counter()-t:.2f}s; source alpha retained, interior exact, edge-only changes, deterministic, distinct')
    for key,(sheet,d,indices) in sheets.items():sheet.save(args.out/f'v5-{key}.png')
if __name__=='__main__':main()

"""Straight colored-pencil hatching prototype. Requires adjacent V5 module."""
import argparse
from pathlib import Path
import numpy as np
import cv2 as cv
from PIL import Image, ImageDraw, ImageFont
import art_redraw_prototype_v5 as v5
S=v5.S

def axis_for_region(mask,ang,coher):
    y,x=np.where(mask); xy=np.stack([x,y],1).astype(float)
    if len(x)<4:return -.85
    eig,vec=np.linalg.eigh(np.cov(xy.T))
    if eig[-1]>2.8*max(eig[0],1):return np.arctan2(vec[1,-1],vec[0,-1])
    weights=coher[mask]**2;z=np.sum(weights*np.exp(2j*ang[mask]))/max(weights.sum(),1e-6)
    return np.angle(z)/2 if abs(z)>.45 else -.85

def hatch(region,theta,spacing,width,rr,opacity,length_range):
    scale=3;out=np.zeros((S*scale,S*scale),np.uint8)
    y,x=np.where(region)
    if not len(x):return out[::scale,::scale].astype(np.float32)
    v=np.array([np.cos(theta),np.sin(theta)]);n=np.array([-v[1],v[0]])
    xy=np.stack([x,y],1);u=xy@v;w=xy@n
    for offset in np.arange(w.min()-2,w.max()+2,spacing):
        offset+=rr.uniform(-.25,.25)*spacing;t=u.min()-rr.uniform(0,40)
        while t<u.max()+2:
            length=rr.uniform(*length_range);gap=rr.uniform(.6,4.2)
            center=v*(t+length/2)+n*offset;a=theta+rr.uniform(-.035,.035);d=np.array([np.cos(a),np.sin(a)])
            p=np.rint((center-d*length/2)*scale).astype(int);q=np.rint((center+d*length/2)*scale).astype(int)
            check=np.clip(np.linspace(p/scale,q/scale,5).round().astype(int),0,S-1)
            if region[check[:,1],check[:,0]].any():cv.line(out,tuple(p),tuple(q),int(rr.uniform(*opacity)),max(1,round(scale*width*rr.uniform(.91,1.09))),cv.LINE_AA)
            t+=length+gap
    return cv.resize(out,(S,S),interpolation=cv.INTER_AREA).astype(np.float32)/255

def render(im,alpha,variant='reference'):
    valid,labels,pal,base,smooth,ang,coher=v5.analyze(im,alpha,k=12)
    rr=np.random.default_rng(563);noise=rr.normal(0,1,(S,S)).astype(np.float32)
    fine=v5.field(noise,.48);canvas=v5.PAPER+fine[:,:,None]*1.;colors=v5.stylized_palette(pal[None,:,:],'pencil')[0]
    ref=variant=='reference'
    for i,col in enumerate(colors):
        region=(labels==i)&valid
        if not region.any():continue
        n,cc,stats,_=cv.connectedComponentsWithStats(region.astype(np.uint8))
        for j in range(1,n):
            reg=cc==j;area=stats[j,cv.CC_STAT_AREA]
            if area<3:continue
            theta=axis_for_region(reg,ang,coher)
            coverage=(.30 if ref else .19) if area>150 else .49
            tooth=np.clip(.91+fine*.075,.63,1)
            a=reg*coverage*tooth;canvas=canvas*(1-a[:,:,None])+col*a[:,:,None]
            stroke=hatch(reg,theta,2.65 if ref else 3.15,1.65 if ref else 1.2,rr,(175,247),(22,61))
            a=stroke*reg*tooth;canvas=canvas*(1-a[:,:,None])+(col*.94)*a[:,:,None]
            stroke=hatch(reg,theta+(.10 if ref else .16),4.8 if ref else 6.,1.35 if ref else .95,rr,(130,220),(18,49))
            a=stroke*reg*tooth*(.88 if ref else .72);canvas=canvas*(1-a[:,:,None])+(col*.89)*a[:,:,None]
    dist=cv.distanceTransform(valid.astype(np.uint8),cv.DIST_L2,5);edge_noise=v5.field(rr.normal(0,1,(S,S)).astype(np.float32),3.)
    edge=np.where(dist>=5,1,np.clip((dist+.75*edge_noise+.35)/2.2,0,1));a=np.rint(alpha.astype(np.float32)*edge).astype(np.uint8)
    return np.dstack([np.uint8(np.clip(canvas,0,255)),a])

def main():
    p=argparse.ArgumentParser();p.add_argument('--out',type=Path,default=Path('pencil-v6'));p.add_argument('--input',action='append',type=Path);args=p.parse_args();args.out.mkdir(parents=True,exist_ok=True)
    samples=list(v5.demo()) if not args.input else [(x.stem,*v5.prep(np.array(Image.open(x).convert('RGBA'))[:,:,:3],np.array(Image.open(x).convert('RGBA'))[:,:,3])) for x in args.input]
    sheet=Image.new('RGB',(4*S,len(samples)*(S+40)+65),tuple(v5.BG.astype(int)));d=ImageDraw.Draw(sheet)
    font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',19);title=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',26)
    d.text((18,16),'Moments / Colored pencil - straight hatching study',font=title,fill=(66,48,36))
    for row,(name,im,alpha) in enumerate(samples):
        oldpath=Path(__file__).parent/'moments-art-v5'/f'{name.lower()}-pencil.png'
        old=np.asarray(Image.open(oldpath)) if not args.input and oldpath.exists() else v5.render_all(im,alpha)[0][2]
        fine=render(im,alpha,'fine');ref=render(im,alpha,'reference')
        for variant,img in [('fine',fine),('reference',ref)]:
            assert np.array_equal(img,render(im,alpha,variant));assert np.all(img[:,:,3]<=alpha)
            core=cv.distanceTransform((alpha>127).astype(np.uint8),cv.DIST_L2,5)>=5;assert np.array_equal(img[:,:,3][core],alpha[core]);Image.fromarray(img).save(args.out/f'{name.lower()}-{variant}.png')
        for col,(label,img) in enumerate(zip(['Source','V5 curved strokes','V6 A - fine straight','V6 B - colored pencil'],[np.dstack([im,alpha]),old,fine,ref])):
            y=65+row*(S+40);sheet.paste(v5.composite(img),(col*S,y));d.text((col*S+12,y+S+5),name+' / '+label,font=font,fill=(66,48,36))
        print(name,'repeat, alpha, edge-only checks passed',flush=True)
    sheet.save(args.out/'pencil-comparison.png')
if __name__=='__main__':main()

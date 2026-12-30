"""Natural straight colored-pencil marks. Uses V5 image analysis and demo input."""
from pathlib import Path
import numpy as np, cv2 as cv
from PIL import Image,ImageDraw,ImageFont
from scipy.ndimage import gaussian_filter
import art_redraw_prototype_v5 as v5
from art_pencil_v6 import axis_for_region
S=v5.S

def render(im,alpha):
    valid,labels,pal,base,smooth,ang,coher=v5.analyze(im,alpha,k=14)
    rng=np.random.default_rng(981);noise=rng.normal(0,1,(S,S)).astype(np.float32)
    grain=v5.field(noise,.48);paper=v5.PAPER+grain[:,:,None]*1.05
    from scipy.ndimage import distance_transform_edt
    idx=distance_transform_edt(~valid,return_distances=False,return_indices=True)
    ext=im[idx[0],idx[1]]
    detail=cv.bilateralFilter(ext,9,25,6).astype(np.float32)
    detail=cv.GaussianBlur(detail,(0,0),1.0)
    # Flat pigment regions dominate, with a limited local color contribution for eyes and rims.
    pigment=v5.stylized_palette(.62*base+.38*detail,'pencil')
    canvas=paper.copy();tooth=np.clip(.88+.105*grain,.52,1)
    for i in range(len(pal)):
        region=(labels==i)&valid
        count,cc,stats,_=cv.connectedComponentsWithStats(region.astype(np.uint8))
        for j in range(1,count):
            reg=cc==j;y,x=np.where(reg);n=len(x)
            if n<3:continue
            theta=axis_for_region(reg,ang,coher)
            # Keep a family of nearby stroke angles except for strongly elongated shapes.
            default=-.82; delta=(theta-default+np.pi/2)%np.pi-np.pi/2
            if n>250:theta=default+np.clip(delta,-.80,.80)
            # Faint pigment underdrawing, with variation at the scale of paper tooth.
            a=reg*np.clip(.38+.04*grain,.25,.46)
            canvas=canvas*(1-a[:,:,None])+pigment*a[:,:,None]
            for p in range(2):
                scale=3;layer=np.zeros((S*scale,S*scale),np.uint8)
                # Irregular starts and lengths, not uniformly tiled bands. Every mark is straight.
                ns=max(1,int(n/(27 if p==0 else 64)))
                for k in rng.integers(0,n,size=ns):
                    cx,cy=x[k],y[k];a0=theta+rng.normal(0,.075 if p==0 else .14)+(.12 if p else 0)
                    length=rng.uniform(15,45) if p==0 else rng.uniform(10,32)
                    v=np.array([np.cos(a0),np.sin(a0)])*length/2
                    start=np.rint((np.array([cx,cy])-v)*scale).astype(int);end=np.rint((np.array([cx,cy])+v)*scale).astype(int)
                    cv.line(layer,tuple(start),tuple(end),int(rng.uniform(160,249)),int(rng.choice([4,5,6] if p==0 else [3,4])),cv.LINE_AA)
                stroke=cv.resize(layer,(S,S),interpolation=cv.INTER_AREA).astype(np.float32)/255
                a=stroke*reg*tooth*(.97 if p==0 else .85)
                canvas=canvas*(1-a[:,:,None])+pigment*(.96 if p==0 else .88)*a[:,:,None]
    # Local same-hue pencil accent around very strong detail, never a black contour layer.
    g=cv.cvtColor(detail.astype(np.uint8),cv.COLOR_RGB2GRAY);finegray=cv.GaussianBlur(g.astype(np.float32),(0,0),1.)
    local=cv.GaussianBlur(finegray,(0,0),5.)
    accent=np.clip((local-finegray-12)/65,0,.45)*valid*tooth
    canvas=canvas*(1-accent[:,:,None])+detail*.90*accent[:,:,None]
    dist=cv.distanceTransform(valid.astype(np.uint8),cv.DIST_L2,5);edge_noise=v5.field(rng.normal(0,1,(S,S)).astype(np.float32),3.)
    edge=np.where(dist>=5,1,np.clip((dist+.75*edge_noise+.35)/2.2,0,1));a=np.rint(alpha.astype(np.float32)*edge).astype(np.uint8)
    return np.dstack([np.uint8(np.clip(canvas,0,255)),a])

if __name__=='__main__':
    out=Path('/mnt/data/moments-pencil-v6');out.mkdir(exist_ok=True)
    sheet=Image.new('RGB',(3*S,2*(S+40)+65),tuple(v5.BG.astype(int)));d=ImageDraw.Draw(sheet)
    font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',19);title=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',26)
    d.text((18,16),'Moments / V6 - Natural straight pencil strokes',font=title,fill=(66,48,36))
    for row,(name,im,alpha) in enumerate(v5.demo()):
        new=render(im,alpha);assert np.array_equal(new,render(im,alpha));assert np.all(new[:,:,3]<=alpha)
        core=cv.distanceTransform((alpha>127).astype(np.uint8),cv.DIST_L2,5)>=5;assert np.array_equal(new[:,:,3][core],alpha[core]);Image.fromarray(new).save(out/f'{name.lower()}-natural.png')
        old=np.asarray(Image.open(out/f'{name.lower()}-reference.png'))
        for col,(label,img) in enumerate(zip(['Source','B - regular hatching','C - natural straight strokes'],[np.dstack([im,alpha]),old,new])):
            y=65+row*(S+40);sheet.paste(v5.composite(img),(col*S,y));d.text((col*S+12,y+S+5),name+' / '+label,font=font,fill=(66,48,36))
        print(name,'passed')
    sheet.save(out/'pencil-refined.png')

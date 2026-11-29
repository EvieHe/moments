#!/usr/bin/env python3
"""Extract the approved 1536x1024 Moments watercolor contact sheet into RGBA PNGs.
Usage: python3 extract_assets.py source.png output_dir
Requires: pillow numpy opencv-python-headless
"""
import argparse, json, pathlib, hashlib
import cv2
import numpy as np
from PIL import Image

# Each bounding box is a manually reviewed crop of the approved artwork.
# Coordinates: x0, y0, x1, y1 (exclusive). No artwork is re-generated.
ASSETS = [
('A01','flower-vase','郁金香花瓶','objects',(12,13,320,335),'自由安排、生活记录'),
('A02','breakfast-coffee','牛角包与咖啡','objects',(321,75,657,323),'美食心愿、早餐券'),
('A03','french-cottage','法式小屋','objects',(667,13,1001,341),'宅家心愿'),
('A04','picnic-basket','鲜花野餐篮','objects',(1008,33,1308,315),'户外心愿'),
('A05','books-peach','书籍与桃子','objects',(1275,90,1534,311),'阅读、自由安排'),
('A06','couple-leaning','相互依偎','together',(6,337,321,608),'双人回忆、相聚'),
('A07','cafe-for-two','双人咖啡桌','together',(325,345,715,610),'约会、见面'),
('A08','holding-hands','牵手','together',(715,363,1018,608),'身份确认、近场交换装饰'),
('A09','couple-walking','一起散步','together',(1041,335,1300,615),'散步、旅行心愿'),
('A10','cat-butterfly','小猫与蝴蝶','objects',(1313,330,1513,614),'趣味点缀'),
('A11','travel-suitcase','复古旅行箱','objects',(24,613,288,826),'旅行心愿'),
('A12','sealed-envelope','火漆信封','gifts',(310,636,550,817),'奖池封套、礼物'),
('A13','floral-ticket','花卉票券','gifts',(556,634,785,798),'礼物、电影心愿'),
('A14','rose-ribbon','雾粉蝴蝶结','gifts',(787,622,1045,854),'礼物装饰'),
('A15','floral-gift-box','鲜花礼盒','gifts',(1069,620,1278,818),'赠礼'),
('A16','strawberry-cake','草莓蛋糕','objects',(1287,645,1525,815),'甜点、生日心愿'),
('A17','lakeside-town','湖畔小镇','scenery',(10,824,393,1009),'旅行、户外心愿'),
('A18','leaf-sprig','手绘枝叶','decor',(428,849,594,1008),'通用装饰'),
('A19','pink-blossoms','雾粉花朵与花瓣','decor',(598,847,770,1005),'通用装饰'),
('A20','cherries','樱桃','objects',(790,855,951,1005),'美食、生活趣味'),
('A21','moon-stars','月亮与星星','decor',(980,851,1176,1007),'夜晚约会、回忆'),
('A22','dusky-clouds','粉紫晚霞','scenery',(1180,825,1529,1015),'风景类心愿、氛围装饰'),
]

# The source is opaque paper, not alpha. Estimate local warm paper using the
# brighter parts of the crop. Distance in RGB differentiates pigment from
# subtle paper fibres. A soft matte preserves antialiased watercolor edges.
def matte(rgb, aid, bounds):
    rgb = rgb.astype(np.float32)
    # Paper has an approximately constant chromaticity in this sheet; use
    # upper percentiles of local bright pixels to estimate the underlying paper.
    bright = (rgb[:,:,0] >= 248) & (rgb[:,:,1] >= 237) & (rgb[:,:,2] >= 230)
    samples = rgb[bright]
    bg = np.median(samples, axis=0) if len(samples)>40 else np.array([252,245,238],np.float32)
    bg = np.clip(bg, [250,241,234], [254,248,242]).astype(np.float32)
    dist=np.linalg.norm(rgb-bg,axis=2)
    smooth=cv2.GaussianBlur(dist,(0,0),0.65)
    core=(smooth>17.0).astype(np.uint8)
    # Suppress isolated paper specks, keeping disconnected meaningful petals/stars.
    n, labels, stats, _=cv2.connectedComponentsWithStats(core,8)
    good=np.zeros_like(core)
    for i in range(1,n):
        if stats[i,cv2.CC_STAT_AREA]>=10: good[labels==i]=1
    # A 1px support halo recovers thin pigment fringes; small holes inside a
    # colored brushstroke stay intact, larger gaps remain transparent.
    closed=cv2.morphologyEx(good,cv2.MORPH_CLOSE,np.ones((3,3),np.uint8))
    support=cv2.dilate(closed,np.ones((5,5),np.uint8)).astype(np.float32)
    alpha=np.clip((dist-5.5)/22.0,0,1)*support
    alpha=np.maximum(alpha,closed.astype(np.float32)*np.clip((smooth-6)/22,0,1))
    # Solid pale interiors (porcelain, fabric, envelope, etc.) are still
    # artwork. Fill small enclosed holes, not open space between objects.
    bridged=cv2.morphologyEx(good,cv2.MORPH_CLOSE,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(9,9)))
    count, holes, hs, _=cv2.connectedComponentsWithStats(1-bridged,8)
    interior=np.zeros_like(good)
    for j in range(1,count):
        x,y,w,h,area=hs[j]
        enclosed=x>0 and y>0 and x+w<good.shape[1] and y+h<good.shape[0]
        if enclosed and area <= 650: interior[holes==j]=1
    # Reintroduce original painted paper inside explicitly identified solid
    # silhouettes. The polygons are inset from brush edges, not a hard crop.
    fills={
        'A03':[(699,145),(781,102),(909,70),(962,145),(963,317),(707,321)],
        'A12':[(330,673),(515,649),(533,782),(347,801)],
        'A13':[(590,697),(735,660),(758,738),(607,775)],
        'A11':[(53,687),(259,671),(260,789),(61,802)],
        'A15':[(1093,694),(1252,689),(1245,761),(1167,790),(1096,764)],
    }
    if aid in fills:
        pts=np.array(fills[aid],np.int32)-np.array(bounds[:2],np.int32)
        solid=np.zeros_like(good);cv2.fillPoly(solid,[pts],255)
        solid=cv2.GaussianBlur(solid.astype(np.float32)/255,(0,0),1.8)
        alpha=np.maximum(alpha,solid)
    alpha=np.maximum(alpha,cv2.GaussianBlur(interior.astype(np.float32),(0,0),0.8)*0.94)
    # Prevent pale, opaque-looking rectangular background remnants. Retain the
    # original pigment rather than excessively saturating an un-matted colour.
    # Remove the underlying paper contribution, at most a 35% correction to
    # preserve the approved pale color on an ivory UI background.
    a=np.maximum(alpha,0.03)[...,None]
    unmatted=(rgb-bg*(1-a))/a
    corrected=np.clip(rgb*0.65+unmatted*0.35,0,255)
    rgba=np.concatenate([corrected, alpha[...,None]*255],axis=2).round().astype(np.uint8)
    rgba[rgba[:,:,3]<5]=0
    return Image.fromarray(rgba,'RGBA')

def run(source, out):
    src=Image.open(source).convert('RGB')
    if src.size!=(1536,1024): raise ValueError(f'Expected approved 1536x1024 sheet, got {src.size}')
    out=pathlib.Path(out);out.mkdir(parents=True,exist_ok=True)
    manifest=[]
    for aid,slug,zh,group,bounds,usage in ASSETS:
        crop=np.array(src.crop(bounds))
        # A04/A05 overlap in x but not their actual silhouettes. Use a
        # manually drawn partition so no detached neighbouring fragment leaks.
        yy,xx=np.indices(crop.shape[:2]);xx+=bounds[0];yy+=bounds[1]
        if aid=='A04':
            crop[(yy>=180)&(xx>=1271)]=[252,245,239]
        if aid=='A05':
            crop[(yy<180)&(xx<1310)]=[252,245,239]
        img=matte(crop, aid, bounds)
        box=img.getbbox()
        if not box: raise ValueError(f'Empty asset: {slug}')
        img=img.crop(box)
        # 12px actual transparent margin; never upscale source pixels.
        pad=12
        result=Image.new('RGBA',(img.width+pad*2,img.height+pad*2),(0,0,0,0))
        result.paste(img,(pad,pad))
        name=f'{aid.lower()}-{slug}.png'
        result.save(out/name,optimize=True)
        alpha=np.array(result.getchannel('A'))
        assert alpha.min()==0 and alpha.max()>220
        assert not alpha[0,:].any() and not alpha[-1,:].any() and not alpha[:,0].any() and not alpha[:,-1].any()
        manifest.append(dict(id=aid,name=zh,file=name,category=group,usage=usage,source_crop=list(bounds),width=result.width,height=result.height,sha256=hashlib.sha256((out/name).read_bytes()).hexdigest(),color_mode='RGBA',theme_tint=False,transparent_fraction=round(float((alpha==0).mean()),4)))
    (out.parent/'manifest.json').write_text(json.dumps({'version':'v1','source':'approved-watercolor-sheet.png','source_sha256':hashlib.sha256(pathlib.Path(source).read_bytes()).hexdigest(),'count':len(manifest),'assets':manifest},ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print(f'Extracted {len(manifest)} RGBA assets to {out}')

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('source');p.add_argument('output_dir');a=p.parse_args();run(a.source,a.output_dir)

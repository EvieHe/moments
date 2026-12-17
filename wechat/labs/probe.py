"""Run at repo root: python wechat/labs/probe.py (Python 3.12 Pillow 13 numpy ffmpeg; fetch IOS commit first).
Writes lab-out/ only, uses existing assets/ if supplied. No network, test photos only."""
import io,json,struct,subprocess,hashlib
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,ImageOps,ImageChops
import numpy as np
IOS='5f7b0501edbb5769b086a7116294e11881cdf02b'
PATHS=[
  "moments-personal/App/Noel/art-berry.png",
  "moments-personal/App/Noel/art-ice.png",
  "moments-personal/App/Noel/art-sun.png",
  "moments-personal/App/Noel/elem-4cc4b1e485e752.png",
  "moments-personal/App/Noel/mat-3cba123c7a3926.png",
  "moments-personal/App/Noel/mat-58a99ae7d33a47.png",
  "moments-personal/App/Noel/mat-ad9773abb61523.png",
  "moments-personal/App/Noel/stock-plaid.jpg",
  "moments-personal/App/Noel/noel-01-poster.jpg",
  "moments-personal/App/Noel/art-fir.png",
  "moments-personal/App/Noel/art-fruit.png",
  "moments-personal/App/Noel/art-house.png",
  "moments-personal/App/Noel/elem-b0d413fcdc1506.png",
  "moments-personal/App/Noel/elem-df3ccb1ee8c52c.png",
  "moments-personal/App/Noel/noel-Sans.ttf",
  "moments-personal/App/Noel/noel-05-poster.jpg",
  "moments-personal/App/SystemMotionAssets/motion-v1-frost-crystal-tree-v1.msp",
  "moments-personal/App/Noel/noel-catalog.json",
  "moments-personal/Tests/ArtPhotoFixtures/flower.jpg",
  "moments-personal/App/CompositionPaper.xcassets/moments-voyage-ocean.imageset/paper.jpg",
  "moments-personal/App/DecemberScenery.xcassets/DecemberMist.imageset/DecemberMist.jpg"
]
out=Path('lab-out')
out.mkdir(exist_ok=True)
a={}
for p in PATHS:
    f=Path('assets')/Path(p).name
    data=f.read_bytes() if f.exists() else subprocess.check_output(['git','show',IOS+':'+p])
    a[f.name]=data
    print(f.name,len(data),hashlib.sha256(data).hexdigest())
def pic(name):
    return Image.open(io.BytesIO(a[name])).convert('RGBA')
def enc(im,fmt,**kw):
    buf=io.BytesIO()
    im.save(buf,fmt,**kw)
    return buf.getvalue()
catalog=json.loads(a['noel-catalog.json'])
print('nodes',sum(len(c['nodes']) for c in catalog))
for i in (4,0):
    c=catalog[i]
    bg=Image.new('RGBA',(1200,1600),c['paper']['bg'])
    if i==0:
        b=bg.convert('RGB')
        bg=Image.blend(b,ImageChops.overlay(b,pic('stock-plaid.jpg').convert('RGB').resize(b.size)),.73).convert('RGBA')
    slots=iter(['flower.jpg','paper.jpg','DecemberMist.jpg'])
    sizes=[]
    for n in c['nodes']:
        w,h=[round(n[k]*2) for k in ('w','h')]
        im=Image.new('RGBA',(w,h))
        if n['type']=='photo':
            im=ImageOps.fit(pic(next(slots)),(w,h))
            if n.get('points'):
                mask=Image.new('L',(w,h))
                ImageDraw.Draw(mask).polygon([(x*w,y*h) for x,y in n['points']],fill=255)
                im.putalpha(mask)
            # Zero hidden RGB before encoding. No original metadata.
            im=Image.composite(im,Image.new('RGBA',im.size),im.getchannel('A'))
            im.info.clear()
            sizes.append(len(enc(im,'WEBP',quality=88)))
        elif n['type']=='text':
            font=ImageFont.truetype(io.BytesIO(a['noel-Sans.ttf']),round(n['size']*2))
            ImageDraw.Draw(im).text((w/2,h/2),n['value'],n['color'],font=font,anchor='mm')
        else:
            art=pic(n['asset']+'.png')
            im=art.resize((w,h)) if n.get('stretch') else ImageOps.contain(art,(w,h))
        im=im.rotate(-n['angle'],Image.Resampling.BICUBIC,expand=True)
        bg.alpha_composite(im,(round(n['x']*2-im.width/2),round(n['y']*2-im.height/2)))
    jpg=enc(bg.convert('RGB'),'JPEG',quality=92)
    (out/(c['id']+'.jpg')).write_bytes(jpg)
    print(c['id'],'slots',sizes,sum(sizes),'page',len(jpg))
    bg.thumbnail((360,480))
    bg.save(out/(c['id']+'.png'))
m=a['motion-v1-frost-crystal-tree-v1.msp']
assert m[:4]==b'MSP1'
pos=244
frames=[]
for size in struct.unpack('>60I',m[4:244]):
    assert 24<=size<=512000
    im=Image.open(io.BytesIO(m[pos:pos+size]))
    assert im.format=='PNG' and im.size==(320,320)
    frames.append(im.convert('RGBA'))
    pos+=size
assert pos==len(m)
def errors(x,y):
    return np.array([np.abs(np.asarray(Image.alpha_composite(Image.new('RGBA',x.size,b),x),dtype=int)[:,:,:3]-np.asarray(Image.alpha_composite(Image.new('RGBA',y.size,b),y),dtype=int)[:,:,:3]) for b in ('black','white')])
j=[errors(frames[i-1],f).mean() for i,f in enumerate(frames)]
print('loop MAE',j[0],'adjacent median/max',np.median(j[1:]),max(j[1:]))
for opts in [dict(lossless=True),dict(quality=85)]:
    sizes=[]; errs=[]
    for f in frames:
        v=enc(f,'WEBP',**opts)
        sizes.append(len(v))
        errs.append(errors(f,Image.open(io.BytesIO(v)).convert('RGBA')))
    print(opts,sum(sizes),'MAE/max',np.mean(errs),np.max(errs))
# Binary alpha GIF control from the production sequence, 10ms ticks.
g=[]
for f in frames:
    p=f.convert('RGB').quantize(colors=255)
    p.putpalette((p.getpalette()+[0]*768)[:768])
    p.paste(255,mask=f.getchannel('A').point(lambda t:255 if t<128 else 0))
    g.append(p)
gif=b'GIF89a'+struct.pack('<HHBBB',320,320,0x70,0,0)+bytes.fromhex('21ff0b4e45545343415045322e300301000000')
for i,f in enumerate(g):
    raw=enc(f,'GIF',optimize=False)
    assert raw[13+768]==44
    gif+=bytes.fromhex('21f90409')+struct.pack('<HBB',[9,9,8][i%3],255,0)
    gif+=raw[781:790]+bytes([135])+raw[13:781]+raw[791:-1]
gif+=b';'
(out/'control.gif').write_bytes(gif)
d=Image.open(io.BytesIO(gif))
ticks=0
errors_g=[]
for idx in range(d.n_frames):
    d.seek(idx)
    errors_g.append(errors(frames[round(ticks*60/5200)],d.convert('RGBA')))
    ticks+=d.info['duration']
print('gif',len(gif),d.n_frames,ticks,np.mean(errors_g),np.max(errors_g))
assert ticks==5200 and d.n_frames==60
# Left PNG, right GIF, neutral charcoal. Video is opaque review copy.
p=subprocess.Popen(['ffmpeg','-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s','640x320','-r','300/26','-i','pipe:0','-c:v','libx264','-crf','15','-pix_fmt','yuv420p','-movflags','+faststart',str(out/'Motion-AB.mp4')],stdin=subprocess.PIPE)
for idx,f in enumerate(frames):
    b=Image.new('RGBA',(640,320),'#212125')
    b.alpha_composite(f)
    d.seek(min(idx,d.n_frames-1))
    b.alpha_composite(d.convert('RGBA'),(320,0))
    p.stdin.write(b.convert('RGB').tobytes())
p.stdin.close()
assert p.wait()==0
# Pure access-policy model, no HTTP or real storage.
def read(work,now):
    if work['revoked'] or now>=work['expires']: return None
    return dict(render=work['render'],until=min(now+60,work['expires']))
def remake(work):
    return {k:work[k] for k in ('template','version')}
t=dict(template='noel-05',version=1,author='dummy',text='secret',render='private',crop=[1],expires=100,revoked=False)
assert read(t,1)['until']==61 and read(t,99)['until']==100 and read(t,100) is None
issued=read(t,1)
t['revoked']=True
assert read(t,2) is None and issued['until']>2
assert remake(t)==dict(template='noel-05',version=1)
print('policy model OK, outstanding grant survives revoke')
# Offline Canvas 2D reference. Only public demo fixtures are embedded.
import base64
def url(mime,b):
    return 'data:'+mime+';base64,'+base64.b64encode(b).decode()
inputs={k:url('image/jpeg' if k.endswith('jpg') else 'image/png',v) for k,v in a.items() if k.endswith(('.jpg','.png')) and 'poster' not in k}
doc="""<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1">
<style>body{text-align:center;background:#ebeae6;color:#363530;font:14px system-ui;margin:3vh auto}canvas{width:min(92vw,52vh);display:block;margin:2vh auto;box-shadow:0 8px 30px #39291a19}button{border:0;padding:10px 14px;border-radius:25px;margin:2px;color:inherit;background:white}button[aria-pressed=true]{background:#343630;color:white}</style>
<b>MOMENTS　/　离线画面实验</b><canvas width=1200 height=1600></canvas>
<button>愿望挂满树</button><button>撕一棵圣诞树</button><button>冰晶霜树</button><button>暂停</button>
<p>浏览器 Canvas 2D · 测试照片 · 摆动为模拟</p><script>
const [designs,src,font,sequence]=DATA;
const view=document.querySelector('canvas'),ctx=view.getContext('2d'),buttons=[...document.querySelectorAll('button')];
let which=0,paused=false,elapsed=0,last=0,ready=false;
const images={};
async function decode(s){let i=new Image();i.src=s;await i.decode();return i}
function paint(t){
 ctx.save();ctx.scale(2,2);
 if(which===2){
   ctx.fillStyle='#22232b';ctx.fillRect(0,0,600,800);
   ctx.drawImage(images[Math.floor((t%5200)*60/5200)],30,130,540,540);
 } else {
   const d=designs[which];ctx.fillStyle=d.paper.bg;ctx.fillRect(0,0,600,800);
   if(which===1){ctx.save();ctx.globalCompositeOperation='overlay';ctx.globalAlpha=.73;ctx.drawImage(images['stock-plaid.jpg'],0,0,600,800);ctx.restore()}
   let slot=0;
   for(const [j,n] of d.nodes.entries()){
     const {w,h}=n;ctx.save();ctx.translate(n.x,n.y);
     const swing=n.asset?.startsWith('art-') && n.asset!=='art-fir'?3*Math.sin(t*.002+j):0;
     ctx.rotate((n.angle+swing)*Math.PI/180);
     if(n.type==='text'){
       ctx.font=n.size+'px Demo';ctx.textAlign='center';ctx.textBaseline='middle';ctx.fillStyle=n.color;ctx.fillText(n.value,0,0);
     }else{
       ctx.translate(-w/2,-h/2);ctx.beginPath();
       if(n.points){for(const [x,y] of n.points)ctx.lineTo(x*w,y*h);ctx.closePath()}else ctx.rect(0,0,w,h);
       ctx.clip();
       const photo=n.type==='photo',im=images[photo?['flower.jpg','paper.jpg','DecemberMist.jpg'][slot++]:n.asset+'.png'];
       const s=(photo?Math.max:Math.min)(w/im.width,h/im.height);
       const W=n.stretch?w:im.width*s,H=n.stretch?h:im.height*s;
       ctx.drawImage(im,(w-W)/2,(h-H)/2,W,H);
     }
     ctx.restore()
   }
 }
 ctx.restore()
}
function update(){
 buttons.forEach((b,i)=>b.setAttribute('aria-pressed',i===which || (i===3&&paused)));
 buttons[3].textContent=paused?'播放':'暂停';
 if(ready)paint(elapsed)
}
buttons.forEach((b,i)=>b.onclick=()=>{if(i===3)paused=!paused;else{which=i;elapsed=0}update()});
function tick(now){if(!paused&&!document.hidden){elapsed+=last?now-last:0;paint(elapsed)}last=now;requestAnimationFrame(tick)}
document.onvisibilitychange=()=>last=0;
(async()=>{
 document.fonts.add(await new FontFace('Demo','url('+font+')').load());
 await Promise.all(Object.entries({...src,...sequence}).map(async ([k,v])=>images[k]=await decode(v)));
 ready=true;update();requestAnimationFrame(tick)
})()
</script>"""
(out/'Moments-Lab.html').write_text(doc.replace('DATA',json.dumps([[catalog[4],catalog[0]],inputs,url('font/ttf',a['noel-Sans.ttf']),[url('image/webp',enc(f,'WEBP',lossless=True)) for f in frames]])))

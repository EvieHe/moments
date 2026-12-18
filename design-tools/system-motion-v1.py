"""Generate immutable v1 system-motion packs from the approved HTML/APNG renderer.

Pillow 12.3.0; compare all 480 RGBA logical frames against the original
APNGs expanded by their 50ms delays, not compressed PNG byte streams.
Each pack is MSP1, 60 big-endian PNG byte lengths, then 60 independent PNGs.
"""
import math, random, hashlib, io, struct, sys
from PIL import Image, ImageDraw, ImageFilter
from pathlib import Path
N=320; F=60
GOLDEN={
'frost-tree':'6a4f9dba8d99beb23c1d3cbd215c9bc2c935daac0db0366e785bed68c55b308a',
'gold-orbit':'7c8084986451731492d9dd6b7724932a1f768a3a65d3f16bae777f77aa87c734',
'heart':'6dd65ce2ec4e38db9a2118a8d2ffab96e93383f2e91e3b351bc7af296bf98141',
'light-tree':'3f74ff5fec4b0cc54325dac1cb68583a2174c8511903e07001fe6e75ab6ef81d',
'mini-fireworks':'ecb90d2d5f0101615cc4d8470c8f05da840d4e0d0ffb820710c6823d5cd2c58d',
'snow':'43e9c41dabe655a335a3ee9f0f70a58092af5baafaac479c1e8c4732d4aee0a9',
'stardust':'bb824401ba4b06668b28b8c90b2dbb59b6fb21aafa0dc64e7661d24833b226be',
'steam':'e54d17ad93669e6719a6653649c94d21127c6142f43a2e267848e3f33d152eca'}
P=[(255,222,144),(255,128,152),(144,232,187),(139,205,255),(227,169,255)]; W=(218,241,255); G=(255,222,159)
def clamp(x):return max(0,min(1,x))
def sm(x):x=clamp(x);return x*x*(3-2*x)
def a(c,o):return (*c,int(255*clamp(o)))
def mix(c,d,t):return tuple(int(x+(y-x)*t) for x,y in zip(c,d))
def spark(d,x,y,r,c,o):
 if o>0:d.polygon([(x,y-r),(x+r*.18,y-r*.18),(x+r*.72,y),(x+r*.18,y+r*.18),(x,y+r),(x-r*.18,y+r*.18),(x-r*.72,y),(x-r*.18,y-r*.18)],fill=a(c,o))
def dot(d,x,y,r,c,o):
 if r>0 and o>0:d.ellipse((x-r,y-r,x+r,y+r),fill=a(c,o))
def tree(u):
 th=2*math.pi*3.75*u-.3;r=103*(1-u)**.91
 return 160+r*math.cos(th),241-192*u+17*(1-u)*math.sin(th)
def trail(d,g,pts,c,alpha=1,width=2):
 if len(pts)<2:return
 g.line(pts,fill=a(c,alpha*.72),width=max(5,int(width*4)),joint='curve');d.line(pts,fill=a(c,alpha),width=max(1,int(width)),joint='curve')
def render(id,t):
 im=Image.new('RGBA',(N,N));gl=Image.new('RGBA',(N,N));d=ImageDraw.Draw(im);g=ImageDraw.Draw(gl);rng=random.Random(1701);env=sm(t/.12)*sm((1-t)/.15)
 if id in ('frost-tree','light-tree'):
  neon=id=='light-tree'; p=sm((t-.025)/.55);fade=sm((1-t)/.19)
  for j in range(3):
   pts=[tree(i/220) for i in range(min(221,int(p*220)+1))];pts=[(x+math.sin(i*.18+j*1.4)*(.6+j*.6),y+math.cos(i*.17+j)*(.7+j*.6)) for i,(x,y) in enumerate(pts)]
   if not neon:trail(d,g,pts,W,fade*(.23 if j else .9),1 if j else 2)
   elif j==0:trail(d,g,pts,(164,242,177),fade*.9,2)
  for i in range(170 if not neon else 54):
   u=rng.random();x,y=tree(u);spread=rng.uniform(2,12);ang=rng.uniform(0,6.28);x+=math.cos(ang)*spread;y+=math.sin(ang)*spread;phase=rng.random();r=rng.uniform(.5,1.8 if not neon else 2.8);o=sm((p-u)/.07)*fade*(.35+.65*(.5+.5*math.sin(2*math.pi*(t*2+phase))));c=P[i%5] if neon else mix(W,(255,255,255),phase);dot(g,x,y,r*2.4,c,o*.65);dot(d,x,y,r,c,o)
   if i%15==0:spark(d,x,y,5,c,o)
  if p>.91:
   o=sm((p-.91)/.09)*fade;r=(12 if neon else 16)*(.9+.1*math.sin(t*18));c=G if neon else (247,253,255);dot(g,160,47,8,c,o);spark(d,160,47,r,c,o)
  if .015<p<.99:
   x,y=tree(p);dot(g,x,y,8,W,fade);spark(d,x,y,6,W,fade)
 elif id=='mini-fireworks':
  for i in range(9):
   angle=-math.pi*(.10+.80*i/8);start=.04+(i%3)*.09;q=clamp((t-start)/.7);o=sm(q/.10)*sm((1-q)/.24);length=84+rng.uniform(0,55);color=P[i%5]
   def pos(u):return 160+math.cos(angle)*length*u,240+math.sin(angle)*length*u+40*u*u
   pts=[pos(k/40) for k in range(int(q*40)+1)];trail(d,g,pts,mix(color,(255,255,255),.5),o*.58,1);x,y=pos(q);spark(d,x,y,6,color,o);dot(g,x,y,5,color,o)
   for k in range(4):
    xx,yy=pos(max(0,q-(k+1)*.045));dot(d,xx,yy,1.1,color,o*(1-k/5))
  for i in range(24):
   x=160+rng.uniform(-106,106);y=rng.uniform(84,221);phase=rng.random();o=env*max(0,math.sin((t*2+phase)*math.pi*2))*.75;spark(d,x,y,rng.uniform(2,4),P[i%5],o)
 elif id=='gold-orbit':
  for j in range(2):
   phase=t*math.pi*2+j*math.pi;pts=[]
   for i in range(90):
    th=phase-2.8+i/89*2.8;pts.append((160+105*math.cos(th),197+35*math.sin(th)-12*math.cos(th)))
   for i in range(1,len(pts)):trail(d,g,pts[i-1:i+1],G,env*(i/89)**1.6,2)
   x,y=pts[-1];spark(d,x,y,10,G,env);dot(g,x,y,7,G,env)
  for i in range(42):
   th=rng.uniform(0,6.28);x=160+math.cos(th)*rng.uniform(83,120);y=197+math.sin(th)*rng.uniform(25,53);o=env*(.5+.5*math.sin(t*12+rng.random()*6))*.85;dot(d,x,y,rng.uniform(.6,1.8),G,o)
 elif id=='stardust':
  def pos(u):return 53+211*u,239-153*u-29*math.sin(u*math.pi*1.4)
  q=sm(t/.72)
  for i in range(1,100):
   u=q-i*.0045;r=rng.uniform(.5,2.8);spread=(i/100)*20;dx=rng.uniform(-spread,spread);dy=rng.uniform(-spread,spread);c=mix(W,G,rng.random())
   if u<0:continue
   x,y=pos(u);x+=dx;y+=dy;o=env*(1-i/100);dot(g,x,y,r*2,c,o*.6);dot(d,x,y,r,c,o)
   if i%17==0:spark(d,x,y,6,c,o)
  x,y=pos(q);spark(d,x,y,11,G,env);dot(g,x,y,7,G,env)
 elif id=='steam':
  for j in range(3):
   for i in range(1,75):
    u=i/74;phase=t*2*math.pi+j*1.2;x=160+(j-1)*36+math.sin(u*5.1+phase)*(4+u*16);y=242-162*u;o=env*math.sin(math.pi*u)*(.46+.12*math.sin(phase+u*7));c=(250,244,229);dot(g,x,y,6+u*3,c,o*.42);dot(d,x,y,1.4+u*.7,c,o*.55)
  for i in range(20):
   u=(t+rng.random())%1;x=160+rng.uniform(-52,52)+math.sin(u*6)*7;y=236-u*158;dot(d,x,y,1.2,W,env*math.sin(u*math.pi)*.42)
 elif id=='heart':
  def pos(u):
   th=u*2*math.pi;return 160+6.2*16*math.sin(th)**3,143-6.2*(13*math.cos(th)-5*math.cos(2*th)-2*math.cos(3*th)-math.cos(4*th))
  q=sm(t/.63);c=(255,174,189);pts=[pos(i/180) for i in range(int(q*180)+1)];trail(d,g,pts,c,env*.92,2)
  for i in range(62):
   u=rng.random();x,y=pos(u);x+=rng.uniform(-8,8);y+=rng.uniform(-8,8);o=env*sm((q-u)/.05)*(.5+.5*math.sin(t*16+rng.random()*6));dot(d,x,y,rng.uniform(.6,1.7),c,o)
   if i%12==0:spark(d,x,y,5,G,o)
  x,y=pos(q);spark(d,x,y,8,(255,231,228),env)
 elif id=='snow':
  for i in range(48):
   x0=rng.uniform(37,283);u=(rng.random()+t)%1;y=20+278*u;x=x0+8*math.sin(u*5+i);o=sm(u/.13)*sm((1-u)/.13)*(.38+.55*rng.random());r=rng.uniform(.8,2.5);dot(g,x,y,r*2,W,o*.36);dot(d,x,y,r,W,o)
   if i%8==0:spark(d,x,y,5,W,o)
 return Image.alpha_composite(gl.filter(ImageFilter.GaussianBlur(3.6)),im)

def main():
 dest=Path(sys.argv[1]);dest.mkdir(parents=True,exist_ok=True)
 for id,expected in GOLDEN.items():
  frames=[];h=hashlib.sha256()
  for i in range(F):
   image=render(id,i/F);h.update(image.tobytes())
   out=io.BytesIO();image.save(out,format='PNG',optimize=True);frames.append(out.getvalue())
  if h.hexdigest()!=expected:raise RuntimeError(f'{id}: source pixels differ from approved APNG: {h.hexdigest()}')
  blob=b'MSP1'+struct.pack('>60I',*(len(x) for x in frames))+b''.join(frames)
  (dest/('motion-v1-'+id+'.msp')).write_bytes(blob)
  print(f'{id}: 60 frames, approved pixel hash {expected}, {len(blob)} bytes',flush=True)
if __name__=='__main__':main()

"""Run from private asset staging area. No network or publication."""
from pathlib import Path as P
import json,hashlib,struct,base64,mimetypes
d=P(__file__).parent
app=P('ios/moments-personal/App')
n=app/'Noel'
manifest={}
def read(p):
 b=p.read_bytes()
 manifest[str(p)]=hashlib.sha256(b).hexdigest()
 return b
def uri(b,m):return 'data:'+m+';base64,'+base64.b64encode(b).decode()
def data(p):return uri(read(p),mimetypes.guess_type(str(p))[0])
cat=json.loads(read(n/'noel-catalog.json'))
styles=[cat[4],cat[0]]
media={a['asset']:data(n/(a['asset']+'.png')) for s in styles for a in s['nodes'] if 'asset'in a}
media.update(plaid=data(n/'stock-plaid.jpg'),water=data(P('key.jpg')),cat=data(P('sticker.gif')))
photos='19375528 10554333 10456550 1687045 29228410 34705673 3810969 35467674 5272190 14805823 35376494'.split()
for k in photos:media[k]=data(P('Moments-Noel/photos')/(k+'.jpg'))
b=read(app/'SystemMotionAssets/motion-v1-frost-crystal-tree-v1.msp')
idx=244
frames=[]
for size in struct.unpack('>60I',b[4:244]):
 frames.append(uri(b[idx:idx+size],'image/png'));idx+=size
assert idx==len(b) and b[:4]==b'MSP1'
legal='\n'.join(f.read_text() for f in [P('real/LICENSE'),*n.glob('*OFL*')])
block=dict(media=media,webm=data(P('clip.webm')),clip=data(P('clip.mp4')),frames=frames,styles=styles,photos=photos,licenses=legal,sha256=manifest,fonts={k:data(n/('noel-'+k+'.ttf')) for k in ('Hand','Sans','Italic','Pinyon')})
P('Moments.html').write_text((d/'prototype.html').read_text().replace('/*PRIVATE_DATA*/null',json.dumps(block,ensure_ascii=False).replace('</','<\\/')))

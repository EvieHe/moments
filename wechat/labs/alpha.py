"""Alpha pipeline calibration + hidden data counterexample. No segmentation model."""
from pathlib import Path
from PIL import Image,ImageFilter
import hashlib,subprocess,numpy as np,io,json
f=Path('lab-out/art-fir.png')
if not f.exists():
 f.write_bytes(subprocess.check_output(['git','show','5f7b0501edbb5769b086a7116294e11881cdf02b:moments-personal/App/Noel/art-fir.png']))
assert hashlib.sha256(f.read_bytes()).hexdigest()=='42c9a56c86ca7e985218a6a9d9bd8a915b1d453259f6ad43f495b3261a6a3a91'
a=Image.open(f).getchannel('A')
def score(a,b):
 assert a.size==b.size
 x,y=[np.asarray(i).astype('float32') for i in (a,b)]
 edge=np.asarray(a.filter(ImageFilter.MaxFilter(7)))!=np.asarray(a.filter(ImageFilter.MinFilter(7)))
 return dict(iou=round(float(((x>=128)&(y>=128)).sum()/((x>=128)|(y>=128)).sum()),5),boundaryMae=round(float(abs(x-y)[edge].mean()),3))
for key,b in [('original',a),('threshold',a.point(lambda x:255 if x>=128 else 0)),('128short',a.resize((128,174)).resize(a.size)),('256short',a.resize((256,348)).resize(a.size))]:
 print(key,json.dumps(score(a,b)))
rgb=Image.open('lab-out/cat.png').convert('RGBA').resize(a.size)
rgb.putalpha(a)
def encode(img):
 b=io.BytesIO()
 img.save(b,'PNG')
 return Image.open(io.BytesIO(b.getvalue())).convert('RGBA')
def hidden(img):
 pix=np.asarray(img)
 return int(((pix[:,:,3]==0)&(pix[:,:,:3]!=0).any(axis=2)).sum())
clean=Image.frombytes('RGBA',rgb.size,rgb.tobytes())
clean.paste((0,0,0,0),mask=a.point(lambda v:255 if v==0 else 0))
print('hidden nonzero RGB pixels before/after',hidden(encode(rgb)),hidden(encode(clean)))
assert hidden(encode(rgb))>0 and hidden(encode(clean))==0
for c in ['white','black']:
 bg=Image.new('RGBA',a.size,c)
 assert Image.alpha_composite(bg,rgb).tobytes()==Image.alpha_composite(bg,clean).tobytes()

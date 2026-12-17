"""Private staging build, includes no publishing or network calls."""
from pathlib import Path as P
import json,hashlib,base64,re,subprocess,gzip
d=P(__file__).parent
v=P('Moments-Studio.html').read_text()
D=json.JSONDecoder().raw_decode(v.split('const D=')[1])[0]
r=P('Moments-Calendar-R3.html').read_text()
def obj(k):return json.JSONDecoder().raw_decode(r.split('const '+k+'=')[1])[0]
photos,backs=obj('photos'),obj('backs')
fonts=dict(re.findall(r'@font-face\{font-family:([^;]+);src:url\(([^)]+)\)',r))
for k in ['B','N','S','DIN','Sansino']:D['fonts'][k]=fonts[k]
app=P('ios/moments-personal/App')
n=app/'Noel'
b64=lambda x:base64.b64encode(x).decode()
png=lambda f:'data:image/png;base64,'+b64(f.read_bytes())
M=D['media'];D['styles'].append(json.loads((n/'noel-catalog.json').read_text())[6])
for node in D['styles'][-1]['nodes']:
 if 'asset' in node:M[node['asset']]=png(n/(node['asset']+'.png'))
for x in ['face','hand']:M[x]=png(next(app.glob('MomentsVectorKit.xcassets/*busy-'+x+'.imageset/artwork.png')))
for j in [4,13,15,20,22,23,29,35,37,40,53,60,66,82,87,89]:
 f=sorted(P('misc').glob('*'))[j-1]
 M['m'+str(j)]='data:image/webp;base64,'+b64(f.read_bytes())
for k in ['8516793','4421289','15902765','7468962','28588326','19225930']:M['b'+k]=backs[k]
M.update({k:v for k,v in photos.items() if k!='cat'})
used='x35 x1 x8 x69 x2 x48 x88 x19 x44 x12 x92 m81 m84 m62 x66 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 cat water m1 m47 m9 m76'.split()
for k in list(M):
 if re.fullmatch('[xmc][0-9]+',k) and k not in used and not k.startswith('m'):del M[k]
D.pop('frames',None)
for k in list(M):
 if re.fullmatch(r'm[0-9]+',k) and k not in used and int(k[1:]) not in [4,13,15,20,22,23,29,35,37,40,53,60,66,82,87,89]:del M[k]
for k in ['blue','winter','person','night','b19225930']:M.pop(k,None)
for k in photos:
 if k not in M or k=='cat':continue
 raw=base64.b64decode(M[k].split(',')[1])
 packed=subprocess.check_output(['convert','-','-resize','600x600>','-strip','-quality','89','webp:-'],input=raw)
 if len(packed)<len(raw):M[k]='data:image/webp;base64,'+b64(packed)
D['licenses']+='\n'+r[r.find('Copyright'):r.find('window.MomentsTypePanel')].split('</details>')[0][:52000]
for lib in ['gifenc/LICENSE.md','gifuct-js/LICENSE','js-binary-schema-parser/LICENSE']:
 p=P('node_modules')/lib
 if p.exists():D['licenses']+='\n'+p.read_text()
D['licenses']+='\nONNX Runtime Web 1.17.3 © Microsoft, MIT. U2NetP via @rmbg/model-u2netp 0.0.1. Internal evaluation only.'
ort=P('node_modules/onnxruntime-web/dist')
D['seg']=[(ort/'ort.wasm.min.js').read_text(),b64(gzip.compress((ort/'ort-wasm-simd.wasm').read_bytes(),5)),b64(P('model/package/u2netp.onnx').read_bytes())]
def bundle(s):
 return subprocess.check_output(['node_modules/.bin/esbuild','--bundle','--minify','--format=iife'],input=s.encode()).decode()
D['worker']=bundle("import {GIFEncoder,quantize,applyPalette} from 'gifenc';"+(d/'encode.js').read_text())
lib=bundle("import {parseGIF,decompressFrames} from 'gifuct-js';window.gifTools={parseGIF,decompressFrames}")
D['sources']['calendar']=hashlib.sha256(r.encode()).hexdigest()
parser=subprocess.check_output(['node_modules/.bin/esbuild','--bundle','--minify','--format=iife'],input=b'import {appleStrategy} from "./pairs/src/parser/apple.js";import {androidStrategy,findVideoStart} from "./pairs/src/parser/android.js";window.motionParser={appleStrategy,androidStrategy,findVideoStart}').decode()
lib+=';\n/*'+P('pairs/LICENSE').read_text()+'*/\n'+parser
import gzip,base64,json
av=P('av33/package/dist/umd')
data={'avWorker':(d/'live-worker.js').read_text(),'avCore':(av/'ffmpeg-core.js').read_text(),'avWasm':base64.b64encode(gzip.compress((av/'ffmpeg-core.wasm').read_bytes(),4)).decode()}
D.update(data)
out=(d/'index.html').read_text().replace('/*LIB*/',lib).replace('/*ASSETS*/null',json.dumps(D,ensure_ascii=False,separators=(',',':')).replace('</','<\\/'))
P('Moments-V3.3.html').write_text(out)

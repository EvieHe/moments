const assert=require('node:assert/strict'),test=require('node:test'),fs=require('fs')
const sharp=require('sharp')
const {reader,encoder}=require('../client/media/gif')
const {timeline,embedded,detect}=require('../client/media/motion')
const {mask,tensor}=require('../client/media/cut')
test('real sample GIF frame count, timing, composite, round-trip through libvips',async()=>{
 const b=fs.readFileSync('client/art/sampleGif.gif')
 const {data}=await sharp(b,{animated:true}).ensureAlpha().raw().toBuffer({resolveWithObject:true})
 const r=reader(b),enc=encoder(r.width,r.height)
 let f,t=0,i=0
 while((f=r.next())){
  const src=data.subarray(i*f.data.length,(i+1)*f.data.length)
  for(let j=0;j<src.length;j+=4){
   assert.equal(src[j+3],f.data[j+3])
   if(src[j+3])assert.equal(src[j],f.data[j])
  }
  enc.add(f.data,f.delay);t+=f.delay;i++
 }
 assert.equal(i,9);assert.equal(t,1170)
 const out=Buffer.from(enc.finish())
 const d=await sharp(out,{animated:true}).raw().toBuffer({resolveWithObject:true})
 assert.equal(d.info.pages,i)
 const re=reader(out);while(re.next())i--
 assert.equal(i,0)
 assert.throws(()=>reader(b.subarray(0,100)).next())
})
test('all 30 distinct keys play, at most 5 in grouped mode',()=>{
 const p=Array.from({length:30},(_,i)=>({k:'u'+i})),s={assets:Object.fromEntries(p.map(x=>[x.k,{motion:'video'}]))}
 const l=timeline({p},s),seen=new Set()
 for(let i=0;i<8400;i+=50){
  const a=p.filter(x=>l.at(x.k,i)!==null)
  assert.equal(a.length,5);a.forEach(x=>seen.add(x.k))
 }
 assert.equal(seen.size,30)
})
test('Motion Photo rejects plain still and trailing ftyp without embedded movie',()=>{
 const buf=new ArrayBuffer(40),v=new DataView(buf)
 assert.equal(embedded(buf),-1)
 v.setUint32(16,8);v.setUint32(20,0x66747970)
 assert.equal(embedded(buf),-1)
 v.setUint32(24,8);v.setUint32(28,0x6d6f6f76);v.setUint32(32,8);v.setUint32(36,0x6d646174)
 assert.equal(embedded(buf),16)
 assert.equal(detect(new Uint8Array([71,73,70,56,57,97])),'gif')
})
test('soft mask keeps fractional edge and rejects empty output',()=>{
 const a=new Float32Array(102400)
 assert.throws(()=>mask(a));a[999]=.5;a[1000]=1;a[2000]=1
 assert.throws(()=>mask(a),/主体过小/)
 a.fill(0)
 for(let y=80;y<200;y++)for(let x=80;x<200;x++)a[y*320+x]=x===80?.5:1
 const b=mask(a),edge=(100*320+80)*4+3;assert.ok(b.data[edge]>0&&b.data[edge]<255)
 assert.equal(tensor(new Uint8Array(409600)).length,307200)
})
test('packs stay bounded and reconstruct original model and all 60 atlas cells',async()=>{
 const crypto=require('node:crypto'),m=require('../assets-lock.json')
 const bytes=Array.from({length:4},(_,i)=>require('../client/partmodel'+i+'/bytes')).join('')
 assert.equal(crypto.createHash('sha256').update(Buffer.from(bytes,'base64')).digest('hex'),m.model.digest)
 for(let i=0;i<4;i++){
  const b=Buffer.from(require('../client/partfrost'+i+'/bytes'),'base64')
  const meta=await sharp(b).metadata()
  assert.equal(meta.width,1600);assert.equal(meta.height,960);assert.ok(meta.hasAlpha)
 }
})

test('raw GIF ingest validates full timeline and keeps original; static image is not Live Photo',async()=>{
 const {createCanvas}=require('@napi-rs/canvas'),{ingest}=require('../client/media/motion')
 const raw=fs.readFileSync('client/art/sampleGif.gif'),png=Buffer.alloc(20)
 global.wx={createOffscreenCanvas:({width,height})=>createCanvas(width,height),getFileSystemManager:()=>({readFile(o){
  const b=o.filePath==='sample.gif'?raw:png
  o.success({data:Uint8Array.from(b.subarray(o.position,o.length?o.position+o.length:undefined)).buffer})
 }})}
 const result=await ingest({tempFilePath:'sample.gif',size:raw.length},'u1',false,{tmp:async()=> 'proxy.png',alpha:()=>true})
 await assert.rejects(ingest({tempFilePath:'photo.png',size:20},'u3',false,{},undefined,true),/未取得 GIF 原件/)
 assert.equal(result.path,'sample.gif');assert.equal(result.motion,'gif');assert.equal(result.duration,1.17);assert.equal(result.sticker,true)
 await assert.rejects(ingest({tempFilePath:'photo.png',size:20},'u2',true,{}),/未获取实况运动段/)
 await assert.rejects(ingest({tempFilePath:'photo.png',livePhotoVideoPath:'photo.png'},'u2',true,{}),/有效的实况/)
})

test('export atlas budget stays bounded for all 1..30 motion sources and improves single-media detail',()=>{
 const {profile,exportBytes,previewBytes}=require('../client/media/motion')
 for(let n=1;n<=30;n++){
  const a=profile(n),b=profile(n,true)
  assert(a.bytes<=previewBytes);assert(b.bytes<=exportBytes);assert(b.side>=a.side);assert.equal(b.count,a.count)
 }
 assert(profile(1,true).side>=480)
})

test('GIF import chooses first visible poster; all-transparent file rejected',async()=>{
 const {createCanvas}=require('@napi-rs/canvas'),{ingest}=require('../client/media/motion')
 // GIF89a, 1x1, palette black/white, transparent index 0, clear/0/end LZW.
 const header=Buffer.from([71,73,70,56,57,97,1,0,1,0,128,0,0,0,0,0,255,255,255])
 const frame=(transparent,pixel)=>Buffer.from([33,249,4,transparent?1:0,10,0,0,0,44,0,0,0,0,1,0,1,0,0,2,2,pixel?76:68,1,0])
 const blank=Buffer.concat([header,frame(true,0),Buffer.from([59])])
 const visible=Buffer.concat([header,frame(true,0),frame(false,1),Buffer.from([59])])
 global.wx={createOffscreenCanvas:({width,height})=>createCanvas(width,height),getFileSystemManager:()=>({readFile(o){
  const b=o.filePath==='visible'?visible:blank
  o.success({data:Uint8Array.from(b.subarray(o.position,o.length?o.position+o.length:undefined)).buffer})
 }})}
 const r=await ingest({tempFilePath:'visible'},'u',false,{tmp:async c=>{assert.equal(c.getContext('2d').getImageData(0,0,1,1).data[3],255);return 'poster'}})
 assert.equal(r.duration,.2)
 await assert.rejects(ingest({tempFilePath:'blank'},'u',false,{}),/无可见画面/)
})

test('task cancellation and native non-settling decoder wait are bounded; late result is ignored',async()=>{
 const T=require('../client/media/task')
 let active=true,late
 const p=T.wait(new Promise(r=>late=r),1000,'读取素材',()=>active)
 active=false;await assert.rejects(p,/已取消/);late(1)
 await assert.rejects(T.wait(new Promise(()=>{}),15,'模拟解码'),/模拟解码超时/)
})

test('unified importer recognizes animated WebP without pretending it is a still; ordinary GIF stays automatic',async()=>{
 const {detect,ingest}=require('../client/media/motion')
 const b=Buffer.alloc(32);b.write('RIFF',0);b.write('WEBP',8);b.write('VP8X',12);b[20]=2
 assert.equal(detect(b),'animated-webp');b[20]=0;assert.equal(detect(b),'image');b[20]=2
 global.wx={getFileSystemManager:()=>({readFile(o){o.success({data:Uint8Array.from(b).buffer})}})}
 await assert.rejects(ingest({tempFilePath:'native.webp',size:b.length},'u',false,{}),/暂不支持动态 WebP/)
})

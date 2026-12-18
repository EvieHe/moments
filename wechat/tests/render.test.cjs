const assert=require('node:assert/strict'),test=require('node:test'),fs=require('fs')
const {createCanvas,loadImage}=require('@napi-rs/canvas')
const S=require('../client/core/session'),G=require('../client/core/geometry')
const M=require('../client/media/store'),draw=require('../client/render/draw')
const paths=require('../client/core/paths')
const os=require('os'),path=require('path')
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'m33-art-'))
global.wx={env:{USER_DATA_PATH:dir},getFileSystemManager:()=>({writeFileSync:(p,b)=>fs.writeFileSync(p,Buffer.from(b))}),base64ToArrayBuffer:s=>Uint8Array.from(Buffer.from(s,'base64')).buffer}
test.after(()=>fs.rmSync(dir,{recursive:true,force:true}))
function canvas(w,h){
 const c=createCanvas(w,h)
 c.createImage=()=>{const o={};Object.defineProperty(o,'src',{set(src){loadImage(fs.readFileSync(src.startsWith('/art/')?'client'+src:src)).then(i=>{o.img=i;o.onload()},e=>o.onerror(e))}});return o}
 return c
}
test('13 complete native recipes, deterministic exports and genuine motion',async()=>{
 const s=S.empty(),store=M.makeStore()
 for(const t of G.templates){
  const c=canvas(1080,1920),w=S.work(s,t.id)
  const m=await store.prepare(c,s,w)
  const image=m.image
  m.image=k=>image(k).img
  m.sample=k=>({image:m.image(k)})
  draw(c,w,m,0,true)
  const png=c.toBuffer('image/png')
  assert.ok(png.length>20000)
  if(process.env.REVIEW)fs.writeFileSync(process.env.REVIEW+'/'+t.id+'.png',png)
  draw(c,w,m,180,false,-1,true)
  assert.notDeepEqual(c.toBuffer('image/png'),png)
  draw(c,w,m,0,true)
  assert.deepEqual(c.toBuffer('image/png'),png)
 }
})

test('fullscreen uses all viewport pixels, preserves core layout and restores canonical output for all recipes',async()=>{
 const s=S.empty(),store=M.makeStore()
 for(const t of G.templates){
  const c=canvas(360,640),w=S.work(s,t.id),m=await store.prepare(c,s,w)
  const image=m.image;m.image=k=>image(k).img;m.sample=k=>({image:m.image(k)})
  draw(c,w,m,0,true)
  const baseline=c.getContext('2d').getImageData(0,0,360,640).data
  for(const [width,height] of [[360,640],[360,800],[430,932],[800,640]]){
   c.width=width;c.height=height;draw(c,w,m,0,true,-1,false,undefined,true)
   const pixels=c.getContext('2d').getImageData(0,0,width,height).data
   let transparent=0
   for(let i=3;i<pixels.length;i+=4)if(pixels[i]<250)transparent++
   assert.equal(transparent,0,'template '+t.id+' '+width+'x'+height+' transparent seam')
   if(width===360&&height===800&&t.id===11){
    // The ocean is a continuous photograph, recropped as a background.
    // All 30 independent foreground image centres retain their coordinates.
    const core=c.getContext('2d').getImageData(0,80,360,640).data
    for(const b of G.boxes(t.id)){const x=Math.round(b.x*.6),y=Math.round((b.y+G.Y)*.6),i=(y*360+x)*4
     assert.deepEqual(Array.from(core.slice(i,i+4)),Array.from(baseline.slice(i,i+4)))}
   }else if(width===360&&height===800){
    const core=c.getContext('2d').getImageData(0,80,360,640).data
    let deviation=0,opaque=0
    // A translucent paper edge is deliberately composited on the full
    // background; compare opaque content independently of that alpha.
    for(let i=0;i<core.length;i+=4)if(baseline[i+3]===255){opaque+=3;for(let k=0;k<3;k++)if(Math.abs(core[i+k]-baseline[i+k])>2)deviation++}
    assert.ok(deviation/opaque<.003,'template '+t.id+' core changed '+deviation)
   }
   if(process.env.REVIEW&&width===360&&height===800)fs.writeFileSync(process.env.REVIEW+'/full-'+t.id+'.png',c.toBuffer('image/png'))
  }
  c.width=360;c.height=640;draw(c,w,m,0,true)
  assert.deepEqual(c.getContext('2d').getImageData(0,0,360,640).data,baseline)
 }
})
test('photo extension reveals source pixels at native scale, reflects only past image bounds',()=>{
 const F=require('../client/render/frame')
 const source=createCanvas(6,10),a=source.getContext('2d')
 for(let y=0;y<10;y++){a.fillStyle='rgb('+y*20+',0,0)';a.fillRect(0,y,6,1)}
 const target=createCanvas(6,14),c=target.getContext('2d')
 F.extend(c,source,[0,0,6,10],[0,2,6,10],[0,0,6,14])
 const reds=Array.from({length:14},(_,y)=>c.getImageData(3,y,1,1).data[0])
 assert.deepEqual(reds,[20,0,0,20,40,60,80,100,120,140,160,180,180,160])
})

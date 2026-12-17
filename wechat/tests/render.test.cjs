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

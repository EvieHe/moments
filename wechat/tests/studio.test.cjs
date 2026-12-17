const test=require('node:test'),assert=require('node:assert/strict'),fs=require('fs'),os=require('os'),path=require('path')
const {createCanvas,Image}=require('@napi-rs/canvas')
const sharp=require('sharp')
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'moments-'))
function cv(w,h){
 const c=createCanvas(w,h)
 c.createImage=()=>{
  const i=new Image(),d=Object.getOwnPropertyDescriptor(Image.prototype,'src')
  Object.defineProperty(i,'src',{set(v){d.set.call(this,fs.readFileSync(v.startsWith('/art/')?'client'+v:v))}})
  return i
 }
 c.requestAnimationFrame=()=>1;c.cancelAnimationFrame=()=>{}
 return c
}
let page,serial=0
const storage=new Map()
global.Page=p=>{page=p;p.setData=v=>Object.assign(p.data,v)}
global.wx={
 getStorageSync:k=>storage.get(k),setStorageSync:(k,v)=>storage.set(k,v),
 getWindowInfo:()=>({windowWidth:390,windowHeight:844,screenHeight:844,safeArea:{bottom:810}}),
 getMenuButtonBoundingClientRect:()=>({top:48,left:291}),
 createOffscreenCanvas:({width,height})=>cv(width,height),env:{USER_DATA_PATH:dir},
 getFileSystemManager:()=>({
  accessSync:p=>fs.accessSync(p),mkdirSync:(p,recursive)=>fs.mkdirSync(p,{recursive}),copyFileSync:(a,b)=>fs.copyFileSync(a,b),unlinkSync:p=>fs.unlinkSync(p),readdirSync:p=>fs.readdirSync(p),
  readFile({filePath,success,position,length}){const b=fs.readFileSync(filePath.startsWith('art/')?'client/'+filePath:filePath)
   success({data:Uint8Array.from(b.subarray(position,length?position+length:undefined)).buffer})},
  writeFileSync:(p,b)=>fs.writeFileSync(p,Buffer.from(b))
 }),
 base64ToArrayBuffer:s=>Uint8Array.from(Buffer.from(s,'base64')).buffer,
 canvasToTempFilePath({canvas,success}){const p=dir+'/tmp'+(++serial)+'.png';fs.writeFileSync(p,canvas.toBuffer('image/png'));success({tempFilePath:p})},
 getImageInfo:({success})=>success({width:300,height:300,type:'webp'}),
 getAppBaseInfo:()=>({SDKVersion:'3.7.0'}),
 requirePrivacyAuthorize:()=>{throw Error('separate privacy probe must not gate the protected chooser')},
 chooseMedia:({count,success})=>{assert(count<=9);return success({tempFiles:Array.from({length:count},()=>({tempFilePath:'client'+require('../client/core/paths').x35,fileType:'image'}))})}
}
require('../client/pages/studio')
const S=require('../client/core/session'),M=require('../client/media/store')
const {output}=require('../client/media/output')
test('page controllers: 9+9+9+9 imports into reusable library and 30-slot work, independent draft, cut review, editing, guest reset, PNG and GIF',async t=>{
 const p=page;p.onLoad({});p.rows=[0,1,2].map(key=>({key,d:key-1,cv:cv(360,640)}))
 p.output=cv(1,1)
 t.after(()=>p.onUnload())
 await p.build();assert(!p.data.broken)
 p.pick();assert.equal(p.keys.length,0);p.toggleSamples();assert(p.keys.length>0);p.toggleSamples();assert.equal(p.keys.length,0);p.close()
 S.focus(p.s,10);await p.build();p.pick();await p.album();await p.album();await p.album();await p.album()
 assert.equal(p.s.pool.length,36);assert.equal(p.chosen.length,30)
 await p.accept();await p.build();assert.equal(S.summary(p.s,p.center().w).sample,0)
 S.focus(p.s,1);await p.build();p.pick()
 for(const i of [0,1,2])p.choose({currentTarget:{dataset:{i}}})
 await p.accept();await p.build()
 assert.deepEqual(p.center().w.p.map(o=>o.k),p.s.pool.slice(0,3).reverse())
 p.edit();p.center().w.p[0].z=2;p.cancelEdit();await p.build();assert.equal(p.center().w.p[0].z,1)
 p.edit();p.center().w.p[0].z=1.5;p.doneEdit();await p.build()
 S.focus(p.s,5);await p.build();p.pick();p.examples();await p.accept();assert.equal(p.review.length,12);await p.accept();await p.build()
 S.focus(p.s,1);await p.build();assert.equal(p.center().w.p[0].z,1.5)
 const png=await output(p,p.center().w,'png',()=>{},()=>true)
 assert.equal((await sharp(png).metadata()).height,1920)
 p.receive();await p.build();p.same();await p.build()
 assert.equal(p.s.pool.length,0);assert.equal(S.current(p.s).id,1)
 p.close();p.back();await p.build();p.back();await p.build()
 assert.equal(p.s.pool.length,36)
 const w=S.assign(S.work(p.s,5),['frost'],0)
 const file=await output(p,w,'gif',()=>{},()=>true)
 const meta=await sharp(file,{animated:true}).metadata()
 assert.equal(meta.pages,65);assert.equal(meta.width,450);assert.equal(meta.pageHeight,800)
 if(process.env.REVIEW)fs.copyFileSync(file,process.env.REVIEW+'/frost.gif')
})
test('cold Page.onReady paints real default assets and exports with no side or encoder nodes',async t=>{
 storage.clear()
 const p=require('../client/pages/createStudio')()
 const main=cv(1,1),out=cv(1,1)
 const queries=[]
 wx.createSelectorQuery=()=>{
  const ids=[]
  return {select(id){ids.push(id);return this},fields(){},exec(cb){
   queries.push(ids);cb(ids.map(id=>id==='#cv1'?{node:main}:id==='#output'?{node:out}:null))
  }}
 }
 p.setData=(patch,done)=>{Object.assign(p.data,patch);done?.()}
 p.onLoad({})
 t.after(()=>p.onUnload())
 await p.onReady()
 assert.equal(p.data.loading,false);assert.equal(p.data.broken,false)
 assert.ok(main.toBuffer('image/png').length>20000)
 assert.deepEqual(queries,[['#cv1','#cv0','#cv2']])
 await p.mountExport(false)
 assert.equal(p.output,out);assert.deepEqual(queries[1],['#output'])
})

test.after(()=>fs.rmSync(dir,{recursive:true,force:true}))

test('full view keeps preview/export logical geometry on tall and wide screens',()=>{
 const deck=require('../client/pages/deck')
 for(const [width,height] of [[390,844],[800,600]]){
  const page={width,height,size:250,top:60,bottom:20,data:{full:true},rows:[{key:0,d:0}],setData(v){Object.assign(this.data,v)}}
  deck.arrange.call(page)
  const style=page.data.cards[0].style
  const w=Number(style.match(/width:([\d.]+)px/)[1]),h=Number(style.match(/height:([\d.]+)px/)[1])
  assert.ok(Math.abs(h/w-16/9)<1e-9);assert(w<=width&&h<=height+1e-7)
 }
})

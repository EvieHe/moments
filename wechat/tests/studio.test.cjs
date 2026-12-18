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
 assert.equal(p.chosen.length,0);assert.deepEqual(p.center().w.p.map(x=>x.k),require('../client/core/geometry').templates[1].keys)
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
 assert.equal(meta.pages,65);assert.equal(meta.width,720);assert.equal(meta.pageHeight,1280)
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

test('fullscreen fills screen for local works; flattened received video preserves frame',()=>{
 const deck=require('../client/pages/deck'),F=require('../client/render/frame')
 for(const [width,height] of [[390,844],[430,932],[360,640],[800,600]]){
  const page={...deck,width,height,size:250,top:60,bottom:20,data:{full:true},rows:[{key:0,d:0}],setData(v){Object.assign(this.data,v)}}
  const dimensions=()=>{
   const style=page.data.cards[0].style
   return [Number(style.match(/width:([\d.]+)px/)[1]),Number(style.match(/height:([\d.]+)px/)[1])]
  }
  page.arrange();assert.deepEqual(dimensions(),[width,height]);assert.match(page.data.cards[0].style,/left:0px;top:0px;/)
  const size=F.surfaceSize(width,height,720)
  assert.ok(size.width*size.height<=720*1280+1280)
  const v=F.viewport(width,height)
  assert.ok(v.w>=600-1e-8&&v.h>=3200/3-1e-8)
  page.data.remoteMode=true;page.arrange();const [w,h]=dimensions()
  assert.ok(Math.abs(h/w-16/9)<1e-9);assert(w<=width&&h<=height+1e-7)
 }
})

test('completed work navigation, tap controls and editing do not overwrite template draft',async t=>{
 storage.clear()
 const p=require('../client/pages/createStudio')()
 p.setData=(patch,done)=>{Object.assign(p.data,patch);done?.()}
 p.onLoad({});p.rows=[0,1,2].map(key=>({key,d:key-1,cv:cv(360,640)}));t.after(()=>p.onUnload())
 await p.build();await p.openWorks();assert.equal(p.data.worksEmpty,true);await p.closeWorks()
 p.pick();await p.album();await p.build()
 const w=S.copy(p.center().w)
 const first=p.commitWork(w);w.p[0].z=1.6;const second=p.commitWork(w)
 assert.notEqual(first.id,second.id)
 const draft=S.copy(S.work(p.s))
 await p.openWorks();assert(p.data.full);assert(!p.data.workControls)
 p.start({touches:[{clientX:180,clientY:400}]})
 p.end({changedTouches:[{clientX:180,clientY:400}]})
 assert(p.data.workControls)
 p.start({touches:[{clientX:180,clientY:400}]});p.end({changedTouches:[{clientX:180,clientY:400}]});assert(!p.data.workControls)
 assert.equal(p.center().w.p[0].z,1.6)
 await p.turnWork(1);assert.equal(p.center().w.p[0].z,1)
 p.edit();p.center().w.p[0].z=3;p.cancelEdit();await p.build();assert.equal(p.center().w.p[0].z,1)
 p.edit();p.center().w.p[0].z=2;p.doneEdit();await p.build()
 assert.equal(p.localState.works.find(e=>e.id===first.id).work.p[0].z,2)
 await p.closeWorks();assert.deepEqual(S.work(p.s),draft)
 assert(!p.data.worksMode)
 p.downloads();assert.equal(p.data.sheet,'export');p.close()
 p.receive();await p.build();assert.equal(p.data.full,true);assert.equal(p.data.workControls,false)
})

test('save commits local work before native album permission; retry reuses generated image and clears progress',async t=>{
 storage.clear()
 const p=require('../client/pages/createStudio')()
 p.setData=(patch,done)=>{Object.assign(p.data,patch);done?.()}
 p.onLoad({});p.rows=[0,1,2].map(key=>({key,d:key-1,cv:cv(360,640)}));t.after(()=>p.onUnload())
 const privacy=wx.requirePrivacyAuthorize,album=wx.saveImageToPhotosAlbum
 t.after(()=>{wx.requirePrivacyAuthorize=privacy;wx.saveImageToPhotosAlbum=album})
 await p.build();p.pick();await p.album();await p.build()
 let generated=0,saved=0
 p.mountExport=async()=>{generated++;p.output=cv(1,1)}
 wx.requirePrivacyAuthorize=({success})=>success({})
 wx.saveImageToPhotosAlbum=({success,fail,filePath})=>{
  assert.equal(p.data.sheet,'');assert.equal(p.localState.works.length,1);assert.ok(fs.existsSync(filePath))
  if(++saved===1)fail({errMsg:'auth deny'});else success({})
 }
 await p.save('png');assert.equal(p.localState.works.length,1);assert.equal(p.exporting,false);assert.equal(p.data.sheet,'export');assert.match(p.data.hint,/可重试/)
 await p.save('png');assert.equal(p.localState.works.length,1);assert.equal(generated,1);assert.equal(saved,2)
 assert.match(p.data.notice,/已保存到我的作品和相册/)
})

test('failed preview motion is disclosed and keeps a real poster; dynamic export refuses fake motion',async t=>{
 const p=require('../client/pages/createStudio')(),c=cv(360,640),s=S.empty()
 const path='client'+require('../client/core/paths').x35
 S.append(s,[{key:'u-video',path:'unavailable.mov',proxy:path,motion:'video',duration:2}])
 const w=S.assign(S.work(s,0),['u-video'],-1)
 const store=M.makeStore()
 const media=await store.prepare(c,s,w,false,true)
 assert.deepEqual(media.issues,['u-video']);assert.ok(media.image('u-video'))
 assert.equal(media.sample('u-video',100).image,media.image('u-video'))
 await assert.rejects(store.prepare(c,s,w,true,true),/动态素材|createVideoDecoder/)
})

test('my works persists independent snapshots, deleting final work clears visible cards; library is untouched',async t=>{
 storage.clear()
 const p=require('../client/pages/createStudio')()
 p.setData=(patch,done)=>{Object.assign(p.data,patch);done?.()}
 p.onLoad({});p.rows=[0,1,2].map(key=>({key,d:key-1,cv:cv(360,640)}));t.after(()=>p.onUnload())
 await p.build()
 p.downloads();assert.equal(p.data.sheet,'');assert.match(p.data.notice,/个人素材/)
 p.pick();await p.album();await p.build()
 const w=S.copy(p.center().w),entry=p.commitWork(w),count=p.localState.pool.length
 const restored=require('../client/core/library').restore().state
 assert.equal(restored.works[0].id,entry.id);assert.deepEqual(restored.works[0].work,w)
 await p.openWorks()
 assert.equal(p.center().frameKey,'390x844');assert.ok(Math.abs(p.center().cv.height/p.center().cv.width-844/390)<.02)
 const old=wx.showModal;wx.showModal=({success})=>success({confirm:true});t.after(()=>wx.showModal=old)
 await p.deleteLocalWork()
 assert.equal(p.data.worksEmpty,true);assert.equal(p.localState.pool.length,count)
 assert.ok(p.data.cards.every(c=>c.style.includes('opacity:0;')))
 await p.closeWorks();assert.deepEqual(p.center().w,w);assert.equal(p.localState.works.length,0);assert.equal(p.center().cv.height/p.center().cv.width,16/9)
 assert.equal(require('../client/core/library').restore().state.works.length,0)
})

test('first-use loop: authentic Moments GIF export → native chooser adapter → persistent asset → distinct preview pixels and re-export',async t=>{
 storage.clear()
 const p=require('../client/pages/createStudio')()
 p.setData=(patch,done)=>{Object.assign(p.data,patch);done?.()}
 p.onLoad({});p.rows=[0,1,2].map(key=>({key,d:key-1,cv:cv(360,640)}));t.after(()=>p.onUnload())
 const choose=wx.chooseMedia;t.after(()=>wx.chooseMedia=choose)
 await p.build()
 const effect=S.assign(S.work(p.s,5),['frost'],0)
 const gifPath=await output({...p,output:cv(1,1)},effect,'gif',()=>{},()=>true)
 wx.chooseMedia=({success})=>success({tempFiles:[{tempFilePath:gifPath,fileType:'image',size:fs.statSync(gifPath).size}]})
 p.pick();await p.album();await p.motionTask
 const key=p.center().w.p[0].k,a=p.s.assets[key]
 assert.equal(a.motion,'gif');assert(a.duration>=5)
 assert.equal(p.data.picker,false)
 const r=p.center(),m=r.media
 assert.deepEqual(m.issues,[])
 assert.notDeepEqual(m.sample(key,0).rect,m.sample(key,1100).rect)
 p.paint(r,0,false);const first=r.cv.toBuffer('image/png')
 p.paint(r,1100,false);assert.notDeepEqual(r.cv.toBuffer('image/png'),first)
 const saved=p.commitWork(r.w)
 const state=require('../client/core/library').restore().state;assert.equal(state.assets[key].motion,'gif');assert.equal(state.works[0].id,saved.id)
 const reexport=await output({...p,output:cv(1,1)},r.w,'gif',()=>{},()=>true)
 const meta=await sharp(reexport,{animated:true}).metadata();assert(meta.pages>40)
})

test('cancel while preparing dynamic export immediately unlocks navigation; stale task cannot change current UI',async t=>{
 storage.clear()
 const p=require('../client/pages/createStudio')()
 p.setData=(patch,done)=>{Object.assign(p.data,patch);done?.()}
 p.onLoad({});p.rows=[0,1,2].map(key=>({key,d:key-1,cv:cv(360,640)}));t.after(()=>p.onUnload())
 await p.build();p.pick();await p.album();await p.build()
 const prepare=p.store.prepare.bind(p.store)
 let entered,late;const started=new Promise(r=>entered=r)
 p.store.prepare=(c,s,w,high,...rest)=>high?new Promise(r=>{late=r;entered()}):prepare(c,s,w,high,...rest)
 p.mountExport=async()=>{p.output=cv(1,1)}
 const pending=p.save('gif');await started
 assert.equal(p.exporting,true);assert.equal(p.data.percent,5)
 p.close()
 assert.equal(p.exporting,false);assert.equal(p.data.sheet,'')
 await p.openWorks();assert(p.data.worksMode);assert(p.data.full)
 await pending;late({})
 assert(p.data.worksMode);assert.equal(p.data.sheet,'');assert.equal(p.exporting,false)
 await p.closeWorks();assert(!p.data.worksMode)
})

test('gesture-driven full-screen work navigation previews adjacent saved snapshot, cancels and commits without template overwrite',async t=>{
 storage.clear()
 const p=require('../client/pages/createStudio')()
 p.setData=(patch,done)=>{Object.assign(p.data,patch);done?.()}
 p.onLoad({});p.rows=[0,1,2].map(key=>({key,d:key-1,cv:cv(360,640)}));t.after(()=>p.onUnload())
 await p.build();p.pick();await p.album();await p.build()
 const w=S.copy(p.center().w),a=p.commitWork(w);w.p[0].z=1.6;const b=p.commitWork(w)
 await p.openWorks();await p.previews;assert.equal(p.workId,b.id);assert(p.sideReady(1))
 const touch=x=>({clientX:x,clientY:400})
 p.start({touches:[touch(260)]});p.lastDrag=0;p.move({touches:[touch(120)]})
 const next=p.rows.find(r=>r.d===1)
 assert(!p.data.cards[next.key].style.includes('opacity:0;'));assert.notEqual(next.key,p.center().key)
 p.cancelTouch();assert.equal(p.workId,b.id);assert(p.data.cards[next.key].style.includes('opacity:0;'))
 p.start({touches:[touch(260)]});p.lastDrag=0;p.move({touches:[touch(120)]})
 await p.end({changedTouches:[touch(120)]})
 assert.equal(p.workId,a.id);assert.equal(p.center().key,next.key);assert.equal(p.center().w.p[0].z,1)
 assert.match(p.data.cards.find(r=>r.main).style,/translate3d\(0px,0px,0px\) scale\(1\)/)
 await p.closeWorks();assert(!p.data.worksMode)
})

test('video-only native selector does not commit an image returned in place of a video',async t=>{
 storage.clear()
 const p=require('../client/pages/createStudio')()
 p.setData=(patch,done)=>{Object.assign(p.data,patch);done?.()}
 p.onLoad({});p.rows=[0,1,2].map(key=>({key,d:key-1,cv:cv(360,640)}));t.after(()=>p.onUnload())
 const previous=wx.chooseMedia;t.after(()=>wx.chooseMedia=previous)
 await p.build()
 const image='client'+require('../client/core/paths').x35,initial=S.copy(p.center().w)
 wx.chooseMedia=({success,mediaType})=>{assert.deepEqual(mediaType,['video']);success({tempFiles:[{tempFilePath:image,fileType:'image'}]})}
 p.pick();await p.videos()
 assert.equal(p.s.pool.length,0);assert.deepEqual(p.center().w,initial);assert.equal(p.processing,false)
 assert.match(p.data.notice,/未取得视频/)
})

test('GIF export starts at fully composed opacity and remains within the import decode budget',async()=>{
 const s=S.empty(),w=S.work(s,0),c=cv(720,1280),store=M.makeStore(),media=await store.prepare(c,s,w,true,true)
 require('../client/render/draw')(c,w,media,0,false,-1,false)
 const expected=Buffer.from(c.getContext('2d').getImageData(0,0,720,1280).data)
 const file=await output({output:c,store,s},w,'gif',()=>{},()=>true)
 const meta=await sharp(file,{animated:true}).metadata()
 assert.equal(meta.width,720);assert.equal(meta.pageHeight,1280);assert(meta.pages*720*1280<=65000000)
 const first=await sharp(file,{pages:1}).ensureAlpha().raw().toBuffer()
 let error=0,n=0
 for(let i=0;i<first.length;i+=64){for(let j=0;j<3;j++){error+=Math.abs(first[i+j]-expected[i+j]);n++}}
 assert(error/n<18,'first frame visually differs from the fully composed work')
})

test('original GIF file fallback after known album conversion; cancel keeps pool and draft intact',async t=>{
 storage.clear()
 const p=require('../client/pages/createStudio')()
 p.setData=(patch,done)=>{Object.assign(p.data,patch);done?.()}
 p.onLoad({});p.rows=[0,1,2].map(key=>({key,d:key-1,cv:cv(360,640)}));t.after(()=>p.onUnload())
 const previous={chooseMedia:wx.chooseMedia,chooseMessageFile:wx.chooseMessageFile,showModal:wx.showModal}
 t.after(()=>Object.assign(wx,previous))
 await p.build()
 const image='client'+require('../client/core/paths').x35,initial=S.copy(p.center().w)
 wx.chooseMedia=({success,mediaType})=>{assert.deepEqual(mediaType,['image','video']);success({tempFiles:[{tempFilePath:image,fileType:'image',name:'photo.gif'}]})}
 let confirm=false
 wx.showModal=({success,title,confirmText,cancelText})=>{
  assert.equal(title,'未取得动图原件');assert(confirmText.length<=4);assert(cancelText.length<=4)
  success({confirm,cancel:!confirm})
 }
 wx.chooseMessageFile=({success,extension})=>{
  assert(extension.includes('gif'));assert(extension.includes('mp4'));assert(!extension.includes('livp'))
  success({tempFiles:[{path:'client/art/sampleGif.gif',name:'sampleGif.gif',size:95557}]})
 }
 p.pick();await p.album();assert.equal(p.s.pool.length,0);assert.deepEqual(p.center().w,initial)
 confirm=true;await p.album();await p.motionTask
 assert.equal(p.s.pool.length,1)
 const k=p.s.pool[0];assert.equal(p.s.assets[k].motion,'gif')
 assert.notDeepEqual(p.center().media.sample(k,0).rect,p.center().media.sample(k,650).rect)
})

test('standard three-second video: picker → animated composition → fullscreen → persistent work → GIF export',async t=>{
 storage.clear()
 const p=require('../client/pages/createStudio')()
 p.setData=(patch,done)=>{Object.assign(p.data,patch);done?.()}
 p.onLoad({});p.rows=[0,1,2].map(key=>({key,d:key-1,cv:cv(360,640)}));t.after(()=>p.onUnload())
 const previous={chooseMedia:wx.chooseMedia,createVideoDecoder:wx.createVideoDecoder,getVideoInfo:wx.getVideoInfo}
 t.after(()=>Object.assign(wx,previous))
 const file=dir+'/standard-short.mp4',exec=require('node:child_process').execFileSync
 exec('ffmpeg',['-v','error','-f','lavfi','-i','testsrc2=size=64x96:rate=10','-t','3','-c:v','libx264','-threads','1','-pix_fmt','yuv420p',file])
 const pixels=exec('ffmpeg',['-v','error','-i',file,'-f','rawvideo','-pix_fmt','rgba','pipe:1'])
 wx.chooseMedia=({success,mediaType})=>{assert.deepEqual(mediaType,['video']);success({tempFiles:[{tempFilePath:file,fileType:'video',size:fs.statSync(file).size}]})}
 wx.getVideoInfo=({success})=>success({duration:3,width:64,height:96,orientation:'up'})
 wx.createVideoDecoder=()=>{let i=0,ended;return {on(n,f){if(n==='ended')ended=f},start:async()=>{},stop:async()=>{},remove(){},getFrameData(){if(i===30){ended?.();return null};const size=64*96*4;const r={width:64,height:96,pkPts:i*100,data:Uint8Array.from(pixels.subarray(i*size,(i+1)*size)).buffer};i++;return r}}}
 await p.build();p.pick();await p.videos();await p.motionTask
 const r=p.center(),key=r.w.p[0].k
 assert.equal(p.s.assets[key].motion,'video');assert.equal(p.s.assets[key].tag,'视频');assert.deepEqual(r.media.issues,[])
 assert.notDeepEqual(r.media.sample(key,0).rect,r.media.sample(key,1400).rect)
 p.expand();assert.equal(p.data.full,true)
 p.paint(r,0,false);const before=r.cv.toBuffer('image/png')
 p.paint(r,1400,false);assert.notDeepEqual(before,r.cv.toBuffer('image/png'))
 p.expand();const saved=p.commitWork(r.w),state=require('../client/core/library').restore().state
 assert.equal(state.works[0].id,saved.id);assert.equal(state.assets[key].motion,'video')
 const exported=await output({...p,output:cv(1,1)},r.w,'gif',()=>{},()=>true)
 const meta=await sharp(exported,{animated:true}).metadata()
 assert.equal(meta.width,720);assert.equal(meta.pageHeight,1280);assert(meta.pages>=50)
})

test('explicit GIF chooser catches anonymous flattened photo, then imports authentic file; fullscreen and reopen keep the animation',async t=>{
 storage.clear()
 const p=require('../client/pages/createStudio')()
 p.setData=(patch,done)=>{Object.assign(p.data,patch);done?.()}
 p.onLoad({});p.rows=[0,1,2].map(key=>({key,d:key-1,cv:cv(360,640)}));t.after(()=>p.onUnload())
 const previous={chooseMedia:wx.chooseMedia,chooseMessageFile:wx.chooseMessageFile,showModal:wx.showModal}
 t.after(()=>Object.assign(wx,previous))
 const image='client'+require('../client/core/paths').x35
 wx.chooseMedia=({success,mediaType})=>{assert.deepEqual(mediaType,['image']);success({tempFiles:[{tempFilePath:image,fileType:'image'}]})}
 wx.showModal=({success,title})=>{assert.equal(title,'未取得动图原件');success({confirm:true})}
 wx.chooseMessageFile=({success})=>success({tempFiles:[{path:'client/art/sampleGif.gif',name:'sampleGif.gif',size:95557}]})
 await p.build();p.pick();await p.gifs();await p.motionTask
 const r=p.center(),k=r.w.p[0].k,m=r.media
 assert.equal(p.s.assets[k].motion,'gif');assert.equal(p.s.pool.length,1)
 assert.deepEqual(m.issues,[]);assert.notDeepEqual(m.sample(k,0).rect,m.sample(k,650).rect)
 p.motionMs=650;p.expand();assert(p.data.full);assert(p.motionMs>=650)
 p.onHide();assert.equal(p.raf,null);p.onShow();assert(p.motionMs>=650)
 p.expand()
 const share=wx.showShareImageMenu;t.after(()=>wx.showShareImageMenu=share)
 let sent
 wx.showShareImageMenu=({path,success})=>{sent=path;success()}
 p.mountExport=async()=>{p.output=cv(1,1)}
 await p.save('gif');assert(sent);assert.equal(p.data.sheet,'');assert.equal(p.exporting,false)
 const meta=await sharp(sent,{animated:true}).metadata()
 assert.equal(meta.width,720);assert.equal(meta.pageHeight,1280);assert(meta.pages>1)
 await p.openWorks();await p.motionTask;assert(p.data.full);assert(p.data.worksMode)
 assert.notDeepEqual(p.center().media.sample(k,0).rect,p.center().media.sample(k,650).rect)
})

test('mixed GIF and real MP4 → independent sample pixels → fullscreen → save MP4 via native recorder callback and album adapter',async t=>{
 storage.clear()
 const p=require('../client/pages/createStudio')()
 p.setData=(patch,done)=>{Object.assign(p.data,patch);done?.()}
 p.onLoad({});p.rows=[0,1,2].map(key=>({key,d:key-1,cv:cv(360,640)}));t.after(()=>p.onUnload())
 const names=['chooseMedia','createVideoDecoder','getVideoInfo','createMediaRecorder','requirePrivacyAuthorize','saveVideoToPhotosAlbum']
 const previous=Object.fromEntries(names.map(n=>[n,wx[n]]));t.after(()=>Object.assign(wx,previous))
 const file=dir+'/mixed-input.mp4',out=dir+'/mixed-result.mp4',exec=require('node:child_process').execFileSync
 exec('ffmpeg',['-v','error','-f','lavfi','-i','testsrc2=size=96x64:rate=15','-t','2','-c:v','libx264','-threads','1','-pix_fmt','yuv420p',file])
 const pixels=exec('ffmpeg',['-v','error','-i',file,'-f','rawvideo','-pix_fmt','rgba','pipe:1'])
 wx.chooseMedia=({success})=>success({tempFiles:[{tempFilePath:'client/art/sampleGif.gif',fileType:'image',size:95557},{tempFilePath:file,fileType:'video',size:fs.statSync(file).size}]})
 wx.getVideoInfo=({src,success})=>success(src===out?JSON.parse(exec('ffprobe',['-v','error','-show_streams','-of','json',src])).streams[0]:{duration:2,width:96,height:64,orientation:'up'})
 wx.createVideoDecoder=()=>{let i=0,ended;return {on(n,f){if(n==='ended')ended=f},start:async()=>{},stop:async()=>{},remove(){},getFrameData(){if(i===30){ended?.();return null};const size=96*64*4;const r={width:96,height:64,pkPts:i*1000/15,data:Uint8Array.from(pixels.subarray(i*size,(i+1)*size)).buffer};i++;return r}}}
 await p.build();S.focus(p.s,1);await p.build();p.pick();await p.album();await p.accept();await p.motionTask
 const r=p.center(),[g,v]=p.s.pool
 assert.equal(p.s.assets[g].motion,'gif');assert.equal(p.s.assets[v].motion,'video');assert.deepEqual(r.media.issues,[])
 function sample(k,ms){const f=r.media.sample(k,ms);return Buffer.from(f.image.getContext('2d').getImageData(...f.rect).data)}
 assert.notDeepEqual(sample(g,0),sample(g,700));assert.notDeepEqual(sample(v,0),sample(v,700))
 p.expand();assert(p.data.full);p.paint(r,700,false);p.expand()
 let pending,worker,count=0,saved
 const gl=new Proxy({NO_ERROR:0,getError:()=>0,texImage2D(...a){pending=Buffer.from(a.at(-1))}},{get:(o,k)=>o[k]??(()=>true)})
 p.mountExport=async()=>{p.output=cv(1,1);p.encoder={getContext:()=>gl}}
 wx.createMediaRecorder=(canvas,conf)=>{
  assert.equal(conf.videoBitsPerSecond,3000);assert.equal(conf.width,720);assert.equal(conf.height,1280)
  const events={}
  return {on(k,f){events[k]=f},start(){worker=require('node:child_process').spawn('ffmpeg',['-v','error','-f','rawvideo','-pix_fmt','rgba','-s','720x1280','-r',String(conf.fps),'-i','pipe:0','-c:v','libx264','-threads','2','-preset','veryfast','-pix_fmt','yuv420p',out]);events.start();return Promise.resolve()},
   requestFrame(cb){return new Promise((resolve,reject)=>{pending=null;cb();assert.equal(pending.length,720*1280*4);count++;worker.stdin.write(pending,e=>e?reject(e):resolve())})},
   async stop(){worker.stdin.end();const [code]=await require('node:events').once(worker,'close');if(code)events.error();else events.stop({tempFilePath:out})}}
 }
 wx.requirePrivacyAuthorize=({success})=>success()
 wx.saveVideoToPhotosAlbum=({filePath,success})=>{saved=filePath;success()}
 p.downloads();assert.equal(p.data.format,'mp4');await p.confirmSave()
 assert.equal(saved,out);assert.equal(count,80);assert.equal(p.data.sheet,'');assert(!p.exporting)
 const frames=exec('ffmpeg',['-v','error','-i',out,'-vf','scale=72:128','-pix_fmt','rgba','-f','rawvideo','pipe:1'],{maxBuffer:5e6})
 const size=72*128*4;assert.equal(frames.length,size*80);assert.notDeepEqual(frames.subarray(0,size),frames.subarray(14*size,15*size))
 const stored=require('../client/core/library').restore().state;assert.equal(stored.works.length,1);assert.equal(stored.assets[g].motion,'gif');assert.equal(stored.assets[v].motion,'video')
})

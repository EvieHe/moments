const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs')
const cfg=require('../client/app.json')
const legacy=['pages/home/index','pages/book/index','pages/editor/index','pages/spike/index','pages/index/index']
test('existing QR routes and new studio register independent native pages without a redirect',()=>{
 assert.equal(cfg.pages[0],'pages/studio')
 const pages=[]
 global.Page=p=>pages.push(p)
 for(const p of ['pages/studio',...legacy]){
  assert.ok(cfg.pages.includes(p))
  for(const ext of ['js','wxml','wxss','json'])assert.ok(fs.existsSync('client/'+p+'.'+ext))
  require('../client/'+p)
  const page=pages.at(-1)
  assert.equal(typeof page.onReady,'function')
  assert.equal(typeof page.pick,'function')
  if(p!=='pages/studio')assert.match(fs.readFileSync('client/'+p+'.wxml','utf8'),/src="\.\.\/studio.wxml"/)
 }
 assert.equal(new Set(pages.map(p=>p.data)).size,6)
})
test('unknown cold entry restores only valid moment parameters; never loops',()=>{
 let app;global.App=a=>app=a;require('../client/app')
 const seen=[];global.wx={reLaunch:({url})=>seen.push(url)}
 app.onPageNotFound({path:'old/index',query:{id:'private',t:'99',r:'bad'}})
 const ref='a'.repeat(32)+'.'+'b'.repeat(43)
 app.onPageNotFound({path:'pages/old',query:{t:'0',r:ref,v:'1',book:'private'}})
 app.onPageNotFound({path:'/pages/studio'})
 assert.deepEqual(seen,['/pages/studio','/pages/studio?t=0&r='+ref+'&v=1'])
})
function boot(t,selector){
 const p=require('../client/pages/createStudio')(),storage=new Map()
 global.wx={
  getStorageSync:k=>storage.get(k),setStorageSync:(k,v)=>storage.set(k,v),
  getWindowInfo:()=>({windowWidth:390,windowHeight:844,screenHeight:844,safeArea:{bottom:810}}),
  getMenuButtonBoundingClientRect:()=>({top:48,left:291}),
  createSelectorQuery(){
   const ids=[]
   return {select(id){ids.push(id);return this},fields(){},exec(done){done(selector(ids))}}
  }
 }
 p.setData=(v,cb)=>{Object.assign(p.data,v);cb?.()}
 p.onLoad({})
 t.after(()=>p.onUnload())
 return p
}
const node={getContext:()=>({}),requestAnimationFrame:()=>1,cancelAnimationFrame(){}}
test('cold start: delayed centre, missing sides, no output or GL, swipe and edit remain centred',async t=>{
 let calls=0
 const p=boot(t,ids=>{
  assert.deepEqual(ids,['#cv1','#cv0','#cv2'])
  return ++calls===1?[]:[{node},null,null]
 })
 p.store.prepare=async()=>({})
 p.paint=()=>{}
 await p.onReady()
 assert.equal(calls,2);assert.equal(p.data.loading,false)
 const centered=()=>assert.match(p.data.cards.find(c=>c.main).style,/translate3d\(0px,/)
 centered();await p.turn(1);centered();assert.equal(p.center().w.id,1)
 await p.category({currentTarget:{dataset:{i:2}}});centered();assert.equal(p.data.cat,2)
 p.pick();centered();p.close();centered();p.expand();centered();p.expand();p.edit();centered()
 await assert.rejects(p.mountExport(true),/暂不支持/)
 assert.equal(p.data.broken,false)
})
test('missing canvas is bounded, retry rebinds, preview failures never gate the centre',async t=>{
 let ready=false,attempts=0
 const p=boot(t,()=>{attempts++;return ready?[{node},{node:{...node}},{node:{...node}}]:[]})
 await p.onReady()
 assert.equal(attempts,4);assert.equal(p.data.issue,'C1')
 ready=true
 p.store.prepare=async c=>{if(c!==node)throw Error('side');return {}}
 p.paint=()=>{}
 await p.retryLoad();await p.previews
 assert.equal(p.data.loading,false);assert.equal(p.busy,false)
 assert.equal(p.center().w.id,0)
 p.paint=()=>{throw Error('draw')}
 await p.build()
 assert.equal(p.data.issue,'D1');assert.equal(p.data.loading,true)
})
test('packaged image recovery from relative path and byte fallback, no private path in errors',async()=>{
 const M=require('../client/media/store'),s=require('../client/core/session').empty()
 const seen=[]
 const cv={createImage:()=>({set src(path){seen.push(path);if(path.startsWith('data:'))this.onload();else this.onerror()}})}
 global.wx={getFileSystemManager:()=>({readFileSync:()=> 'AA=='})}
 await M.load(cv,'/art/base0.jpg')
 assert.deepEqual(seen,['/art/base0.jpg','art/base0.jpg','data:image/jpeg;base64,AA=='])
 const paths=require('../client/core/paths')
 for(const k of ['base0','glyphs','x35',...require('../client/core/styles')[0].nodes.map(n=>n.asset).filter(Boolean)])assert.match(paths[k],/\.(jpg|png)$/)
 s.assets.u1={proxy:'wxfile://private'}
 await assert.rejects(M.makeStore().prepare(cv,s,{id:0,p:[{k:'u1'}]}),e=>e.stage==='U1'&&!e.message.includes('private'))
})
test('album parameters bounded for iOS without SDK metadata; privacy/cancel distinguished',async()=>{
 const A=require('../client/media/album')
 global.wx={chooseMedia:()=>{}}
 let args
 const M={call:async(name,opts)=>{assert.equal(name,'chooseMedia');args=opts;return {tempFiles:[]}}}
 await A.choose(M,30,false)
 assert.deepEqual(args,{count:9,mediaType:['image','video'],sourceType:['album'],sizeType:['original']})
 await A.choose(M,3,true);assert.equal(args.count,3);assert.deepEqual(args.mediaType,['image'])
 await A.choose(M,3,false,true);assert.deepEqual(args.mediaType,['video']);assert.deepEqual(args.sourceType,['album'])
 assert(A.cancelled({errMsg:'chooseMedia:fail cancel'}))
 assert.match(A.message({errMsg:'privacy permission denied'}),/I1/)
 assert.match(A.message({errno:112}),/I5/)
 assert.match(A.message({errMsg:'chooseMedia:fail invalid parameter'}),/I3/)
})
test('a missing template pack returns to previous working scene instead of the splash',async t=>{
 const p=boot(t,()=>[{node},null,null])
 p.paint=()=>{}
 p.store.prepare=async(c,s,w)=>{if(w.id!==0)throw Object.assign(Error('part missing'),{stage:'A36'});return {}}
 await p.onReady()
 await p.turn(1)
 assert.equal(p.data.loading,false);assert.equal(p.center().w.id,0)
 assert.match(p.data.notice,/A36/)
})
test('all picker thumbnails and backgrounds point to bundled PNG/JPEG files',()=>{
 const M=require('../client/media/store'),G=require('../client/core/geometry'),s=require('../client/core/session').empty()
 for(const k of [...G.templates.flatMap(t=>t.keys),'frost',...G.templates.map(t=>'wall'+t.id)]){
  const p=M.source(s,k)
  assert.match(p,/\.(png|jpg)$/);assert.ok(fs.existsSync('client'+p),k)
 }
})

test('privacy failure diagnostics preserve the exact native code and read-only consent state',async()=>{
 const A=require('../client/media/album')
 global.wx={getPrivacySetting:()=>{},getAccountInfoSync:()=>({miniProgram:{appId:'wxfixture',envVersion:'trial'}})}
 const M={call:async name=>{assert.equal(name,'getPrivacySetting');return {needAuthorization:true}}}
 const d=await A.details(M,{errno:112,errMsg:'chooseMedia:fail api scope is not declared in the privacy agreement'})
 assert.match(d,/chooseMedia:fail api scope is not declared/)
 assert.match(d,/112/);assert.match(d,/trial/);assert.match(d,/需要用户授权/)
 assert.match(A.message({errMsg:'chooseMedia:fail appid privacy api banned'}),/I6/)
})

test('original GIF file chooser maps real file entry without treating it as video',async()=>{
 const A=require('../client/media/album')
 global.wx={chooseMessageFile:()=>{}}
 const M={call:async(name,opts)=>{
  assert.equal(name,'chooseMessageFile');assert.equal(opts.count,9);assert(opts.extension.includes('gif'));assert(!opts.extension.includes('mov'))
  return {tempFiles:[{name:'motion.GIF',path:'wxfile://fixture',size:10}]}
 }}
 const r=await A.chooseFiles(M,30,true)
 assert.deepEqual(r.tempFiles[0],{name:'motion.GIF',path:'wxfile://fixture',size:10,tempFilePath:'wxfile://fixture',fileType:'image'})
})

test('share payload carries only active work reference; template and expired work cannot expose it',async t=>{
 const p=boot(t,()=>[{node},null,null])
 p.store.prepare=async()=>({});p.paint=()=>{};await p.onReady()
 const ref='a'.repeat(32)+'.'+'b'.repeat(43)
 p.publication={ref,expires:Date.now()+100000,template:0,key:JSON.stringify([p.center().w,p.s.note])}
 p.checkReady();assert(p.data.readyShare)
 assert.equal(p.onShareTimeline().query,'v=1&t=0&r='+ref)
 assert.equal(p.onShareAppMessage({target:{dataset:{kind:'template'}}}).path,'/pages/studio?v=1&t=0')
 p.publication.expires=Date.now()-1
 assert.equal(p.onShareTimeline().query,'v=1&t=0')
 p.data.inbox=true;p.remoteShare={ref,template:3,expires:Date.now()+100000}
 assert.equal(p.onShareAppMessage().path,'/pages/studio?v=1&t=3&r='+ref)
 p.clearRemote();assert(!p.onShareTimeline().query.includes('&r='))
})

test('timeline single-page incoming can render state without creating a Canvas',async t=>{
 const p=boot(t,()=>{throw Error('Canvas must not gate timeline receive')})
 const ref='a'.repeat(32)+'.'+'b'.repeat(43)
 p.incoming=ref;p.data.timelineEntry=true
 let called=0;p.refreshRemote=async()=>{called++}
 await p.onReady()
 assert.equal(called,1);assert.equal(p.data.inbox,true);assert.equal(p.data.remoteMode,true)
 assert.equal(p.binding,false)
})

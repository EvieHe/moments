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

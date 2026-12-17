const test=require('node:test'),assert=require('node:assert/strict')
const {create,config}=require('../server/main.cjs')
const fs=require('node:fs/promises'),path=require('node:path'),os=require('node:os')
const run=require('node:util').promisify(require('node:child_process').execFile)
test('WeChat network adapter → localhost → manual review → guest → revoke',async t=>{
 const root=await fs.mkdtemp(path.join(os.tmpdir(),'moments-api-'))
 const app=await create(config({MOMENTS_DATA:root}))
 t.after(async()=>{await app.close();await fs.rm(root,{recursive:true,force:true})})
 await new Promise(ok=>app.server.listen(0,'127.0.0.1',ok))
 Object.assign(require('../client/config'),{api:'http://127.0.0.1:'+app.server.address().port,fixture:true})
 const cache={}
 global.wx={
  setStorageSync:(k,v)=>cache[k]=v,getStorageSync:k=>cache[k],
  getFileSystemManager:()=>({readFile:async o=>o.success({data:Uint8Array.from(await fs.readFile(o.filePath)).buffer})}),
  request:async o=>{
   try{
    const r=await fetch(o.url,{method:o.method,headers:o.header,body:o.data instanceof ArrayBuffer?o.data:JSON.stringify(o.data)})
    o.success({statusCode:r.status,data:await r.json()})
   }catch(e){o.fail(e)}
  }
 }
 const client=require('../client/core/api')
 const src=path.join(root,'test.mp4')
 await run('ffmpeg',['-v','error','-f','lavfi','-i','testsrc2=size=720x1280:rate=20','-t','1','-c:v','libx264','-threads','2','-preset','ultrafast',src])
 const w=await client.publish(src,{id:11},'给你看十二月','fixture-000000001')
 assert.equal(w.state,'pending')
 const row=await app.db.one('SELECT * FROM works WHERE id=?',w.id)
 await app.review(w.id,row.digest,true)
 const [active]=await client.list()
 const v=await client.resolve(active.ref)
 assert.equal(v.template,11);assert.equal(v.note,'给你看十二月')
 const video=await fetch(v.url)
 assert.equal(video.status,200)
 const b=Buffer.from(await video.arrayBuffer())
 assert.equal(b.toString('ascii',4,8),'ftyp')
 await client.revoke(w.id)
 await assert.rejects(client.resolve(active.ref),e=>e.status===410)
})

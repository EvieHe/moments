const test=require('node:test'),assert=require('node:assert/strict')
const S=require('../client/core/session'),L=require('../client/core/library')
function device(){
 const paths=new Map(),storage=new Map(),fs={
  accessSync(p){if(!paths.has(p))throw Error('missing')},
  mkdirSync(p){paths.set(p,'dir')},
  copyFileSync(a,b){if(!paths.has(a))throw Error('missing');paths.set(b,paths.get(a))},
  unlinkSync(p){paths.delete(p)}
 }
 global.wx={env:{USER_DATA_PATH:'/private'},getFileSystemManager:()=>fs,
  getStorageSync:k=>storage.get(k),setStorageSync:(k,v)=>storage.set(k,v)}
 return {paths,storage,fs}
}
test('original, proxy, live still and derived assets survive app restart; draft and undo are isolated',()=>{
 const {paths}=device()
 for(const p of ['/tmp/original.mov','/tmp/live.jpg','/tmp/proxy.jpg','/tmp/cut.png'])paths.set(p,p)
 const s=S.empty(),a=L.own({key:'u1',path:'/tmp/original.mov',stillPath:'/tmp/live.jpg',proxy:'/tmp/proxy.jpg',motion:'video'}),b=L.own({key:'u2',parent:'u1',sticker:true,personalOrigin:true,path:'/tmp/cut.png',proxy:'/tmp/cut.png'})
 assert.equal(b.path,b.proxy);assert.notEqual(a.path,'/tmp/original.mov')
 S.append(s,[a,b]);S.focus(s,4);S.apply(s,S.assign(S.work(s),['u2'],-1));S.focus(s,8);S.apply(s,S.assign(S.work(s),['u1'],-1))
 L.save(s)
 for(const p of [...paths.keys()])if(p.startsWith('/tmp/'))paths.delete(p)
 const r=L.restore();assert.equal(r.recovered,0);assert.deepEqual(r.state,s)
 S.removeFromPool(r.state,'u1');L.save(r.state);assert.equal(L.restore().state.drafts[8].p[0].k,'u1')
 paths.delete(a.proxy);const broken=L.restore();assert.equal(broken.recovered,1);assert.ok(!broken.state.pool.includes('u1'))
 assert.ok(!broken.state.drafts[8].p.some(p=>p.k==='u1'));assert.equal(broken.state.drafts[4].p[0].k,'u2')
})
test('failed copy does not publish a partially saved asset',()=>{
 const {paths}=device();paths.set('/tmp/a.png',1)
 assert.throws(()=>L.own({key:'a',path:'/tmp/a.png',proxy:'/tmp/missing.png'}))
 assert.deepEqual([...paths.keys()].sort(),['/private/m33-library','/tmp/a.png'])
})
test('remote view cannot overwrite local library; making same starts fresh and only commits recipient work',()=>{
 const {paths}=device();paths.set('/tmp/user.png','private')
 const page=require('../client/pages/createStudio')()
 const own=S.empty(),a=L.own({key:'u1',path:'/tmp/user.png',proxy:'/tmp/user.png'})
 S.append(own,[a]);S.apply(own,S.assign(S.work(own,0),['u1'],-1));L.save(own)
 page.localState=own;page.s=S.empty();page.incoming='remote';page.data={inbox:false,guest:false}
 page.checkpoint();assert.deepEqual(L.restore().state.pool,['u1'])
 page.incoming='';page.data.guest=true;page.s=S.empty();page.checkpoint();assert.deepEqual(L.restore().state.pool,['u1'])
 page.incoming='remote';page.data.guest=true;page.s=page.newCreation();assert.equal(Object.keys(page.s.drafts).length,0);assert.deepEqual(page.s.pool,['u1'])
 S.focus(page.s,1);page.checkpoint();assert.ok(!L.restore().state.drafts[1])
 S.apply(page.s,S.assign(S.work(page.s),['u1'],-1));page.checkpoint(1)
 const r=L.restore().state;assert.ok(r.drafts[0]);assert.ok(r.drafts[1]);assert.equal(r.drafts[1].p.filter(p=>p.k==='u1').length,1)
})

test('completed works are independent of drafts, library removal, each other and process restart',()=>{
 const {paths}=device();paths.set('/tmp/user.png','private')
 const s=S.empty(),a=L.own({key:'u1',path:'/tmp/user.png',proxy:'/tmp/user.png'})
 S.append(s,[a]);const w=S.assign(S.work(s,0),['u1'],-1)
 S.apply(s,w);const first=S.saveWork(s,w,'',null,1)
 assert.equal(S.saveWork(s,w,'',null,2).id,first.id)
 const next=S.copy(w);next.p[0].z=1.7
 const second=S.saveWork(s,next,'',null,3)
 assert.notEqual(first.id,second.id)
 S.reset(s,0);assert.equal(S.work(s,0).p[0].k,'x35');assert.equal(s.works.length,2)
 S.undo(s,0);assert.equal(S.work(s,0).p[0].k,'u1')
 S.removeFromPool(s,'u1');S.reset(s,0);delete s.undo[0];L.save(s)
 const r=L.restore().state
 assert.equal(r.works.length,2);assert.ok(r.assets.u1)
 assert.equal(r.works[0].work.p[0].z,1.7)
 assert.equal(r.works[1].work.p[0].z,1)
 const updated=S.copy(r.works[1].work);updated.p[0].z=2
 S.saveWork(r,updated,'',first.id);assert.equal(r.works[1].work.p[0].z,2)
 S.deleteWork(r,second.id);L.save(r)
 assert.equal(L.restore().state.works.length,1)
 assert.throws(()=>S.saveWork(r,S.work(r,0)),/个人素材/)
})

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
 const s=S.empty(),a=L.own({key:'u1',path:'/tmp/original.mov',stillPath:'/tmp/live.jpg',proxy:'/tmp/proxy.jpg',motion:'video'}),b=L.own({key:'u2',parent:'u1',sticker:true,path:'/tmp/cut.png',proxy:'/tmp/cut.png'})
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

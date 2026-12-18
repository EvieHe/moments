const test=require('node:test'),assert=require('node:assert/strict')
const S=require('../client/core/session'),G=require('../client/core/geometry')
test('13 recipes, 1..30 items, A/B/A independent framing and partial fill',()=>{
 for(let n=1;n<=30;n++){
  const s=S.empty(),pool=Array.from({length:n},(_,i)=>({key:'u'+i}))
  S.append(s,pool.slice(0,20));S.append(s,pool.slice(20))
  for(const t of G.templates){
   S.focus(s,t.id)
   const w=S.assign(S.work(s),s.pool.slice(0,t.keys.length),-1)
   assert.equal(w.p.length,G.boxes(t.id).length)
   assert.equal(S.summary(s,w).sample,Math.max(0,t.keys.length-n))
   assert.equal(S.summary(s,w).unused,Math.max(0,n-t.keys.length))
   w.p[0].z=1.5;S.apply(s,w)
   S.focus(s,(t.id+1)%13);S.focus(s,t.id)
   assert.deepEqual(S.work(s),w);S.undo(s,t.id);assert.equal(S.work(s).p[0].z,1)
  }
  assert.deepEqual(s.pool,pool.map(x=>x.key))
  if(n===30){S.append(s,[{key:'overflow'}]);assert.equal(s.pool.length,31);assert.equal(S.work(s).p.length,G.boxes(S.current(s).id).length)}
 }
})
test('top down torn paper, hit test, cancel and stale callback',()=>{
 const s=S.empty(),w=S.work(s,1)
 assert.deepEqual(S.assign(w,['A','B','C'],-1).p.map(p=>p.k),['C','B','A'])
 for(const [i,b] of G.boxes(1).entries())assert.equal(G.hit(w,b.x,b.y),i)
 const t=S.ticket(),old=t.next();t.next();assert.ok(!t.active(old))
 const p=S.fresh('a');S.fit(p,{w:100,h:100},false,{width:200,height:100},200,0,1)
 assert.equal(p.x,50)
})

test('repeat is explicit; remove pool keeps drafts and undo references intact',()=>{
 const s=S.empty();S.focus(s,5)
 const assets=[{key:'u1'},{key:'u2'}];S.append(s,assets)
 const first=S.assign(S.work(s),s.pool,-1)
 assert.equal(S.summary(s,first).sample,10);assert.equal(S.summary(s,first).repeat,0)
 const filled=S.assign(S.work(s),s.pool,-1,{repeat:true})
 assert.equal(S.summary(s,filled).sample,0);assert.equal(S.summary(s,filled).repeat,10)
 S.apply(s,first);S.apply(s,filled)
 assert.equal(S.removeFromPool(s,'u1'),true)
 assert.deepEqual(s.pool,['u2']);assert.ok(s.assets.u1)
 assert.deepEqual(S.work(s),filled);S.undo(s,5);assert.deepEqual(S.work(s),first)
 assert.equal(S.removeFromPool(s,'missing'),false)
})

test('batch personal fill clears only unused sample slots; no demo leak or lost personal edits',()=>{
 const s=S.empty();S.focus(s,5)
 S.append(s,[{key:'u1'},{key:'u2'}]);const sample=S.work(s)
 const w=S.assign(sample,['u1'],-1,{clearSample:k=>!!k&&!s.assets[k]})
 assert.equal(S.summary(s,w).empty,11);assert.equal(S.summary(s,w).sample,0)
 assert.equal(S.summary(s,w).real,1)
 const withSecond=S.assign(w,['u2'],3)
 const edit=S.assign(withSecond,['u1'],-1,{clearSample:k=>!!k&&!s.assets[k]})
 assert.equal(edit.p[3].k,'u2');assert.equal(S.summary(s,edit).sample,0)
})

test('library supports more than 30 originals; derived stickers and source removal are independent',()=>{
 const s=S.empty();S.append(s,Array.from({length:45},(_,i)=>({key:'u'+i})))
 S.append(s,[{key:'derived',parent:'u0',sticker:true,personalOrigin:true}]);assert.deepEqual(S.stickers(s),['derived'])
 S.append(s,[{key:'derived',parent:'u0',sticker:true,personalOrigin:true}]);assert.equal(s.pool.length,46)
 S.focus(s,4);const w=S.assign(S.work(s),['derived'],-1);w.p[0].z=1.8;S.apply(s,w)
 S.removeFromPool(s,'u0');assert.equal(S.personal(s,'derived'),true)
 const reapplied=S.assign(w,['derived'],-1);assert.equal(reapplied.p.find(p=>p.k==='derived').z,w.p.find(p=>p.k==='derived').z)
 assert.deepEqual(S.work(s),w)
})

test('sample-derived stickers never enter personal publishing or reusable stickers',()=>{
 const s=S.empty()
 S.append(s,[{key:'sampleCut',parent:'c1',sample:true,sticker:true},{key:'rawSheet',sticker:true},{key:'ready',sticker:true,stickerReady:true}])
 assert.equal(S.personal(s,'sampleCut'),false);assert.deepEqual(S.stickers(s),['ready'])
 const w=S.assign(S.work(s,4),['sampleCut'],-1);assert.equal(S.summary(s,w).real,0)
})

test('browsing every recipe uses original samples until explicit personal selection; drafts/reset stay isolated',()=>{
 const s=S.empty()
 S.append(s,[{key:'u1',path:'a'},{key:'u2',path:'b'},{key:'cut',parent:'u1',sticker:true,personalOrigin:true}])
 for(const t of G.templates){
  S.focus(s,t.id)
  const before=JSON.stringify(s),preview=S.previewWork(s)
  assert.equal(JSON.stringify(s),before);assert.deepEqual(preview.p.map(p=>p.k),t.keys)
  assert.equal(S.summary(s,preview).real,0)
 }
 S.focus(s,1)
 const preview=S.assign(S.previewWork(s),['u1','u2'],-1,{clearSample:k=>!S.personal(s,k)})
 S.apply(s,preview);s.drafts[1].p[0].z=2
 S.focus(s,5);assert.equal(S.summary(s,S.previewWork(s)).real,0)
 S.focus(s,1);assert.equal(S.previewWork(s).p[0].z,2)
 S.reset(s,1);assert.deepEqual(S.previewWork(s).p.map(p=>p.k),G.templates[1].keys)
 S.undo(s,1);assert.equal(S.previewWork(s).p[0].z,2)
 const single=S.assign(S.work(S.empty(),1),['u1'],0,{clearSample:k=>!S.personal(s,k)})
 assert.equal(single.p.filter(p=>p.k).length,1)
})

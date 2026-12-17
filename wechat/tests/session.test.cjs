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
   assert.equal(S.summary(s,w).sample,t.stick?0:Math.max(0,t.keys.length-n))
   assert.equal(S.summary(s,w).unused,Math.max(0,n-t.keys.length))
   w.p[0].z=1.5;S.apply(s,w)
   S.focus(s,(t.id+1)%13);S.focus(s,t.id)
   assert.deepEqual(S.work(s),w);S.undo(s,t.id);assert.equal(S.work(s).p[0].z,1)
  }
  assert.deepEqual(s.pool,pool.map(x=>x.key))
  if(n===30)assert.throws(()=>S.append(s,[{key:'overflow'}]))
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

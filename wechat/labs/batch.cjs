// Run AFTER probe.py in repo root. Offline fixtures, no account or user media.
const assert = require('node:assert/strict')
const {createCanvas,loadImage}=require('@napi-rs/canvas')
const fs=require('node:fs'), crypto=require('node:crypto')
const {execFileSync}=require('node:child_process')
const root='lab-out/'
const sha=b=>crypto.createHash('sha256').update(b).digest('hex')
const list=n=>Array.from({length:n},(_,i)=>i)
const catPath=root+'cat.png'
if(!fs.existsSync(catPath)) fs.writeFileSync(catPath,execFileSync('git',['show','1c8ced92db1b36704d1f042f5ef1ba57cd432b7e:docs/assets/calendar-r5/media/cat.png']))
const cat=fs.readFileSync(catPath)
assert.equal(crypto.createHash('sha1').update('blob '+cat.length+'\0').update(cat).digest('hex'),'fae212d2befa8926f05d7cf06c799f06b81545ab')
const sets=[1,3,12,30]
let cases=0, races=0
function plan(pool,k,edits){
 const used=pool.slice(0,k)
 return {shown:used.map(id=>({id,x:edits[k]?.[id]??.5})),reserve:pool.slice(k),missing:Math.max(0,k-pool.length)}
}
for(let n=1;n<=30;n++){
 const pool=list(n),edits={}
 const batches=[pool.slice(0,20),pool.slice(20)].filter(a=>a.length)
 assert.deepEqual(batches.flat(),pool)
 for(const a of sets)for(const b of sets){
  edits[a]={0:.25}
  const frozen=JSON.stringify(plan(pool,a,edits))
  const second=plan(pool,b,edits)
  assert.deepEqual([...second.shown.map(o=>o.id),...second.reserve],pool)
  assert.equal(second.missing,Math.max(0,b-n))
  assert.equal(JSON.stringify(plan(pool,a,edits)),frozen)
  cases++
 }
}
for(let n=1;n<=30;n++){
 const pool=list(n), replies=[],s={session:'s',epoch:0,version:1}
 let screen=null
 for(const k of [30,1,3,12,30]){
   s.epoch++
   const token={...s}
   replies.push(()=>{if(token.session===s.session&&token.epoch===s.epoch&&token.version===s.version)screen=plan(pool,k,{})})
 }
 replies.reverse().forEach(fn=>fn())
 assert.deepEqual(screen,plan(pool,30,{}))
 const saved=JSON.stringify(screen)
 for(const change of [{version:2},{version:1,session:'other'}]){
   Object.assign(s,change);screen=null;replies.forEach(fn=>fn());assert.equal(screen,null);races++
 }
 assert.equal(JSON.parse(saved).shown.length,n)
}
// Delayed moderation, duplicates, expiry and revoke are independent of the client UI.
function review(s,digest,now){
 if(s.state==='pending'&&s.digest===digest&&now<s.expires)s.state='active'
}
function grant(s,now){return s.state==='active'&&now<s.expires?Math.min(now+60,s.expires):null}
for(const order of [['review','revoke','review'],['revoke','review','review']]){
 const s={state:'pending',expires:100,digest:'v1'}
 review(s,'old',0);assert.equal(grant(s,0),null)
 for(const ev of order)if(ev==='review')review(s,'v1',1);else s.state='revoked'
 assert.equal(grant(s,2),null)
}
const e={state:'pending',expires:100,digest:'v1'}
review(e,'v1',100);assert.equal(grant(e,100),null)
console.log(JSON.stringify({cases,races,moderation:'pass',node:process.version,canvas:require('@napi-rs/canvas/package.json').version,cpus:require('os').cpus().length}))
async function run(){
 const sharp=require('sharp')
 const {data,info}=await sharp(root+'control.gif',{animated:true}).ensureAlpha().raw().toBuffer({resolveWithObject:true})
 assert.equal(info.pages,60)
 const original=await Promise.all([cat,root+'noel-01.jpg',root+'noel-05.jpg'].map(b=>loadImage(b)))
 const frames=[]
 for(const i of list(60)){
   const bytes=320*320*4
   frames.push(await loadImage(await sharp(data.subarray(i*bytes,(i+1)*bytes),{raw:{width:320,height:320,channels:4}}).resize(128,128).png().toBuffer()))
 }
 const proxies=[]
 for(const i of list(30)){
   const c=createCanvas(144,144),x=c.getContext('2d'),src=original[i%3]
   const size=Math.min(src.width,src.height)*(1-i/160)
   x.drawImage(src,(src.width-size)/2,(src.height-size)/2,size,size,0,0,144,144)
   proxies.push(c)
 }
 const quant=(a,q)=>+a.slice().sort((a,b)=>a-b)[Math.ceil(q*a.length)-1].toFixed(3)
 for(const n of sets){
  const cols=({1:1,3:3,12:3,30:5})[n],rows=n/cols
  const cw=720/cols,ch=960/rows
  const surface=createCanvas(720,960),ctx=surface.getContext('2d'),base=createCanvas(720,960)
  function background(x){
    x.fillStyle='#1c1d22';x.fillRect(0,0,720,960)
    for(let i=0;i<n;i++){
      const s=Math.min(cw,ch)-8
      x.drawImage(proxies[i],i%cols*cw+(cw-s)/2,Math.floor(i/cols)*ch+(ch-s)/2,s,s)
    }
  }
  background(base.getContext('2d'))
  for(const active of [...new Set([Math.min(n,3),n])]){
   const results=[]
   for(const cached of [false,true]){
    const times=[],hash=crypto.createHash('sha256')
    for(let t=-5;t<60;t++){
     if(process.env.SYNC_STRESS!=='1')await new Promise(resolve=>setImmediate(resolve))
     const start=performance.now()
     if(cached)ctx.drawImage(base,0,0);else background(ctx)
     for(let i=0;i<active;i++){
      const s=Math.min(cw,ch)
      ctx.drawImage(frames[(60+t+i*7)%60],i%cols*cw+(cw-s)/2,Math.floor(i/cols)*ch+(ch-s)/2,s,s)
     }
     const pixels=ctx.getImageData(0,0,720,960).data
     const ms=performance.now()-start
     if(t>=0){times.push(ms);hash.update(pixels)}
    }
    results.push({cached,p50:quant(times,.5),p95:quant(times,.95),hash:hash.digest('hex')})
   }
   assert.equal(results[0].hash,results[1].hash)
   console.log(JSON.stringify({n,active,results}))
  }
 }
 // Report process peak including all fixture preparation and full frame readbacks.
 console.log(JSON.stringify({gif:sha(fs.readFileSync(root+'control.gif')),sharp:sharp.versions.sharp,peakKiBLinux:process.resourceUsage().maxRSS}))
}
run().catch(e=>{console.error(e);process.exitCode=1})

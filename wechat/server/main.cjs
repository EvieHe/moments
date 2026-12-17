const http=require('node:http'),crypto=require('node:crypto'),fs=require('node:fs/promises'),path=require('node:path')
const database=require('./db.cjs'),store=require('./objects.cjs'),clean=require('./sanitize.cjs')
const hex=b=>crypto.createHash('sha256').update(b).digest('hex')
const token=()=>crypto.randomBytes(24).toString('base64url')
const reject=status=>{throw Object.assign(Error('request failed'),{status})}
function equal(a,b){
 const x=Buffer.from(a||''),y=Buffer.from(b||'')
 return x.length===y.length&&crypto.timingSafeEqual(x,y)
}
async function body(req,max=2048){
 if(+req.headers['content-length']>max)reject(413)
 const chunks=[];let len=0
 for await(const b of req){len+=b.length;if(len>max)reject(413);chunks.push(b)}
 return Buffer.concat(chunks)
}
async function json(req){
 try{const data=JSON.parse(await body(req));if(data&&typeof data==='object')return data}catch{}
 reject(400)
}
function config(env){
 const mode=env.MOMENTS_MODE||'local',managed=mode==='staging',isolated=mode==='isolated',online=managed||isolated
 if(!['local','staging','isolated'].includes(mode))throw Error('Production is not enabled')
 const root=path.resolve(env.MOMENTS_DATA||'private')
 const key=env.MOMENTS_KEY||(!online?token():'')
 if(online&&(!env.WX_APPID||!env.WX_SECRET||key.length<32))throw Error('Staging identity credentials incomplete')
 if(managed&&(!env.DATABASE_URL||!env.COS_BUCKET||!env.COS_REGION||!env.COS_SECRET_ID||!env.COS_SECRET_KEY))throw Error('Managed staging credentials incomplete')
 // Reuse existing compute for a bounded private test only: real WeChat login,
 // isolated local objects and SQLite, no paid cloud storage prerequisite.
 const testOwners=isolated?(env.MOMENTS_TEST_OPENIDS||'').split(',').map(x=>x.trim()).filter(Boolean):[]
 if(isolated&&(!env.MOMENTS_DATA||!path.isAbsolute(env.MOMENTS_DATA)||root==='/'||testOwners.length>10||testOwners.some(x=>!/^[-_a-zA-Z0-9]{8,128}$/.test(x))))throw Error('Invalid isolated staging config')
 if(isolated&&env.MOMENTS_ALLOW_TEST_PUBLISH==='yes'&&!testOwners.length)throw Error('Isolated publishing requires explicit test owner allowlist')
 return {root,key,online,isolated,testOwners,appId:env.WX_APPID,secret:env.WX_SECRET,db:managed?env.DATABASE_URL:null,
  cloud:managed?{bucket:env.COS_BUCKET,region:env.COS_REGION,secretId:env.COS_SECRET_ID,secretKey:env.COS_SECRET_KEY,sessionToken:env.COS_TOKEN}:{},
  publish:online?env.MOMENTS_ALLOW_TEST_PUBLISH==='yes':true,
  bind:isolated&&env.MOMENTS_BIND_HOST==='0.0.0.0'?'0.0.0.0':'127.0.0.1'}
}
async function exchangeWx(opt,code){
 const query=new URLSearchParams({appid:opt.appId,secret:opt.secret,js_code:code,grant_type:'authorization_code'})
 const r=await fetch('https://api.weixin.qq.com/sns/jscode2session?'+query,{signal:AbortSignal.timeout(7000)})
 return (await r.json()).openid
}
async function create(opt,now=Date.now,exchange=exchangeWx){
 const {key,root}=opt
 await fs.mkdir(root,{recursive:true,mode:0o700})
 const db=await database(path.join(root,'index.sqlite'),opt.db),files=store(root,opt.cloud)
 const sign=v=>crypto.createHmac('sha256',key).update(v).digest('base64url')
 const reference=w=>w.id+'.'+sign('view:'+w.id)
 function presenter(w){
  const state=+w.expires<=now()?'expired':w.state
  return {id:w.id,state,template:w.template,created:+w.created,expires:+w.expires,...(state==='active'?{ref:reference(w)}:{})}
 }
 function owner(req){
  const t=(req.headers.authorization||'').replace(/^Bearer /,''),[uid,end,mac]=t.split('.')
  if(!uid||!(Number(end)>now())||!equal(mac,sign('session:'+uid+'.'+end)))reject(401)
  if(opt.isolated&&!opt.testOwners.some(id=>equal(uid,sign('owner:'+id))))reject(403)
  return uid
 }
 const enforce=new Map()
 function limit(k,n){
  const t=now(),q=enforce.get(k)
  if(!q||q.until<=t)enforce.set(k,{until:t+60000,hits:1})
  else if(++q.hits>n)reject(429)
 }
 async function active(id){
  const w=await db.one("SELECT * FROM works WHERE id=? AND state='active' AND expires>?",id,now())
  if(!w)reject(410)
  return w
 }
 let sweeping=false
 async function sweep(){
  if(sweeping)return
  sweeping=true
  try{
   for(const [k,v] of enforce)if(v.until<=now())enforce.delete(k)
   await db.all("UPDATE works SET state='expired' WHERE expires<=? AND state IN ('pending','active')",now())
   const rows=await db.all("SELECT id FROM works WHERE cleaned=0 AND state IN ('expired','revoked','rejected') LIMIT 100")
   for(const row of rows){
    await files.remove(row.id);await fs.rm(path.join(root,'review-'+row.id+'.mp4'),{force:true})
    await db.all("UPDATE works SET cleaned=1,note='' WHERE id=?",row.id)
   }
   await db.all("DELETE FROM works WHERE cleaned=1 AND expires<?",now()-7*86400000)
  }finally{sweeping=false}
 }
 async function review(id,digest,allow){
  const r=await db.one("UPDATE works SET state=? WHERE id=? AND state='pending' AND digest=? AND expires>? RETURNING id",allow?'active':'rejected',id,digest,now())
  if(!r)return false
  if(!allow)await sweep()
  return true
 }
 let inflight=0
 async function serve(req,res){
  const url=new URL(req.url,'http://localhost'),route=req.method+' '+url.pathname
  res.setHeader('Cache-Control','private, no-store, max-age=0')
  res.setHeader('X-Content-Type-Options','nosniff')
  const send=(o,status=200)=>{res.writeHead(status,{'Content-Type':'application/json'});res.end(JSON.stringify(o))}
  if(route==='GET /health')return send({ok:true,version:1,publishing:opt.publish})
  const ip=req.socket.remoteAddress
  limit('ip'+(opt.online?req.headers['x-real-ip']||ip:ip),180)
  if(route==='POST /v1/session'){
   const {code}=await json(req)
   if(typeof code!=='string'||!code||code.length>256)reject(400)
   let id=code
   if(opt.online){
    id=await exchange(opt,code)
    if(typeof id!=='string'||!id)reject(401)
    if(opt.isolated&&!opt.testOwners.includes(id))reject(403)
   }else if(!/^fixture-[a-zA-Z0-9_-]{8,64}$/.test(id))reject(401)
   const payload=sign('owner:'+id)+'.'+(now()+3600000)
   return send({token:payload+'.'+sign('session:'+payload)})
  }
  if(route==='POST /v1/works'){
   if(!opt.publish)reject(403)
   const uid=owner(req);limit('publish'+uid,6)
   const idem=req.headers['idempotency-key'],template=Number(req.headers['x-template'])
   if(!/^[-a-zA-Z0-9_]{12,96}$/.test(idem||'')||!Number.isInteger(template)||template<0||template>=13||req.headers['x-consent']!=='publish-v1'||req.headers['content-type']!=='video/mp4')reject(400)
   let note
   try{note=decodeURIComponent(req.headers['x-note']||'')}catch{reject(400)}
   if([...note].length>16||/[\x00-\x1f]/.test(note))reject(400)
   if(inflight>=2)reject(429)
   inflight++
   try{
    const bytes=await body(req,12*1024*1024),source=hex(Buffer.concat([bytes,Buffer.from(JSON.stringify([template,note]))]))
    const previous=()=>db.one("SELECT * FROM works WHERE owner=? AND idem=?",uid,idem)
    const cached=await previous()
    if(cached){if(cached.source_hash!==source)reject(409);return send(presenter(cached))}
    if(opt.isolated){
     const retained=await db.one("SELECT COUNT(*) AS n FROM works WHERE cleaned=0 AND state IN ('pending','active')")
     if(Number(retained.n)+inflight>20)reject(429)
     const space=await fs.statfs(root)
     if(space.bavail*space.bsize<512*1024*1024)reject(429)
    }
    const usage=await db.one('SELECT COUNT(*) AS n FROM works WHERE owner=? AND created>?',uid,now()-86400000)
    if(+usage.n>=30)reject(429)
    const sanitized=await clean(root,bytes).catch(()=>reject(422))
    const id=token(),time=now(),digest=hex(Buffer.concat([sanitized,Buffer.from(JSON.stringify([template,note]))]))
    await files.put(id,sanitized)
    let inserted=false
    try{
     const row=await db.one("INSERT INTO works(id,owner,idem,template,note,state,source_hash,digest,created,expires) VALUES(?,?,?,?,?,'pending',?,?,?,?) ON CONFLICT(owner,idem) DO NOTHING RETURNING *",id,uid,idem,template,note,source,digest,time,time+604800000)
     inserted=!!row
     const w=row||await previous()
     if(w.source_hash!==source)reject(409)
     return send(presenter(w),inserted?201:200)
    }finally{if(!inserted)await files.remove(id)}
   }finally{inflight--}
  }
  if(route==='GET /v1/works')return send((await db.all('SELECT * FROM works WHERE owner=? ORDER BY created DESC LIMIT 220',owner(req))).map(presenter))
  if(route==='POST /v1/revoke'){
   const uid=owner(req),{id}=await json(req)
   if(typeof id!=='string')reject(400)
   const w=await db.one("UPDATE works SET state='revoked' WHERE id=? AND owner=? RETURNING id",id,uid)
   if(!w)reject(404)
   await sweep();return send({revoked:true})
  }
  if(route==='POST /v1/resolve'){
   const {ref}=await json(req)
   if(typeof ref!=='string'||!equal(reference({id:ref.split('.')[0]}),ref))reject(410)
   const w=await active(ref.split('.')[0]),expires=Math.min(+w.expires,now()+60000)
   const grant=w.id+'.'+expires
   return send({template:w.template,version:1,note:w.note,until:expires,path:'/v1/play/'+grant+'.'+sign('play:'+grant)})
  }
  if(req.method==='GET'&&url.pathname.startsWith('/v1/play/')){
   const [id,end,mac]=url.pathname.slice(9).split('.')
   if(!equal(mac,sign('play:'+id+'.'+end))||!(Number(end)>now()))reject(410)
   await active(id)
   const b=await files.get(id)
   await active(id)
   if(Number(end)<=now())reject(410)
   res.setHeader('Content-Type','video/mp4');res.setHeader('Accept-Ranges','bytes')
   if(req.headers.range){
    const m=/^bytes=(\d+)-(\d*)$/.exec(req.headers.range)
    if(!m)reject(416)
    const a=+m[1],z=m[2]?Math.min(+m[2],b.length-1):b.length-1
    if(a>z)reject(416)
    res.writeHead(206,{'Content-Range':'bytes '+a+'-'+z+'/'+b.length,'Content-Length':z-a+1});return res.end(b.subarray(a,z+1))
   }
   res.setHeader('Content-Length',b.length);return res.end(b)
  }
  reject(404)
 }
 const server=http.createServer((req,res)=>serve(req,res).catch(e=>{
  if(res.headersSent)return res.destroy()
  res.writeHead(e.status||500,{'Content-Type':'application/json'});res.end(JSON.stringify({error:e.status||500}))
 }))
 server.requestTimeout=45000
 const timer=setInterval(()=>sweep().catch(()=>console.error('cleanup failed')),60000);timer.unref()
 const close=async()=>{clearInterval(timer);if(server.listening)await new Promise(r=>server.close(r));await db.close()}
 return {server,close,review,sweep,db,files}
}
module.exports={config,create}
if(require.main===module)(async()=>{
 const cfg=config(process.env),app=await create(cfg)
 await app.sweep()
 app.server.listen(Number(process.env.PORT||8787),cfg.bind,()=>console.log('Moments test service ready'))
 process.once('SIGTERM',()=>app.close())
})().catch(e=>{console.error('Startup failed',e.code||'config');process.exitCode=1})

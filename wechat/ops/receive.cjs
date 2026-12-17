const fs=require('node:fs'),crypto=require('node:crypto'),path=require('node:path')
const {execFileSync}=require('node:child_process')
const {RUNNER_TEMP,GITHUB_SHA,GITHUB_RUN_ID,GITHUB_RUN_ATTEMPT,GH_TOKEN}=process.env
const api='https://api.github.com/repos/EvieHe/moments/'
async function get(p){
 const r=await fetch(api+p,{headers:{Authorization:'Bearer '+GH_TOKEN},signal:AbortSignal.timeout(20000)})
 if(r.status===404)return null
 if(!r.ok)throw Error('GitHub API '+r.status)
 return r.json()
}
;(async()=>{
 const until=Date.now()+14*60*1000
 while(Date.now()<until){
  const r=await get('contents/wechat/ops/receipt.json?ref=feat%2Fwechat-moments-v1')
  if(r){
   const m=JSON.parse(Buffer.from(r.content,'base64'))
   if(m.run===GITHUB_RUN_ID&&m.attempt===GITHUB_RUN_ATTEMPT&&m.sha===GITHUB_SHA){
    if(!Array.isArray(m.blobs)||m.blobs.length>80||m.blobs.some(s=>!/^[a-f0-9]{40}$/.test(s)))throw Error('Invalid manifest')
    const chunks=[]
    for(const id of m.blobs){
     const obj=await get('git/blobs/'+id)
     if(!obj||obj.size>10485760)throw Error('Invalid transfer')
     chunks.push(Buffer.from(obj.content,'base64'))
    }
    const b=Buffer.concat(chunks)
    if(crypto.createHash('sha256').update(b).digest('hex')!==m.sha256)throw Error('Invalid bundle')
    const f=path.join(RUNNER_TEMP,'sealed.bin')
    fs.writeFileSync(f,b)
    execFileSync(process.execPath,['ops/transfer.cjs','open',RUNNER_TEMP,f],{stdio:'inherit',env:{}})
    return
   }
  }
  await new Promise(r=>setTimeout(r,8000))
 }
 throw Error('Internal assets not supplied in time')
})().catch(e=>{console.error(e.message);process.exitCode=1})

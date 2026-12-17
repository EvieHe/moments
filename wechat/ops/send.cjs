// Run in the private, asset-complete workspace after a marked push.
// Uses the caller's existing gh session. Never sends the WeChat private key.
const fs=require('node:fs'),os=require('node:os'),path=require('node:path')
const {execFileSync}=require('node:child_process')
const root=path.resolve(__dirname,'..')
const repo='EvieHe/moments',branch='feat/wechat-moments-v1',receipt='wechat/ops/receipt.json'
let sha=process.argv[2]||execFileSync('git',['rev-parse','HEAD'],{encoding:'utf8',cwd:root}).trim()
const delay=ms=>new Promise(resolve=>setTimeout(resolve,ms))
function api(route,body,method='GET'){
 const args=['api','repos/'+repo+'/'+route,'--method',method]
 if(body)args.push('--input','-')
 return JSON.parse(execFileSync('gh',args,{encoding:'utf8',input:body?JSON.stringify(body):undefined,maxBuffer:4*1024*1024}))
}
async function send(){
 execFileSync(process.execPath,['ops/check.cjs'],{cwd:root,stdio:'inherit'})
 if(sha==='--start'){
  const current=api('git/ref/heads/'+branch).object.sha
  const parent=api('git/commits/'+current)
  const request=JSON.stringify({source:current,requestedAt:new Date().toISOString()})+'\n'
  const tree=api('git/trees',{base_tree:parent.tree.sha,tree:[{path:'wechat/ops/request.json',mode:'100644',type:'blob',content:request}]},'POST')
  const commit=api('git/commits',{parents:[current],tree:tree.sha,message:'ci(wechat): request internal development upload [wx:upload]'},'POST')
  sha=commit.sha
  api('git/refs/heads/'+branch,{sha,force:false},'PATCH')
  console.log('Requested development build',sha)
 }
 if(!/^[a-f0-9]{40}$/.test(sha))throw Error('Provide full upload commit SHA')
 const end=Date.now()+12*60*1000
 while(Date.now()<end){
  const runs=api('actions/runs?head_sha='+sha+'&per_page=10').workflow_runs
  const w=runs.find(r=>r.path==='.github/workflows/wechat-studio-dev.yml'&&r.head_branch===branch&&r.head_repository.full_name===repo&&r.event==='push')
  if(!w||w.status==='queued'){await delay(5000);continue}
  if(w.status==='completed')throw Error('Upload run already finished: '+w.html_url)
  const artifact=api('actions/runs/'+w.id+'/artifacts').artifacts.find(a=>!a.expired&&a.name.startsWith('wx-recipient-'))
  if(!artifact){await delay(5000);continue}
  const publicKey=artifact.name.slice(13)
  if(!/^[\w-]{59}$/.test(publicKey))throw Error('Invalid run key')
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),'moments-send-'))
  try{
   const file=path.join(dir,'bundle')
   const sha256=execFileSync(process.execPath,['ops/transfer.cjs','seal',publicKey,file],{cwd:root,encoding:'utf8'}).trim()
   const bytes=fs.readFileSync(file)
   const blobs=[]
   for(let offset=0;offset<bytes.length;offset+=500000){
    const chunk=bytes.subarray(offset,offset+500000)
    const blob=api('git/blobs',{encoding:'base64',content:chunk.toString('base64')},'POST')
    const expected=require('node:crypto').createHash('sha1').update('blob '+chunk.length+'\0').update(chunk).digest('hex')
    if(blob.sha!==expected)throw Error('Transfer digest mismatch')
    blobs.push(blob.sha)
   }
   const data={run:String(w.id),attempt:String(w.run_attempt),sha,sha256,blobs}
   const prev=api('contents/'+receipt+'?ref='+encodeURIComponent(branch))
   if(api('git/ref/heads/'+branch).object.sha!==sha)throw Error('Branch changed, stopping stale upload')
   api('contents/'+receipt,{message:'ci(wechat): one-run encrypted asset receipt for '+sha.slice(0,7),branch,sha:prev.sha,content:Buffer.from(JSON.stringify(data,null,2)+'\n').toString('base64')},'PUT')
   console.log('Receipt sent. Waiting for',w.html_url)
   while(Date.now()<end+600000){
    const state=api('actions/runs/'+w.id)
    if(state.status==='completed'){
     if(state.conclusion!=='success')throw Error('Upload '+state.conclusion+': '+state.html_url)
     console.log('Development upload 0.2.'+w.run_number+' completed');return
    }
    await delay(9000)
   }
  }finally{fs.rmSync(dir,{recursive:true,force:true})}
  break
 }
 throw Error('Run unavailable or timed out')
}
send().catch(e=>{console.error(e.message.split('\n')[0]);process.exitCode=1})

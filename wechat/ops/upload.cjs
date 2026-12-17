const fs=require('node:fs'),os=require('node:os'),path=require('node:path')
const appid='wxdbc1520a7b38c640'
const root=path.resolve(__dirname,'..')
async function upload(){
 if(process.env.GITHUB_ACTIONS!=='true'||process.env.GITHUB_REPOSITORY!=='EvieHe/moments'||process.env.GITHUB_REF!=='refs/heads/feat/wechat-moments-v1')throw Error('Wrong development context')
 const config=JSON.parse(fs.readFileSync(path.join(root,'project.config.json')))
 if(config.miniprogramRoot!=='client/'||config.appid&&config.appid!==appid)throw Error('Unexpected project')
 const pem=process.env.WECHAT_UPLOAD_PRIVATE_KEY
 delete process.env.WECHAT_UPLOAD_PRIVATE_KEY
 if(!pem)throw Error('Missing upload key')
 const started=Date.now()
 const elapsed=()=>Math.round((Date.now()-started)/1000)
 let last='prepare',changed=Date.now(),events=0
 const mark=stage=>{if(stage!==last){last=stage;changed=Date.now();console.log('wx-stage',stage,'at',elapsed(),'s')}}
 const beat=setInterval(()=>console.log('wx-elapsed',elapsed(),'s; stage',last,'stageSeconds',Math.round((Date.now()-changed)/1000),'events',events),20000)
 beat.unref()
 const ci=require('miniprogram-ci')
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'wx-dev-'))
 try{
  const projectPath=path.join(dir,'project'),privateKeyPath=path.join(dir,'ci.key')
  fs.mkdirSync(projectPath);fs.writeFileSync(privateKeyPath,pem,{mode:0o600})
  fs.cpSync(path.join(root,'client'),path.join(projectPath,'client'),{recursive:true})
  fs.writeFileSync(path.join(projectPath,'project.config.json'),JSON.stringify({...config,appid}))
  mark('initializing')
  const project=new ci.Project({appid,type:'miniProgram',projectPath,privateKeyPath,ignores:['node_modules/**/*']})
  const version='0.2.'+process.env.GITHUB_RUN_NUMBER
  const sha=process.env.GITHUB_SHA.slice(0,7)
  const desc='Moments V3.3 internal '+sha+' / '+process.env.GITHUB_RUN_ATTEMPT
  mark('compiling')
  await ci.upload({project,version,desc,robot:1,useCOS:false,threads:2,setting:{es6:true,minify:true},onProgressUpdate:event=>{
   events++
   const name=String(event?.message||event?.name||event?.id||event||'')
   if(/upload|上传/i.test(name))mark('uploading')
   else if(/pack|打包/i.test(name))mark('packing')
   else if(/compil|编译/i.test(name))mark('compiling')
  }})
  mark('accepted')
  console.log('WECHAT_DEV_UPLOAD_SUCCESS version='+version+' sha='+sha+' robot=1')
  fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY,'Development version '+version+' · '+sha+' · robot 1. No review or release.\n')
 }finally{fs.rmSync(dir,{recursive:true,force:true})}
}
upload().then(()=>process.exit(0)).catch(e=>{
 const msg=String(e.message||e).replace(/-----BEGIN[^-]*-----[\s\S]*?-----END[^-]*-----/g,'[redacted]').replace(/[A-Za-z0-9+/]{65,}={0,2}/g,'[redacted]').slice(0,1200)
 console.error('WeChat upload failed:',msg);process.exit(1)
})

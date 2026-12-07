// Upload a development version only. Never submit for review or release.
const fs=require('node:fs'),path=require('node:path'),os=require('node:os'),crypto=require('node:crypto');
const ci=require('miniprogram-ci');
const expected='wxdbc1520a7b38c640';
async function main(){
 const root=path.resolve(__dirname,'..'),config=JSON.parse(fs.readFileSync(path.join(root,'project.config.json'),'utf8'));
 if(config.appid!==expected)throw Error('Unexpected AppID; upload refused');
 if(process.env.GITHUB_ACTIONS!=='true'||process.env.GITHUB_REF!=='refs/heads/feat/moments-miniprogram')throw Error('Upload restricted to mini program branch in Actions');
 const key=process.env.WECHAT_UPLOAD_PRIVATE_KEY;
 if(!key)throw Error('Missing WECHAT_UPLOAD_PRIVATE_KEY repository secret');
 // Keep the secret out of the staged package and logs. Validate without printing it.
 delete process.env.WECHAT_UPLOAD_PRIVATE_KEY;
 try{crypto.createPrivateKey(key);}catch{throw Error('Invalid upload private key format');}
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'moments-wechat-'));
 try{
  const projectPath=path.join(dir,'project'),privateKeyPath=path.join(dir,'upload.key');
  fs.mkdirSync(projectPath);
  fs.writeFileSync(privateKeyPath,key,{mode:0o600});
  fs.copyFileSync(path.join(root,'project.config.json'),path.join(projectPath,'project.config.json'));
  fs.cpSync(path.join(root,'miniprogram'),path.join(projectPath,'miniprogram'),{recursive:true});
  const project=new ci.Project({appid:expected,type:'miniProgram',projectPath,privateKeyPath,ignores:['node_modules/**/*']});
  const version='0.1.'+process.env.GITHUB_RUN_NUMBER;
  const desc='Moments dev '+String(process.env.GITHUB_SHA||'').slice(0,7)+' / attempt '+process.env.GITHUB_RUN_ATTEMPT;
  try{await ci.upload({project,version,desc,robot:1,setting:{es6:true,minify:true},onProgressUpdate:()=>{}});}
  catch(e){
   const raw=String(e&&e.message||e),safe=raw.replace(/-----BEGIN[^-]*-----[\s\S]*?-----END[^-]*-----/g,'[redacted]').replace(/([A-Za-z0-9+/]{80,}={0,2})/g,'[redacted]').slice(0,1000);
   console.error('WeChat upload failed:',safe);process.exitCode=1;return;
  }
  console.log('WECHAT_DEV_UPLOAD_SUCCESS version='+version+' sha='+String(process.env.GITHUB_SHA).slice(0,7)+' robot=1');
  if(process.env.GITHUB_STEP_SUMMARY)fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY,'### WeChat development upload successful\nVersion: '+version+'\n\nSet as experience version in the WeChat console. No review or public release was requested.\n');
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
}
main().then(()=>{process.exit(process.exitCode||0);}).catch(e=>{console.error('Upload preflight failed:',String(e.message||e).replace(/([A-Za-z0-9+/]{80,}={0,2})/g,'[redacted]').slice(0,300));process.exit(1);});

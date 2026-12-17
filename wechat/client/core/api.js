const config=require('../config')
const {call}=require('../media/store')
const online=!!config.api
const local=/^http:\/\/127\.0\.0\.1:\d+$/.test(config.api)
function check(){
 if(!online||!(config.fixture?local:/^https:\/\/[a-z0-9.-]+$/.test(config.api)))throw Error('尚未配置受控测试服务')
}
let auth=null
async function request(path,method='POST',data,header={}){
 check()
 const r=await call('request',{url:config.api+'/v1/'+path,header,method,data,timeout:60000})
 if(r.statusCode>=200&&r.statusCode<300)return r.data
 const e=Error(({401:'登录已过期',403:'作品托管未开放',409:'作品版本已变化',410:'作品已撤回或过期',413:'作品超过上传限制',422:'无法验证视频内容',429:'操作较频繁，请稍后重试'})[r.statusCode]||'服务暂不可用')
 e.status=r.statusCode
 throw e
}
async function login(){
 if(auth&&Date.now()<auth.until)return auth.token
 let code
 if(config.fixture){
  let id=wx.getStorageSync('moments.test.id')
  if(!id){id='fixture-'+Date.now().toString(36)+Math.random().toString(36).slice(2);wx.setStorageSync('moments.test.id',id)}
  code=id
 }else code=(await call('login',{})).code
 const {token}=await request('session','POST',{code})
 auth={token,until:Date.now()+3300000}
 return token
}
async function owner(path,method='GET',data,header={}){
 for(let i=0;i<2;i++){
  try{return await request(path,method,data,{...header,Authorization:'Bearer '+await login()})}
  catch(e){if(i||e.status!==401)throw e;auth=null}
 }
}
async function publish(file,w,note,idem){
 const bytes=await new Promise((ok,no)=>wx.getFileSystemManager().readFile({filePath:file,success:r=>ok(r.data),fail:no}))
 if(bytes.byteLength>12582912)throw Error('视频超过 12 MB')
 return owner('works','POST',bytes,{'Content-Type':'video/mp4','X-Template':String(w.id),'X-Note':encodeURIComponent(note),'X-Consent':'publish-v1','Idempotency-Key':idem})
}
async function resolve(ref){
 const r=await request('resolve','POST',{ref})
 if(r.version!==1||!Number.isInteger(r.template)||r.template<0||r.template>12||!/^\/v1\/play\/[\w.-]+$/.test(r.path))throw Error('请更新微信小程序')
 return {...r,url:config.api+r.path}
}
module.exports={online,publish,resolve,list:()=>owner('works'),revoke:id=>owner('revoke','POST',{id})}

// Static async require paths keep each internal data part in its own subpackage.
const parts={
 model:[
 (ok,fail)=>require('../partmodel0/bytes.js',ok,fail),
 (ok,fail)=>require('../partmodel1/bytes.js',ok,fail),
 (ok,fail)=>require('../partmodel2/bytes.js',ok,fail),
 (ok,fail)=>require('../partmodel3/bytes.js',ok,fail)],
 frost:[
 (ok,fail)=>require('../partfrost0/bytes.js',ok,fail),
 (ok,fail)=>require('../partfrost1/bytes.js',ok,fail),
 (ok,fail)=>require('../partfrost2/bytes.js',ok,fail),
 (ok,fail)=>require('../partfrost3/bytes.js',ok,fail)]
}
function part(name,i){
 return new Promise((ok,no)=>{
  const timer=setTimeout(()=>no(Error('资源加载超时')),25000)
  const done=x=>{clearTimeout(timer);ok(x)}
  const out=parts[name][i](done,()=>{clearTimeout(timer);no(Error('请更新微信或重新下载资源'))})
  if(typeof out==='string')done(out)
 })
}
async function frost(cv,load){
 const sheets=[]
 for(let i=0;i<4;i++){
  const p=wx.env.USER_DATA_PATH+'/m1-frost-'+i+'.webp',fs=wx.getFileSystemManager()
  fs.writeFileSync(p,wx.base64ToArrayBuffer(await part('frost',i)))
  sheets.push(await load(cv,p))
 }
 return {sample(ms){
  const i=Math.floor(ms%5200*60/5200),j=i%15
  return {image:sheets[Math.floor(i/15)],width:320,height:320,rect:[j%5*320,Math.floor(j/5)*320,320,320]}
 }}
}
let boot
function session(){
 if(!wx.createInferenceSession)throw Error('当前设备不支持本机抠图')
 if(!boot)boot=(async()=>{
  const model=wx.env.USER_DATA_PATH+'/m1-u2netp.onnx',fs=wx.getFileSystemManager()
  for(let i=0;i<4;i++){
   const data=wx.base64ToArrayBuffer(await part('model',i))
   if(!i)fs.writeFileSync(model,data);else fs.appendFileSync(model,data)
  }
  return new Promise((ok,no)=>{
   const s=wx.createInferenceSession({model,precisionLevel:4,allowNPU:false,allowQuantize:false,typicalShape:{'input.1':[1,3,320,320]}})
   const t=setTimeout(()=>{s.destroy();no(Error('本机模型加载超时'))},30000)
   s.onLoad(()=>{clearTimeout(t);ok(s)})
   s.onError(()=>{clearTimeout(t);no(Error('本机抠图模型不可用'))})
  })
 })().catch(e=>{boot=null;throw e})
 return boot
}
module.exports={frost,session}

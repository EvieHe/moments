const motion=require('./motion'),T=require('./task')
const packs=require('./packs')
const paths=require('../core/paths')
const art=require('./art')
const glyphs=require('../core/glyphs')
const styles=require('../core/styles')
const {templates}=require('../core/geometry')
const builtIn=new Set(templates.filter(t=>t.stick).flatMap(t=>t.keys).concat('cat','frost'))
const call=(name,options)=>new Promise((resolve,reject)=>wx[name]({...options,success:resolve,fail:reject}))
const canvas=(width,height)=>wx.createOffscreenCanvas({type:'2d',width,height})
function decode(c,path,timeout){
 return new Promise((ok,no)=>{
  const i=c.createImage()
  const fail=()=>{clearTimeout(timer);no(Error('图片读取失败'))}
  const timer=setTimeout(fail,timeout)
  i.onload=()=>{clearTimeout(timer);ok(i)}
  i.onerror=fail
  try{i.src=path}catch{fail()}
 })
}
async function load(c,path){
 path=await art.resolve(path)
 if(!path.startsWith('/art/'))return decode(c,path,8000)
 try{return await decode(c,path,1800)}catch{}
 const local=path.slice(1)
 try{return await decode(c,local,1800)}catch{}
 // Some clients only accept a data URI for packaged files.
 const fs=wx.getFileSystemManager()
 let bytes
 try{bytes=fs.readFileSync(local,'base64')}catch{bytes=fs.readFileSync(path,'base64')}
 const mime=path.split('.').pop().replace('jpg','jpeg')
 return decode(c,'data:image/'+mime+';base64,'+bytes,2400)
}
async function tmp(c,type='png'){
 try{return await call('canvasToTempFilePath',{canvas:c,fileType:type,quality:.97,destWidth:c.width,destHeight:c.height}).then(a=>a.tempFilePath)}catch(e){
  if(!c.toDataURL)throw e
  const url=c.toDataURL(type==='jpg'?'image/jpeg':'image/png',.97)
  if(!url.startsWith('data:image/'))throw e
  const p=wx.env.USER_DATA_PATH+'/m33-proxy-'+Date.now()+'-'+Math.random().toString(36).slice(2)+'.'+type
  wx.getFileSystemManager().writeFileSync(p,wx.base64ToArrayBuffer(url.split(',')[1]))
  return p
 }
}
const scale=(W,H,limit)=>{const f=Math.min(1,limit/Math.max(W,H));return [Math.max(1,Math.round(W*f)),Math.max(1,Math.round(H*f))]}
function alpha(c){
 const d=c.getContext('2d').getImageData(0,0,c.width,c.height).data
 let visible=0,transparent=0
 for(let i=3;i<d.length;i+=4){if(d[i]>=24)visible++;if(d[i]<80)transparent++}
 if(!visible)throw Error('图片没有可见内容')
 return transparent>0
}
function source(s,k){return s.assets[k]?.proxy||art.thumbnails[k]||paths[k]}
function originalSource(s,k){return s.assets[k]?.path||paths[k]}
function ingest(entry,key,active,videoOnly=false,gifOnly=false){return motion.ingest(entry,key,module.exports,active,videoOnly,gifOnly)}
async function still(path,key){
 const info=await call('getImageInfo',{src:path})
 const c=canvas(...scale(info.width,info.height,640));let i
 try{i=await load(c,info.path||path)}catch{if(!wx.compressImage)throw Error('图片解码失败 · U2');const p=await call('compressImage',{src:path,quality:95});i=await load(c,p.tempFilePath)}
 if(i.width&&i.height)[c.width,c.height]=scale(i.width,i.height,640)
 c.getContext('2d').drawImage(i,0,0,c.width,c.height)
 const sticker=['png','webp'].includes(String(info.type).toLowerCase())&&alpha(c)
 return {key,path,proxy:await tmp(c,sticker?'png':'jpg'),sticker}
}
function needed(w){
 const keys=['glyphs',...w.p.map(p=>p.k)]
 if(w.id!==6)keys.push('base'+w.id)
 if(w.id===5)keys.push('hand')
 if(w.id<5)keys.push(...styles[w.id].nodes.map(n=>n.asset))
 return [...new Set(keys.filter(Boolean))]
}
async function highPhoto(c,w,k,a){
 const bs=require('../core/geometry').boxes(w.id)
 let need=256
 w.p.forEach((p,i)=>{if(p.k===k)need=Math.max(need,Math.max(bs[i].w,bs[i].h)*p.z*c.width/600)})
 let im
 try{im=await load(c,a.path)}catch{if(!wx.compressImage)throw Error('原图解码失败');const p=await call('compressImage',{src:a.path,quality:100});im=await load(c,p.tempFilePath)}
 const max=Math.max(im.width,im.height),min=Math.min(im.width,im.height)
 const limit=Math.min(2400,Math.ceil(need*max/min))
 if(max<=limit)return im
 const out=canvas(...scale(im.width,im.height,limit))
 out.getContext('2d').drawImage(im,0,0,out.width,out.height)
 return out
}
function previewNeed(c,w,k){
 const bs=require('../core/geometry').boxes(w.id)
 let need=128
 w.p.forEach((p,i)=>{if(p.k===k)need=Math.max(need,Math.max(bs[i].w,bs[i].h)*p.z*c.width/600)})
 return Math.min(640,Math.ceil(need/64)*64)
}
async function previewPhoto(c,src,need){
 const im=await load(c,src),max=Math.max(im.width,im.height),min=Math.min(im.width,im.height)
 const limit=Math.min(640,Math.ceil(need*max/Math.max(1,min)))
 if(max<=limit)return im
 const out=canvas(...scale(im.width,im.height,limit))
 out.getContext('2d').drawImage(im,0,0,out.width,out.height);return out
}
function makeStore(){
 let caches=new WeakMap(),decodeQueue=Promise.resolve(),revision=0;const tracks=new Map()
 async function prepare(c,s,w,high=false,animated=false,active){
  const ready={},line=motion.timeline(w,s),clips={},issues=[]
  if(!caches.has(c))caches.set(c,new Map())
  const cache=caches.get(c)
  for(const k of needed(w)){
   T.check(active)
   // Preserve the previously persisted stillPath on legacy assets only; no new pairs are created.
   const a=s.assets[k],stillOriginal=high&&a&&(!a.motion||!animated&&a.stillPath),src=stillOriginal?(a.stillPath||a.path):a?.proxy||paths[k]
   if(!src)throw Object.assign(Error('素材已过期，请重新选择'),{stage:'A0'})
   const need=!high&&a?previewNeed(c,w,k):0,key=need?src+':'+need:src
   let promise=cache.get(key)
   if(!promise){
    promise=stillOriginal?highPhoto(c,w,k,{...a,path:src}):need?previewPhoto(c,src,need):load(c,src)
    if(!high||!a)cache.set(key,promise)
   }
   try{ready[k]=await T.wait(promise,18000,'准备图片',active)}catch(e){cache.delete(key);throw Object.assign(Error('图片读取失败'),{stage:a?'U1':'A'+(1+Object.keys(paths).indexOf(k))})}
   if(cache.has(key)){cache.delete(key);cache.set(key,promise)}
   while(cache.size>24)cache.delete(cache.keys().next().value)
  }
  if(animated){
   const generation=++revision
   const alive=()=>high?(!active||active()):generation===revision&&(!active||active())
   const trackId=k=>JSON.stringify([k,s.assets[k]?.path,line.order.length])
   const keys=new Set(line.order.map(trackId))
   if(!high)for(const key of tracks.keys())if(!keys.has(key))tracks.delete(key)
   for(const k of line.order){
    T.check(alive)
    const id=trackId(k)
    // Only completed atlases enter the reusable cache. Pending work belongs to the
    // requesting generation and must not block or leak into a later one.
    const decode=()=>{const task=decodeQueue.then(async()=>{
     T.check(alive)
     return k==='frost'?T.wait(packs.frost(c,load),12000,'准备特效',alive):motion.prepare(k==='cat'?{path:'art/sampleGif.gif',motion:'gif'}:s.assets[k],line.order.length,high,alive)
    });decodeQueue=task.catch(()=>{});return task}
    try{
     clips[k]=!high&&tracks.has(id)?tracks.get(id):await T.wait(decode(),22000,'准备动态素材',alive)
     T.check(alive)
     if(!high)tracks.set(id,clips[k])
    }catch(e){T.check(alive);if(!high){tracks.delete(id);issues.push(k);continue}throw Object.assign(Error(e?.message||'动态素材无法载入'),{stage:'M1'})}
   }
  }
  return {glyphs,issues,image:k=>ready[k],sticker:k=>builtIn.has(k)||s.assets[k]?.sticker,sample(k,ms){
   if(ms===null)return {image:ready[k]}
   const t=line.at(k,ms)
   if(clips[k]&&t!==null)return clips[k].sample(t)
   return {image:ready[k]}
  }}
 }
 return {prepare,cancelMotion:()=>{revision++},clear:()=>{caches=new WeakMap();revision++;tracks.clear()}}
}
async function privacy(){
 if(!wx.requirePrivacyAuthorize)return
 try{await call('requirePrivacyAuthorize',{})}catch(e){throw Object.assign(Error(require('./album').message(e)),{errMsg:e?.errMsg,errno:e?.errno,errCode:e?.errCode})}
}
function cleanTemporary(){
 art.clean()
 try{
  const fs=wx.getFileSystemManager(),root=wx.env.USER_DATA_PATH
  for(const name of fs.readdirSync(root)){
   if(/^m33-(?:proxy|pair|gif)-/.test(name))try{fs.unlinkSync(root+'/'+name)}catch{}
  }
 }catch{}
}
module.exports={privacy,cleanTemporary,makeStore,source,originalSource,still,ingest,tmp,load,alpha,canvas,call,scale,builtIn}

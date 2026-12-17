const paths=require('../core/paths')
const glyphs=require('../core/glyphs')
const styles=require('../core/styles')
const {templates}=require('../core/geometry')
const builtIn=new Set(templates.filter(t=>t.stick).flatMap(t=>t.keys).concat('cat','frost'))
const call=(name,options)=>new Promise((resolve,reject)=>wx[name]({...options,success:resolve,fail:reject}))
const canvas=(width,height)=>wx.createOffscreenCanvas({type:'2d',width,height})
function load(c,path){
 return new Promise((ok,no)=>{
  const i=c.createImage()
  i.onload=()=>ok(i);i.onerror=()=>no(Error('图片读取失败'))
  i.src=path
 })
}
function tmp(c,type='png'){
 return call('canvasToTempFilePath',{canvas:c,fileType:type,quality:.97,destWidth:c.width,destHeight:c.height}).then(a=>a.tempFilePath)
}
const scale=(W,H,limit)=>{const f=Math.min(1,limit/Math.max(W,H));return [Math.max(1,Math.round(W*f)),Math.max(1,Math.round(H*f))]}
function alpha(c){
 const d=c.getContext('2d').getImageData(0,0,c.width,c.height).data
 for(let i=3;i<d.length;i+=100)if(d[i]<80)return true
 return false
}
function source(s,k){return s.assets[k]?.proxy||paths[k]}
async function ingest(entry,key,live){
 const path=entry.tempFilePath
 if(entry.fileType==='video'||live||/\.gif$/i.test(path))throw Error('请使用可读取的照片')
 const info=await call('getImageInfo',{src:path})
 const c=canvas(...scale(info.width,info.height,640)),i=await load(c,path)
 c.getContext('2d').drawImage(i,0,0,c.width,c.height)
 const sticker=['png','webp'].includes(info.type)&&alpha(c)
 return {key,path,proxy:await tmp(c,sticker?'png':'jpg'),sticker}
}
function needed(w){
 const keys=['glyphs',...w.p.map(p=>p.k)]
 if(w.id!==6)keys.push('base'+w.id)
 if(w.id===5)keys.push('hand')
 if(w.id<5)keys.push(...styles[w.id].nodes.map(n=>n.asset))
 return [...new Set(keys.filter(Boolean))]
}
function makeStore(){
 const cache=new Map()
 async function prepare(c,s,w,high=false){
  const ready={}
  for(const k of needed(w)){
   const a=s.assets[k],src=high&&a?a.path:source(s,k)
   if(!src)throw Error('素材已过期，请重新选择')
   let promise=cache.get(src)
   if(!promise){
    promise=load(c,src)
    if(!high||!a)cache.set(src,promise)
   }
   try{ready[k]=await promise}catch(e){cache.delete(src);throw e}
   if(cache.has(src)){cache.delete(src);cache.set(src,promise)}
   while(cache.size>60)cache.delete(cache.keys().next().value)
  }
  return {glyphs,image:k=>ready[k],sticker:k=>builtIn.has(k)||s.assets[k]?.sticker,sample:k=>({image:ready[k]})}
 }
 return {prepare,clear:()=>cache.clear()}
}
module.exports={makeStore,source,ingest,tmp,load,alpha,canvas,call,scale,builtIn}

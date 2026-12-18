const {tabs,templates,orderFor,copy,fresh,assignment}=require('./geometry')
function empty(){
 return {v:2,cat:0,index:[0,0,0,0],pool:[],assets:{},drafts:{},undo:{},restored:{},works:[],note:'',paused:false}
}
function current(s,d=0){
 const a=tabs[s.cat]
 return a[(s.index[s.cat]+d+a.length)%a.length]
}
function focus(s,id){
 const t=templates[id]
 if(!t)throw Error('模板已下架')
 s.cat=t.group;s.index[s.cat]=tabs[s.cat].indexOf(t)
}
function work(s,id=current(s).id){
 return s.drafts[id]||{id,p:templates[id].keys.map(fresh)}
}
// Pure, inexpensive preview. Explicit reset suppresses automatic reuse for that
// template until the user applies a new selection. Never persists a draft.
function previewWork(s,id=current(s).id){
 const w=work(s,id)
 if(s.drafts[id]||s.restored?.[id])return w
 const t=templates[id],keys=t.stick?stickers(s):s.pool.filter(k=>personal(s,k)&&!s.assets[k]?.parent)
 return keys.length?assign(w,keys.slice(0,t.keys.length),-1,{clearSample:k=>!personal(s,k)}):w
}
function apply(s,w){
 s.undo[w.id]=copy(work(s,w.id));s.drafts[w.id]=copy(w);delete s.restored[w.id]
}
function reset(s,id){
 s.undo[id]=copy(work(s,id));delete s.drafts[id];s.restored[id]=true
}
function undo(s,id){
 if(s.undo[id]){s.drafts[id]=s.undo[id];delete s.undo[id];delete s.restored[id]}
}
function append(s,assets){
 // Library membership is independent of the 1–30 slot limit per work.
 for(const a of assets){if(!a?.key)throw Error('无效素材');if(!s.pool.includes(a.key))s.pool.push(a.key);s.assets[a.key]=a}

}
function assign(w,chosen,index,options){
 return assignment(w,templates[w.id],chosen,index,options)
}
// Remove from the reusable pool, never invalidate existing draft/undo references.
function removeFromPool(s,key){
 if(!s.pool.includes(key))return false
 s.pool=s.pool.filter(k=>k!==key)
 return true
}
function personal(s,k){const a=k&&s.assets[k];return !!(a&&!a.sample&&(!a.parent||a.personalOrigin===true||s.assets[a.parent]&&!s.assets[a.parent].sample))}
function stickers(s){return s.pool.filter(k=>{const a=s.assets[k];return personal(s,k)&&a.sticker&&(a.parent||a.motion||a.stickerReady)})}
function summary(s,w){
 const keys=w.p.map(p=>p.k),real=keys.filter(k=>personal(s,k)),used=new Set(real.map(k=>s.assets[k].parent||k))
 const empty=keys.filter(k=>!k).length
 return {sample:keys.length-real.length-empty,empty,real:real.length,repeat:real.length-new Set(real).size,unused:s.pool.filter(k=>!s.assets[k]?.parent&&!used.has(k)&&!real.includes(k)).length}
}
// Completed works are snapshots, not aliases of template drafts.
function saveWork(s,w,note='',id=null,now=Date.now()){
 if(!templates[w.id]||w.p.length!==templates[w.id].keys.length)throw Error('作品模板无效')
 const info=summary(s,w)
 if(!info.real||info.sample)throw Error('请选择个人素材，移除示例后再保存')
 const snapshot=copy(w),sig=JSON.stringify([snapshot,note])
 const previous=id?s.works.find(x=>x.id===id):s.works.find(x=>JSON.stringify([x.work,x.note])===sig)
 if(id&&!previous)throw Error('作品不存在')
 if(previous){
  if(JSON.stringify([previous.work,previous.note])!==sig){previous.work=snapshot;previous.note=note;previous.updated=now}
  return previous
 }
 const entry={id:'w'+now.toString(36)+'_'+Math.random().toString(36).slice(2),work:snapshot,note,created:now,updated:now}
 s.works.unshift(entry);return entry
}
function deleteWork(s,id){const i=s.works.findIndex(x=>x.id===id);if(i<0)return false;s.works.splice(i,1);return true}
function ticket(){
 let id=0
 return {next:()=>++id,active:x=>x===id}
}
function fit(p,b,st,asset,dx,dy,ratio,fx=0,fy=0){
 const z=Math.max(st?.36:1,Math.min(5,p.z*ratio))
 const scale=(st?Math.min:Math.max)(b.w/asset.width,b.h/asset.height)*z
 const clamp=(v,m)=>Math.max(-m,Math.min(m,v))
 p.x=clamp(fx+(p.x-fx)*z/p.z+dx,st?b.w*.6:Math.max(0,(asset.width*scale-b.w)/2))
 p.y=clamp(fy+(p.y-fy)*z/p.z+dy,st?b.h*.6:Math.max(0,(asset.height*scale-b.h)/2))
 p.z=z
}
module.exports={empty,current,focus,work,previewWork,apply,reset,undo,append,removeFromPool,assign,personal,stickers,summary,saveWork,deleteWork,ticket,fit,copy,fresh,orderFor}

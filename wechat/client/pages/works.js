// Separate completed-works collection; viewing/editing never mutates template drafts.
const S=require('../core/session'),L=require('../core/library'),M=require('../media/store')
module.exports={
 openWorks(){
  if(this.busy||this.exporting||this.data.editing||this.data.inbox||this.data.guest||this.data.worksMode)return
  this.templateState=this.s
  if(!this.localState.works.length){
   this.stop();this.setData({worksMode:true,worksEmpty:true,full:true,workControls:false});return this.arrange()
  }
  this.localState.works.sort((a,b)=>(b.updated||b.created)-(a.updated||a.created))
  return this.showWork(0)
 },
 showWork(index,direction=0){
  const entry=this.localState.works[index]
  if(!entry)return
  this.workIndex=index;this.workId=entry.id
  const s=this.newCreation();S.focus(s,entry.work.id)
  s.drafts[entry.work.id]=S.copy(entry.work);s.note=entry.note||''
  this.s=s;this.lastGoodId=undefined
  this.setData({worksMode:true,worksEmpty:false,full:true,workControls:false,editing:false})
  return this.build(false,direction)
 },
 turnWork(d){
  if(this.busy||this.data.worksEmpty||!d)return
  const next=this.workIndex+d
  if(next>=0&&next<this.localState.works.length)return this.showWork(next,d)
  this.arrange(0,180)
 },
 closeWorks(){
  if(this.busy||this.exporting||this.data.editing)return
  this.clearFull();this.s=this.templateState||this.localState;this.templateState=null;this.workId=null
  this.lastGoodId=undefined
  this.setData({worksMode:false,worksEmpty:false,full:false,workControls:false})
  return this.build()
 },
 toggleWorkControls(){if(!this.data.sheet&&!this.busy&&!this.exporting)this.setData({workControls:!this.data.workControls})},
 workOptions(){
  if(this.busy||this.exporting)return
  this.menu('作品',[require('../core/api').online&&['shareLocalWork','分享作品'],['deleteLocalWork','删除作品']])
 },
 async deleteLocalWork(){
  const id=this.workId
  const r=await M.call('showModal',{title:'删除作品？',content:'不会删除原素材或其他作品。',confirmText:'删除'})
  if(!r.confirm||id!==this.workId)return
  const own=this.localState,before=own.works.slice()
  S.deleteWork(own,id)
  try{L.save(own)}catch{own.works=before;return this.toast('删除未完成，请重试')}
  if(!own.works.length){this.workId=null;this.stop();this.clearFull();this.setData({worksEmpty:true,workControls:false});return this.arrange()}
  return this.showWork(Math.min(this.workIndex,own.works.length-1))
 },
 commitWork(w){
  const own=this.localState,old=S.copy(own.works)
  Object.assign(own.assets,this.s.assets)
  try{
   const e=S.saveWork(own,w,this.s.note,this.data.worksMode?this.workId:null)
   L.save(own);return e
  }catch(e){own.works=old;throw e}
 }
}

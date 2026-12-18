// Page-level selectors. A missing neighbour or encoder must never gate the cover.
function query(ids){
 return new Promise(resolve=>{
  const timer=setTimeout(()=>resolve([]),400)
  try{
   const q=wx.createSelectorQuery()
   for(const id of ids)q.select('#'+id).fields({node:true,size:true})
   q.exec(result=>{clearTimeout(timer);resolve(result||[])})
  }catch{clearTimeout(timer);resolve([])}
 })
}
async function bind(page,ids){
 for(const delay of [0,40,120,260]){
  await new Promise(done=>setTimeout(done,delay))
  if(page.dead)return []
  const entries=await query(ids)
  if(entries[0]?.node)return entries.map(a=>a?.node)
 }
 return []
}
function layout(page,patch){
 return new Promise(resolve=>{
  const timer=setTimeout(resolve,160)
  page.setData(patch,()=>{clearTimeout(timer);resolve()})
 })
}
module.exports={
 async onReady(){
  if(this.binding||this.dead)return
  this.binding=true
  this.stop()
  this.rows=[0,1,2].map(key=>({key,d:key-1}))
  this.arrange()
  // The Timeline single-page surface is read-only; do not depend on Canvas APIs.
  if(this.data.timelineEntry&&this.incoming){
   this.original=this.s;this.setData({inbox:true,remoteMode:true,expired:true,full:!this.data.timelineEntry,workControls:false});this.binding=false
   return this.refreshRemote()
  }
  try{
   await layout(this,{loading:true,broken:false})
   const [main,left,right]=await bind(this,['cv1','cv0','cv2'])
   if(this.dead)return
   for(const r of this.rows){
    try{
     const cv=[left,main,right][r.key]
     if(!cv)continue
     cv.width=720;cv.height=1280
     if(cv.getContext('2d'))r.cv=cv
    }catch{}
   }
   if(!this.center().cv)return this.failLoad(main?'C2':'C1')
   if(this.incoming&& !this.data.guest){
    this.original=this.s;this.setData({inbox:true,remoteMode:true,expired:true,full:!this.data.timelineEntry,workControls:false})
    return this.refreshRemote()
   }
   await this.build(true)
   if(!this.dead&&this.query.t&&!this.data.broken&&require('../core/geometry').templates[+this.query.t])this.pick()
  }catch{if(!this.dead)this.failLoad('C3')}
  finally{this.binding=false}
 },
 failLoad(code){
  this.stop()
  this.setData({loading:true,broken:true,issue:code,canReturn:!!this.s.cat||!!this.s.index[0]})
 },
 returnToCover(){
  if(this.binding)return
  const S=require('../core/session')
  S.focus(this.s,0)
  this.query={}
  return this.retryLoad()
 },
 retryLoad(){
  if(this.binding)return
  this.store.clear()
  return this.onReady()
 },
 async mountExport(video,active=()=>true){
  if(video&&!wx.createMediaRecorder)throw Error('当前微信暂不支持视频录制')
  await layout(this,{renderOutput:true,renderVideo:video})
  if(!active())return
  const [output,encoder]=await bind(this,video?['output','encoder']:['output'])
  if(this.dead||!active())return
  this.output=output||wx.createOffscreenCanvas?.({type:'2d',width:1,height:1})
  this.encoder=encoder
  if(!this.output)throw Error('导出画布未就绪 · E1')
  if(video&&!encoder)throw Error('视频画布未就绪 · E2')
 }
}

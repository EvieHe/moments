const S=require('../core/session'),G=require('../core/geometry'),M=require('../media/store'),L=require('../core/library'),T=require('../media/task')
module.exports = function createStudio(){return {
 ...require('./deck'),...require('./pick'),...require('./works'),
 data:{loading:true,cat:0,groups:G.groups,cards:[0,1,2].map(key=>({key})),wall:0,walls:[M.source({assets:{}},'wall0'),M.source({assets:{}},'wall1')],sheet:'',picker:false,full:false,editing:false,active:0,flakes:Array.from({length:36},(_,i)=>'left:'+(i*73%99)+'%;width:'+(1+i%3)+'px;height:'+(1+i%3)+'px;animation-duration:'+(10+i%10)+'s;animation-delay:-'+(i*13%19)+'s')},
 noop(){},
 onLoad(q){
  const restored=L.restore();this.localState=restored.state;this.s=q.r?S.empty():q.t?this.newCreation():this.localState;this.ticket=this.epoch=this.previewId=this.serial=0;this.store=M.makeStore()
  this.measure()
  if(q.t&&G.templates[+q.t])S.focus(this.s,+q.t)
  this.query=q;this.remoteEpoch=0;this.incoming=q.r||''
  const scene=wx.getEnterOptionsSync?.()?.scene??wx.getLaunchOptionsSync?.()?.scene
  this.setData({timelineEntry:!!this.incoming&&scene===1154})
  if(q.v&&q.v!=='1'){this.incoming='';this.query={};this.s=this.localState;this.toast('作品版本暂不支持')}
  this.pressure=()=>this.store.clear()
  wx.onMemoryWarning?.(this.pressure)
  this.shareMenu(false)
  if(restored.recovered)this.toast('部分本地素材已失效，可重新替换')
 },
 newCreation(){const s=S.empty();s.pool=this.localState.pool.slice();s.assets={...this.localState.assets};return s},
 checkpoint(commitId){
  if(this.data.inbox||this.incoming&&!this.data.guest||!this.incoming&&this.data.guest||!this.localState)return
  const own=this.localState,s=this.s
  if(this.data.worksMode){
   if(!this.data.worksEmpty){own.pool=s.pool.slice();Object.assign(own.assets,s.assets)}
   try{L.save(own)}catch{this.toast('素材未保存，请检查微信存储空间')}
   return
  }
  if(s!==own){
   // A shared template opens a fresh draft. Only the recipient's private
   // library and explicitly committed work may return to their own studio.
   own.pool=s.pool.slice();Object.assign(own.assets,s.assets)
   if(commitId!==undefined&&s.drafts[commitId]){S.apply(own,s.drafts[commitId]);S.focus(own,commitId)}
  }
  try{L.save(own)}catch{this.toast('草稿未保存，请检查微信存储空间')}
 },
 ...require('./surfaces'),
 onHide(){this.checkpoint();this.drag=null;this.hidden=true;this.stop();this.store.cancelMotion?.();if(this.data.inbox&&this.incoming)this.clearRemote()},
 onShow(){this.hidden=false;if(this.rows){if(this.incoming&&this.data.inbox)this.refreshRemote();else {this.play();const r=this.center();if(r?.w&&this.motionReady!==r.w&&!this.data.picker&&!this.data.editing)this.refreshMotion(r,this.s,r.w)}this.poll(0)}},
 onUnload(){this.checkpoint();this.dead=true;this.remoteEpoch++;clearTimeout(this.renewTimer);clearTimeout(this.pollTimer);this.stop();this.ticket++;this.epoch++;this.previewId++;clearTimeout(this.turnTimer);clearTimeout(this.noticeTimer);clearTimeout(this.previewTimer);wx.offMemoryWarning?.(this.pressure);this.store.clear()},
 onResize(){if(this.rows){this.measure();if(this.screenViewport()&&!this.data.worksEmpty)this.paint();this.arrange();if(this.screenViewport()&&!this.data.worksEmpty&&!this.data.editing)this.refreshSides()}},
 sync(){
  const s=this.s,t=S.current(s),idx=s.index[s.cat],wall=1-this.data.wall
  const changes={cat:s.cat,idx,dots:G.tabs[s.cat].map(i=>i.id),count:t.keys.length,stick:t.stick,paused:s.paused,note:s.note,readyShare:false}
  if(this.data.walls[this.data.wall]!==M.source(s,'wall'+t.id)){changes.wall=wall;changes['walls['+wall+']']=M.source(s,'wall'+t.id)}
  this.setData(changes)
  this.shareMenu(false)
 },
 toast(notice,canUndo=false){
  clearTimeout(this.noticeTimer);this.setData({notice,canUndo})
  this.noticeTimer=setTimeout(()=>this.setData({notice:''}),3100)
 },
 close(){
  if(this.exporting&&this.exportCommitted)return
  const wasPicker=this.data.picker,cancelledExport=this.exporting&&this.data.sheet==='progress',wasPublishing=this.publishing
  this.ticket++;this.previewId++;this.processing=false;this.chosen=[];this.review=null;clearTimeout(this.previewTimer)
  if(cancelledExport){
   this.exportJob=null;this.exporting=false;this.publishing=false;this.exportCommitted=false
   this.output=this.encoder=null
   this.setData({renderOutput:false,renderVideo:false,exportCommitted:false})
  }
  this.setData({sheet:'',picker:false,mark:'',hint:'',tiles:[]})
  this.arrange(0,310);if(wasPicker&&!this.exporting&&this.center()?.media)this.paint();this.play()
  if(wasPicker&&!cancelledExport&&!this.exporting){const r=this.center();if(r?.w&&this.motionReady!==r.w&&!this.data.editing)this.refreshMotion(r,this.s,r.w)}
  if(cancelledExport){const r=this.center();this.refreshMotion(r,this.s,r?.w);if(!wasPublishing)this.toast('已保存到我的作品 · 已取消导出')}
 },
 menu(title,items,hint=''){
  this.setData({sheet:'menu',title,actions:items.filter(Boolean).map(([id,text,sub=''])=>({id,text,sub})),hint})
 },
 options(){
  if(this.busy||this.exporting||this.data.editing)return
  if(this.data.worksMode)return this.workOptions()
  if(this.data.inbox||this.data.guest)return this.back()
  this.menu('Moments',[require('../core/api').online&&['manage','已发布作品'],['pause',this.s.paused?'播放':'暂停'],['note','寄语'],this.s.undo[S.current(this.s).id]&&['undo','撤销上次操作'],this.s.drafts[S.current(this.s).id]&&['reset','恢复模板']])
 },
 noteInput(e){this.pendingNote=e.detail.value},
 saveNote(){this.s.note=this.pendingNote;this.checkpoint();this.sync();this.checkReady();this.close()},
 action(e){
  const id=e.currentTarget.dataset.id
  if(id==='note'){this.pendingNote=this.s.note;return this.setData({sheet:'note',title:'寄语'})}
  this.close()
  if(id==='pause'){this.s.paused=!this.s.paused;this.checkpoint();this.sync();return this.play()}
  if(id==='reset'){S.reset(this.s,S.current(this.s).id);this.checkpoint();this.toast('已恢复模板',true);return this.build()}
  if(id==='deleteLocalWork')return this.deleteLocalWork()
  if(id==='shareLocalWork')return this.share()
  if(id==='undo')return this.undo()
  if(id==='receive')return this.receive()
  if(id==='manage')return this.manage()
  if(id==='revoke')return this.revoke()
  if(id.startsWith('work-'))return this.inspect(Number(id.slice(5)))
  if(id==='download')return this.downloads()
  this.save(id)
 },
 undo(){S.undo(this.s,S.current(this.s).id);this.checkpoint();this.setData({notice:''});this.build()},
 edit(){
  if(this.busy||this.exporting)return
  this.shareMenu(false)
  this.stop()
  this.center().w=S.copy(this.center().w)
  this.setData({editing:true,active:0,notice:'',readyShare:false,full:false});this.arrange(0,320);this.paint()
 },
 resetOne(){const w=this.center().w,j=this.data.active;w.p[j]=S.fresh(w.p[j].k);this.paint()},
 swap(){this.target=-1;this.chosen=[];this.review=null;this.setData({sheet:'swap'});this.grid()},
 doneEdit(){
  if(this.data.worksMode)try{this.commitWork(this.center().w)}catch(e){return this.toast(e.message)}
  S.apply(this.s,this.center().w);this.checkpoint(this.center().w.id);this.cancelEdit()
  if(this.data.worksMode)this.toast('作品已更新')
 },
 cancelEdit(){this.setData({editing:false,full:!!this.data.worksMode,workControls:false});this.arrange(0,300);this.build()},
 receive(){if(this.data.guest)return this.back();this.original=this.s;this.guestState=null;this.setData({inbox:true,guest:false,full:true,workControls:false});this.build(true)},
 visit(direct){
  if(this.incoming)this.clearRemote()
  const incoming=S.current(this.s)
  this.s=this.guestState||(this.incoming?this.newCreation():S.empty())
  if(!this.guestState||direct)S.focus(this.s,incoming.id)
  this.setData({inbox:false,guest:true,remoteMode:false,full:false,workControls:false})
  this.build().then(()=>{if(direct)this.pick()})
 },
 same(){this.visit(true)},
 browse(){this.visit(false)},
 back(){
  if(this.incoming){
   if(!this.data.guest)return this.visit(false)
   this.guestState=this.s;this.s=this.original;this.stop()
   this.setData({guest:false,inbox:true,remoteMode:true,expired:true,loading:true,full:true,workControls:false})
   return this.refreshRemote()
  }
  if(this.data.guest){this.guestState=this.s;this.s=this.original;this.setData({guest:false,inbox:true,full:true,workControls:false})}
  else{this.s=this.original;this.setData({guest:false,inbox:false,full:false,workControls:false})}
  this.build()
 },
 warning(){
  const {sample,empty,repeat}=S.summary(this.s,this.center().w)
  return [sample&&sample+' 格为示例',empty&&empty+' 格留空',repeat&&repeat+' 格重复'].filter(Boolean).join(' · ')
 },
 ...require('./share'),
 downloads(){
  if(this.busy||this.exporting||this.data.worksEmpty||this.data.inbox)return
  const w=this.center().w
  const counts=S.summary(this.s,w)
  if(!counts.real||counts.sample)return this.toast(this.data.worksMode?'作品素材已失效，请编辑替换后再导出':'请先选择个人素材再保存')
  const dynamic=w.id<6||w.id===7||w.p.some(p=>this.s.assets[p.k]?.motion||p.k==='frost'||p.k==='cat')
  this.setData({sheet:'export',title:'保存作品',format:dynamic?'mp4':'png',hint:this.warning()})
 },
 chooseFormat(e){this.setData({format:e.currentTarget.dataset.id})},
 confirmSave(){return this.save(this.data.format)},
 async save(type){
  if(this.exporting||this.busy||this.data.inbox||this.data.worksEmpty||!['png','gif','mp4','publish'].includes(type))return
  if(type!=='publish'){try{const w=this.center().w;this.commitWork(w);if(!this.data.worksMode&&!this.s.drafts[w.id]){S.apply(this.s,w);this.checkpoint(w.id)}}catch(e){return this.toast(e.message)}}
  if(type==='publish'){const counts=S.summary(this.s,this.center().w);if(!require('../core/api').online||counts.sample||!counts.real)return this.toast('请完成个人作品后再发布')}
  const w=S.copy(this.center().w),tk=++this.ticket,job={},session={...this.s,assets:{...this.s.assets}}
  this.exportJob=job
  const active=()=>!this.dead&&this.exportJob===job&&tk===this.ticket
  const cacheKey=JSON.stringify([type,w,this.s.note])
  let cached=type!=='publish'&&this.exportCache?.key===cacheKey?this.exportCache.path:null
  if(cached)try{wx.getFileSystemManager().accessSync(cached)}catch{cached=null}
  if(!cached&&this.lastGif){try{wx.getFileSystemManager().unlinkSync(this.lastGif)}catch{};this.lastGif=null}
  let failed=false
  this.stop();this.store.cancelMotion?.();this.exporting=true;this.publishing=type==='publish';this.exportCommitted=false
  this.setData({sheet:'progress',title:type==='publish'?'生成中':'导出作品',exportCommitted:false,percent:0,phase:'准备素材'})
  try{
   if(type==='mp4'||type==='png')await T.wait(M.privacy(),60000,'相册授权',active)
   let filePath=cached
   if(!filePath){
    await this.mountExport(type==='mp4'||type==='publish',active)
    if(!active())return
    const context={output:this.output,encoder:this.encoder,store:this.store,s:session}
    filePath=await require('../media/output').output(context,w,type==='publish'?'mp4':type,(percent,phase)=>{if(active())this.setData({percent,phase})},active)
    if(tk!==this.ticket)return
    if(type!=='publish')this.exportCache={key:cacheKey,path:filePath}
   }
   if(tk!==this.ticket)return
   this.exportCommitted=true;this.setData({exportCommitted:true})
   if(type==='publish'){this.setData({title:'提交审核',phase:'上传及提交审核',percent:95});return await this.upload(filePath,w)}
   if(type==='gif'){
    this.lastGif=filePath
    this.setData({sheet:'',title:'',phase:'',percent:100})
    await T.wait(M.call('showShareImageMenu',{path:filePath}),60000,'系统分享',active);
    if(tk===this.ticket)this.toast('作品已保存在本机 · 动图请通过系统菜单保存');return
   }
   this.setData({sheet:'',title:'',phase:'',percent:100})
   await T.wait(M.call(type==='mp4'?'saveVideoToPhotosAlbum':'saveImageToPhotosAlbum',{filePath}),60000,'相册写入',active)
   if(tk===this.ticket){this.setData({percent:100,phase:'保存完成'});this.toast('已保存到我的作品和相册')}
  }catch(e){
   if(tk===this.ticket){
    failed=true
    this.toast(type==='publish'?(e.message||'发布失败'):'作品已保存在本机 · '+(e.message||e.errMsg||'导出未完成，可重试'))
   }
  }finally{
   if(this.exportJob!==job)return
   this.exportJob=null;this.output=this.encoder=null;this.exporting=false;this.publishing=false;this.exportCommitted=false
   if(!this.dead){
    this.setData({renderOutput:false,renderVideo:false,exportCommitted:false})
    if(tk===this.ticket&&failed&&type!=='publish'){
     this.setData({sheet:'export',title:'保存作品',format:type,hint:'作品已存入我的作品，导出未完成，可重试。',percent:0,phase:''});this.play()
    }else if(tk===this.ticket)this.close();else this.play()
    const r=this.center();if(r?.w&&!this.data.picker)this.refreshMotion(r,this.s,r.w)
   }
  }
 }
}}

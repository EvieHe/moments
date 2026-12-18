const S=require('../core/session'),G=require('../core/geometry'),M=require('../media/store'),L=require('../core/library')
const samples=[...new Set(G.templates.flatMap(t=>t.keys).concat(Array.from({length:11},(_,i)=>'c'+(i+1))))]
module.exports={
 pick(){this.openPicker(-1)},
 replace(){this.openPicker(this.data.active)},
 openPicker(j){
  if(this.busy||this.exporting||this.data.picker)return
  this.stop();this.ticket++
  this.target=j;this.sourceMenu=false;this.chosen=[];this.review=null;this.beforeCut=[];this.rejected=0;this.omitted=0;this.sampleMode=false;this.repeatFill=false;this.stickerBrowse=S.current(this.s).stick&&S.stickers(this.s).length>0
  if(j<0&&S.current(this.s).keys.length>1){const t=S.current(this.s),w=this.center().w
   this.chosen=[...new Set(S.orderFor(t).map(i=>w.p[i].k).filter(k=>this.s.pool.includes(k)&&S.personal(this.s,k)&&(t.stick?this.stickerBrowse&&this.s.assets[k].sticker:!this.s.assets[k].parent)))].slice(0,t.keys.length)
  }
  this.grid()
 },
 grid(){
  const t=S.current(this.s),one=this.target>=0||t.keys.length===1,limit=one?1:t.keys.length
  const selected=this.chosen.length,review=!!this.review
  const swap=this.data.sheet==='swap'
  const keys=swap?this.center().w.p.map(p=>p.k):this.review||(this.sampleMode?[...new Set([...t.keys,...(t.stick?['c1','c2','c3','cat','frost']:['frost',...samples])])]:t.stick&&this.stickerBrowse?S.stickers(this.s):this.s.pool.filter(k=>!this.s.assets[k]?.parent)).filter(k=>!t.stick||!this.s.assets[k]?.video)
  this.keys=keys
  const tiles=keys.map((k,i)=>({key:k+'-'+i,src:M.source(this.s,k),tag:k==='frost'?'光效':k==='cat'?'GIF':this.s.assets[k]?.tag||'',order:swap?i+1:this.chosen.indexOf(k)+1}))
  let title=swap?'换位':review?'选择贴纸':this.target>=0?'替换'+(t.stick?'贴纸':'照片'):t.stick?(this.stickerBrowse?'选择贴纸':'制作贴纸'):one?'选择照片':'批量填充'
  const tag=!swap&&this.target>=0?G.handleSlot(t,this.target):''
  if(tag)title+=' · '+tag
  let mark='',hint=[this.rejected?this.rejected+' 项未识别':'',this.omitted?this.omitted+' 项超出本次 30 张贴纸上限':''].filter(Boolean).join(' · ')
  if(this.target>=0&&!swap){
   const a=G.boxes(t.id)[this.target],p=this.center().w.p[this.target],st=t.stick
   mark='left:'+((a.x+(st?p.x:0))/6)+'%;top:'+((a.y+G.Y+(st?p.y:0))*100/G.H)+'%;width:'+a.w*(st?p.z:1)/6+'%;height:'+a.h*(st?p.z:1)*100/G.H+'%;transform:translate(-50%,-50%) rotate('+((a.angle||0)+(st?p.rotation||0:0))+'deg)'
  }
  if(selected&&selected<limit)hint+=' '+(t.stick&&this.repeatFill?'循环填满 '+limit+' 格':'按顺序填入 '+selected+' 格'+(this.sampleMode?'，其余保留':'，未填示例留空'))
  if(!review&&!swap)hint+=(hint?' · ':'')+(this.sampleMode?'示例素材，不计入素材池':keys.length+' 项 · 长按移出')
  const addTile=!swap&&!review&&!this.sampleMode
  const gridH=Math.max(85,Math.min(this.height*.266,Math.ceil((keys.length+Number(addTile))/4)*((Math.min(this.width,490)-38)/4+5)))
  const canRepeat=!swap&&t.stick&&limit>1
  const sheetH=gridH+this.bottom+64+(swap?0:42)+(this.sourceMenu?38:0)+(one&&!review||swap?0:53)+(hint?31:0)+(canRepeat?30:0)
  const resize=!this.data.picker||this.sheetH!==sheetH
  this.sheetH=sheetH
  this.setData({sheet:swap?'swap':'pick',picker:true,title,tiles,gridH,selected,limit,review,mark,hint,sampleMode:!!this.sampleMode,canRepeat,repeatFill:!!this.repeatFill,poolCount:this.s.pool.length,stickerBrowse:!!this.stickerBrowse,addTile,sourceMenu:!!this.sourceMenu})
  if(resize)this.arrange(0,320)
  clearTimeout(this.previewTimer);this.previewId++
  if(!swap)this.previewTimer=setTimeout(()=>this.preview(),70)
 },
 fillOptions(){return {repeat:this.repeatFill,clearSample:!this.sampleMode&&this.chosen.length?k=>!!k&&!S.personal(this.s,k):undefined}},
 async preview(){
  const v=++this.previewId,r=this.center(),w=S.assign(r.w,this.chosen,this.target,this.fillOptions())
  if(this.data.stick&&!this.review&&!this.stickerBrowse&&this.chosen.length)return
  try{
   const m=await this.store.prepare(r.cv,this.s,w)
   if(v===this.previewId&&this.data.picker)drawPreview(r.cv,w,m)
  }catch{if(v===this.previewId)this.toast('素材未载入')}
 },
 choose(e){
  if(this.processing||!this.data.picker)return
  const i=+e.currentTarget.dataset.i,k=this.keys[i]
  if(this.data.sheet==='swap'){
   const a=this.center().w.p,j=this.data.active
   ;[a[i],a[j]]=[a[j],a[i]]
   this.setData({active:i});this.close();return
  }
  if(!k)return
  if(this.data.limit===1){this.chosen=[k];if(!this.review)return this.accept();return this.grid()}
  const at=this.chosen.indexOf(k)
  if(at>=0)this.chosen.splice(at,1)
  else if(this.chosen.length<this.data.limit)this.chosen.push(k)
  else return this.toast('最多 '+this.data.limit+' 项')
  this.grid()
 },
 retryPick(){this.review=null;this.chosen=(this.beforeCut||[]).filter(k=>this.s.pool.includes(k)||this.sampleMode);this.rejected=0;this.omitted=0;this.stickerBrowse=false;this.grid()},
 toggleSources(){if(this.processing||this.review)return;this.sourceMenu=!this.sourceMenu;this.grid()},
 toggleStickerBrowse(){if(this.processing)return;this.review=null;this.sampleMode=false;this.stickerBrowse=!this.stickerBrowse;this.chosen=[];this.grid()},
 toggleSamples(){if(this.processing||this.review)return;this.sampleMode=!this.sampleMode;if(this.sampleMode)this.stickerBrowse=false;else this.stickerBrowse=!!(this.data.stick&&S.stickers(this.s).length);this.chosen=[];this.grid()},
 toggleRepeat(){if(this.processing||!this.data.canRepeat)return;this.repeatFill=!this.repeatFill;this.grid()},
 async removePool(e){
  if(this.processing||this.review||this.sampleMode||this.data.sheet!=='pick')return
  const key=this.keys[+e.currentTarget.dataset.i]
  if(!this.s.pool.includes(key))return
  const ticket=this.ticket
  this.processing=true
  try{
   const r=await M.call('showModal',{title:'移出素材池？',content:'已生成的模板草稿不受影响。',confirmText:'移出'})
   if(ticket!==this.ticket||!r.confirm)return
   S.removeFromPool(this.s,key);this.checkpoint?.()
   this.chosen=this.chosen.filter(k=>k!==key);this.grid()
  }catch(e){if(ticket===this.ticket)this.toast('未能移出素材')}finally{if(ticket===this.ticket)this.processing=false}
 },
 clearPick(){this.chosen=this.chosen.length?[]:(this.review||this.keys||[]).slice(0,this.data.limit);this.grid()},
 examples(){const t=S.current(this.s);this.sampleMode=true;this.chosen=S.orderFor(t).map(i=>t.keys[i]);this.grid()},
 album(){return this.importFiles(false)},
 live(){return this.importFiles(true)},
 gif(){return this.importFiles(false,false,true)},
 files(){return this.importFiles(false,true)},
 async pair(){
  if(this.processing)return
  const tk=++this.ticket
  this.processing=true
  try{
   const entry=await require('../media/pair').choose(M,require('../media/motion').file)
   if(tk!==this.ticket)return
   const a=await M.ingest(entry,L.key(),true,()=>tk===this.ticket&&!this.dead)
   if(tk!==this.ticket)return
   S.append(this.s,[L.own(a)]);this.checkpoint?.();if(this.sampleMode)this.chosen=[];this.sampleMode=false;this.chosen=[...this.chosen,a.key].slice(-this.data.limit)
   this.processing=false
   if(this.data.limit===1)return this.accept()
   this.grid()
  }catch(e){if(tk===this.ticket&&!/cancel/.test(e.errMsg||''))this.toast(e.message||'配对文件读取失败')}
  finally{if(tk===this.ticket)this.processing=false}
 },
 async importFiles(live,fromFiles=false,gifOnly=false){
  if(this.processing)return
  const room=30
  const previousReview=this.review?.slice(),previousChosen=this.chosen.slice(),previousStickerBrowse=this.stickerBrowse
  this.processing=true
  const tk=++this.ticket
  let phase='choose'
  try{
   // Access must begin inside this tap. The actual privacy-protected native
   // chooser handles authorization; a separate simulated privacy call can
   // fail before the picker is even invoked and obscures the real API error.
   const A=require('../media/album')
   const result=await (fromFiles?A.chooseFiles:A.choose)(M,room,this.data.stick,gifOnly)
   phase='import'
   if(tk!==this.ticket)return
   const files=result.tempFiles,added=[],errors=[]
   this.setData({title:'导入中'})
   for(const [i,f] of files.entries()){
    if(tk!==this.ticket)return
    this.setData({title:'导入中 · '+(i+1)+'/'+files.length})
    try{const a=await M.ingest(f,L.key(),live,()=>tk===this.ticket&&!this.dead,gifOnly);if(tk!==this.ticket)return;const saved=L.own(a);S.append(this.s,[saved]);added.push(saved);this.checkpoint?.()}
    catch(e){errors.push(e.message||'素材未读取')}
   }
   if(tk!==this.ticket)return
   if(errors.length)this.toast(errors.length+' 项失败 · '+errors[0])
   if(gifOnly&&!added.length&&errors.length&&!fromFiles){
    this.grid()
    const fallback=await M.call('showModal',{title:'未取得可播放动图',content:'微信未返回原始动态图。请将 GIF 原文件发送到微信聊天，再从文件选择；静态图无法恢复运动。',confirmText:'选文件',cancelText:'取消'})
    if(tk!==this.ticket)return
    if(fallback.confirm){this.processing=false;return this.importFiles(false,true,true)}
    return
   }
   if((live||errors.some(e=>/未获取实况|未取得有效的实况|未取得配对实况/.test(e)))&&!added.length&&errors.length){
    this.grid()
    const fallback=await M.call('showModal',{title:'未取得实况运动',content:'微信未返回可播放的实况。可在 iPhone 相册将实况存储为视频后从相册导入；或选择照片与 MOV 配对文件。仅静图不会保留运动。',confirmText:'选文件',cancelText:'仅静图'})
    if(tk!==this.ticket)return
    if(fallback.confirm){this.processing=false;return this.pair()}
    if(!fallback.cancel)return
    for(const f of files.filter(f=>f.fileType!=='video')){
     if(tk!==this.ticket)return
     try{const a=await M.still(f.tempFilePath||f.path,L.key());if(tk!==this.ticket)return;const saved=L.own(a);S.append(this.s,[saved]);added.push(saved);this.checkpoint?.()}catch{}
    }
    if(!added.length)return this.toast('未能读取静态照片，请重选')
    this.toast('已按静态照片导入')
   }
   if(added.length&&this.sampleMode){this.sampleMode=false;this.chosen=[]}
   if(added.length&&this.data.stick){
    this.processing=false;this.stickerBrowse=false;this.sampleMode=false
    if(previousReview||previousStickerBrowse){this.review=previousReview||previousChosen;this.chosen=previousChosen;return this.extract(added.map(x=>x.key),true)}
    this.review=null;this.chosen=this.chosen.filter(k=>this.s.assets[k]);
   }
   this.chosen=[...new Set([...this.chosen,...added.map(x=>x.key)])].slice(0,this.data.limit)
   if(added.length&&this.data.limit===1){this.chosen=[added[0].key];this.processing=false;return this.accept()}
   this.grid()
  }catch(e){
   const A=require('../media/album')
   if(!A.cancelled(e)&&tk===this.ticket){
    if(phase!=='choose'){
     this.toast('素材导入未完成 · '+(e.errMsg||e.message||'请重试').slice(0,70))
     return
    }
    const diagnostic=await A.details(M,e)
    if(tk!==this.ticket)return
    this.toast(A.message(e))
    // A modal preserves the actual platform error for the user to report.
    try{await M.call('showModal',{title:fromFiles?'无法打开文件':'无法打开相册',content:diagnostic,showCancel:false,confirmText:'知道了'})}catch{}
   }
  }
  finally{if(tk===this.ticket){this.processing=false;if(this.data.picker&&String(this.data.title).startsWith('导入中'))this.grid()}}
 },
 async extract(batch=this.chosen.slice(),incremental=false){
  const tk=++this.ticket,keys=incremental?this.review.slice():[],initial=keys.length,previousChosen=incremental?this.chosen.slice():[],session=this.s
  this.beforeCut=incremental?[...new Set([...this.beforeCut,...batch])]:batch
  this.processing=true;this.rejected=0;this.omitted=0;this.lastCutError=''
  for(let i=0;i<batch.length;i++){
   const k=batch[i]
   if(keys.length-initial>=30){this.omitted+=batch.length-i;break}
   this.setData({title:'本机抠图 · '+(i+1)+' / '+batch.length})
   try{
    const r=await require('../media/cut').cutMany(session,k,30-(keys.length-initial),(n,total)=>{if(tk===this.ticket)this.setData({title:'本机抠图 · '+(i+1)+'/'+batch.length+(total>1?' · '+n+'/'+total:'')})},()=>tk===this.ticket)
    if(tk!==this.ticket)return
    for(const key of r.keys)if(!keys.includes(key)){
     try{if(session.assets[key]){const a=L.own(session.assets[key]);if(S.personal(session,key))S.append(session,[a]);else session.assets[key]=a;this.checkpoint?.()}keys.push(key)}catch(e){if(!session.pool.includes(key))delete session.assets[key];this.rejected++;this.lastCutError=e.message}
    }this.rejected+=r.rejected;this.omitted+=r.omitted;if(r.lastError)this.lastCutError=r.lastError
   }catch(e){this.rejected++;this.lastCutError=e.message}
   if(tk!==this.ticket)return
  }
  this.processing=false
  if(!keys.length){this.grid();return this.toast(this.lastCutError||'请重选或使用透明 PNG')}
  this.chosen=[...new Set([...previousChosen,...keys])].slice(0,this.data.limit);this.review=keys.slice();this.stickerBrowse=true;this.grid()
 },
 async accept(){
  if(!this.chosen.length||this.processing)return
  if(this.data.stick&&!this.review&&!this.stickerBrowse)return this.extract()
  const r=this.center(),w=S.assign(r.w,this.chosen,this.target,this.fillOptions()),tk=++this.ticket
  this.processing=true;this.previewId++;clearTimeout(this.previewTimer)
  try{
   const media=await this.store.prepare(r.cv,this.s,w,false,false)
   if(tk!==this.ticket)return
   this.previewId++
   this.paint({...r,w,media})
   if(!this.data.editing){S.apply(this.s,w);this.checkpoint?.(w.id)}
   r.w=w;r.media=media
   this.close()
   this.refreshMotion?.(r,this.s,w)
   if(!this.data.editing){this.checkReady();this.toast('已填充',true)}
  }catch(e){if(tk===this.ticket)this.toast(e.message)}
  finally{if(tk===this.ticket)this.processing=false}
 }
}
const drawPreview=(c,w,m)=>require('../render/draw')(c,w,m,0,true)

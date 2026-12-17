const S=require('../core/session'),M=require('../media/store'),api=require('../core/api')
const signature=p=>JSON.stringify([p.center().w,p.s.note])
const usable=w=>!!(w?.ref&&w.expires>Date.now()&&/^[A-Za-z0-9_-]{32}\.[A-Za-z0-9_-]{43}$/.test(w.ref))
const titles={pending:'审核中',active:'已发布',expired:'已过期',revoked:'已撤回',rejected:'审核未通过'}
module.exports={
 share(){
  if(this.busy||this.exporting)return
  const msg=this.warning()
  const counts=S.summary(this.s,this.center().w)
  const enabled=api.online&&!counts.sample&&counts.real>0
  this.menu('分享',[enabled&&['publish','发布动态作品','静音视频'],['sendTemplate','分享模板','不含个人内容'],['receive','好友预览','仅本机'],['download','导出作品'],api.online&&['manage','已发布作品']],
   [msg,enabled?'仅上传合成后的静音视频和寄语供审核。持链接者可查看和转发，有效期 7 天，可提前撤回，已保存副本无法追回。':api.online?'请使用个人素材并替换全部示例后发布。':'当前仅限本地体验，未连接作品托管服务。'].filter(Boolean).join('。'))
 },
 async upload(file,w){
  const record=await api.publish(file,w,this.s.note,'wx-'+Date.now()+'-'+Math.random().toString(36).slice(2))
  this.publication={id:record.id,key:signature(this),template:w.id}
  this.toast('已提交审核，可在已发布作品查看')
  this.poll(0)
 },
 poll(n){
  clearTimeout(this.pollTimer)
  if(!api.online||this.dead||!this.publication||this.hidden||n>=30)return
  const item=this.publication
  this.pollTimer=setTimeout(async()=>{
   try{
    const status=(await api.list()).find(w=>w.id===item.id)
    if(this.dead||this.publication!==item)return
    if(status?.state==='active'){
     Object.assign(item,status);this.checkReady();return
    }
    if(status&&status.state!=='pending'){this.publication=null;this.checkReady();return}
   }catch{}
   this.poll(n+1)
  },4000)
 },
 checkReady(){
  const p=this.publication
  const ok=!!(usable(p)&&this.center()?.w&&p.key===signature(this)&&!this.data.inbox&&!this.data.editing)
  this.setData({readyShare:ok})
  this.shareMenu(ok||!!(this.data.inbox&&usable(this.remoteShare)&&!this.data.expired))
 },
 shareMenu(active){
  if(this.shareMenuActive===active)return
  this.shareMenuActive=active
  try{
   if(active)wx.showShareMenu?.({menus:['shareAppMessage','shareTimeline']})
   else wx.hideShareMenu?.({menus:['shareAppMessage','shareTimeline']})
  }catch{}
 },
 async manage(){
  try{
   const works=await api.list()
   this.records=works
   this.menu('已发布作品',works.map((w,i)=>['work-'+i,new Date(w.created).toISOString().slice(0,10)+' · '+['圣诞','宠物','年度','月度'][w.template<5?0:w.template<8?1:w.template<10?2:3],titles[w.state]]),works.length?'':'暂无发布记录')
  }catch(e){this.toast(e.message||'无法查询作品')}
 },
 inspect(i){
  const record=this.records[i];this.record=record
  this.menu(titles[record.state],[record.ref&&['sendWork','转发给好友'],['active','pending'].includes(record.state)&&['revoke','撤回作品'],['manage','返回记录']])
 },
 async revoke(){
  const record=this.record
  const res=await M.call('showModal',{title:'撤回作品',content:'转发的链接也将失效，已保存的副本无法追回。',confirmText:'撤回'})
  if(!res.confirm)return
  try{
   await api.revoke(record.id)
   if(record.id===this.publication?.id)this.publication=null
   this.checkReady();this.toast('已撤回')
  }catch(e){this.toast(e.message||'撤回未完成')}
 },
 sharePayload(target){
  const current=this.publication
  const candidate=target==='work'?this.record:target==='template'?null:this.data.inbox?this.remoteShare:this.data.readyShare&&current?.key===signature(this)?current:null
  const w=usable(candidate)?candidate:null,id=w?.template??S.current(this.s).id
  const query='v=1&t='+id+(w?'&r='+encodeURIComponent(w.ref):'')
  return {title:w?'Moments · 给你的一份作品':'Moments · 做同款',query,imageUrl:M.source(this.s,'wall'+id)}
 },
 onShareAppMessage(e){
  const {query,...payload}=this.sharePayload(e?.target?.dataset?.kind)
  return {...payload,path:'/pages/studio?'+query}
 },
 onShareTimeline(){
  // WeChat opens this exact page in single-page mode; no local draft or tokens.
  return this.sharePayload()
 },
 async refreshRemote(){
  if(!this.incoming||!this.data.inbox||this.hidden)return
  clearTimeout(this.renewTimer)
  const tk=++this.remoteEpoch
  try{
   const v=await api.resolve(this.incoming)
   if(tk!==this.remoteEpoch||this.hidden||!this.data.inbox)return
   this.s.note=v.note;S.focus(this.s,v.template)
   this.remoteShare={ref:this.incoming,template:v.template,expires:v.until}
   if(!this.data.remote||this.remoteUntil-Date.now()<25000){
    const first=!this.data.remote
    if(first){this.sync();this.stop()}
    this.remoteUntil=v.until
    this.setData({remote:v.url,note:v.note,loading:false,expired:false,unavailable:''})
    if(first)this.arrange()
   }
   this.checkReady()
   this.renewTimer=setTimeout(()=>this.refreshRemote(),20000)
  }catch(e){
   if(tk!==this.remoteEpoch)return
   this.remoteShare=null;this.remoteUntil=0;this.shareMenu(false)
   this.setData({remote:'',loading:false,expired:true,note:'',unavailable:e.status===410?'作品已撤回或过期':'暂时无法查看 · 点击重试'})
   this.arrange()
  }
 },
 clearRemote(){
  this.remoteEpoch++;clearTimeout(this.renewTimer);this.remoteShare=null;this.remoteUntil=0;this.shareMenu(false)
  this.setData({remote:'',unavailable:'',expired:false})
 },
 retryRemote(){this.clearRemote();this.refreshRemote()},
 videoError(){this.remoteShare=null;this.remoteUntil=0;this.shareMenu(false);this.setData({remote:'',expired:true,unavailable:'播放中断 · 点击重试'})}
}

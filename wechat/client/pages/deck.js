const S=require('../core/session')
const G=require('../core/geometry')
const draw=require('../render/draw')
const M=require('../media/store')
const bound=(x,l,h)=>Math.max(l,Math.min(h,x))
function point(t){return [t.clientX,t.clientY]}
function gesture(t){
 let [x,y]=point(t[0]),d=0,angle=0
 if(t.length>1){const [a,b]=point(t[1]);d=Math.hypot(a-x,b-y);angle=Math.atan2(b-y,a-x);x=(x+a)/2;y=(y+b)/2}
 return {x,y,d,angle}
}
module.exports={
 measure(){
  const a=wx.getWindowInfo?wx.getWindowInfo():wx.getSystemInfoSync();let cap={}
  try{cap=wx.getMenuButtonBoundingClientRect?.()||{}}catch{}
  this.width=a.windowWidth;this.height=a.windowHeight
  this.top=cap.top>0?cap.top-3:(a.statusBarHeight||0)+3
  this.bottom=Math.max(20,a.screenHeight-(a.safeArea?.bottom||a.screenHeight))
  this.size=Math.max(100,Math.min(this.width*.755,(this.height-this.top-this.bottom-198)*.537,490))
  this.setData({top:this.top,right:cap.left>0?this.width-cap.left+6:102,bottom:this.bottom})
 },
 arrange(v=0,ms=0){
  const {full,picker,editing,inbox,timelineEntry,worksMode,worksEmpty}=this.data
  // Fullscreen uses the same 9:16 frame as preview/export. The existing wall
  // fills any remaining device area instead of stretching the actual work.
  const w=full?Math.min(this.width,this.height*9/16):this.size,h=w*16/9
  this.cy=timelineEntry?(this.height-48)/2:full?this.height/2:picker?(this.height-this.sheetH+this.top)/2:inbox?(this.height+this.top-this.bottom-66)/2:(this.height+this.top-this.bottom+11)/2
  const scale=picker?Math.max(.22,Math.min(.94,(this.height-this.sheetH-this.top-14)/h)):1
  this.gap=w*(full?1:1.03)
  const cards=this.rows.map(({key,d})=>{
   const r=d+v,u=Math.min(1,Math.abs(r)),far=Math.max(0,Math.abs(r)-1)
   const valid=!d||this.rows[key].w?.id===S.current(this.s,d).id
   const alpha=worksEmpty||!valid?0:editing||picker||inbox||worksMode?Number(!d):full?1-far:Math.max(0,1-.4*u-.61*far)
   const x=r*this.gap,y=full?0:u*w*.044
   const style='width:'+w+'px;height:'+h+'px;left:'+((this.width-w)/2)+'px;top:'+(this.cy-h/2-(full||timelineEntry?0:this.top+45))+'px;opacity:'+alpha+';z-index:'+Math.round(20-10*Math.abs(r))+';border-radius:'+(full?0:w*.09)+'px;transition:'+(ms?'transform '+ms+'ms ease-out,opacity '+ms+'ms ease-out':'none')+';transform:translate3d('+x+'px,'+y+'px,0px) scale('+scale*(1-(full?0:.08*u))+')'
   return {key,main:!d,style}
  })
  this.setData({cards})
 },
 center(){return this.rows.find(r=>!r.d)},
 async build(intro=false,direction=0){
  this.stop()
  const epoch=++this.epoch
  this.busy=true
  const s=this.s
  const center=this.center()
  async function prepare(page,r){
   const id=S.current(s,r.d).id,w=page.data.inbox||page.data.worksMode?S.work(s,id):S.previewWork(s,id)
   const media=await page.store.prepare(r.cv,s,w,false,false)
   if(epoch!==page.epoch)return false
   page.paint({...r,w,media},0,!intro||!!r.d,!!intro&&!r.d)
   r.w=w;r.media=r.d?null:media
   return true
  }
  try{
   if(!await prepare(this,center))return
   this.sync()
   this.arrange(direction*.14)
   if(this.data.full)this.extendFull(center)
   this.checkReady()
   this.play(intro)
   this.setData({loading:false,broken:false,issue:''})
   if(direction)this.arrange(0,300)
   this.refreshMotion(center,s,center.w,epoch)
  }catch(e){
   if(epoch===this.epoch){
    const code=e?.stage||'D1'
    if(this.lastGoodId!==undefined&&this.lastGoodId!==S.current(s).id){
     S.focus(s,this.lastGoodId)
     this.toast('此款载入失败 · '+code)
     return this.build(false)
    }
    this.failLoad(code)
   }
   return
  }finally{if(epoch===this.epoch)this.busy=false}
  this.lastGoodId=center.w.id
  this.checkpoint?.()
  if(this.data.inbox||this.data.worksMode)return
  // Never hold the interaction lock while decoding off-centre previews.
  this.previews=Promise.all(this.rows.filter(r=>r.d&&r.cv).map(async r=>{
   try{
    if(await prepare(this,r)&&!this.drag&&!this.data.picker&&!this.data.editing)this.arrange(0,direction?435:260)
   }catch{
    if(epoch===this.epoch){r.media=r.w=null;if(!this.drag)this.arrange()}
   }
  }))
 },
 // One low-resolution still from the actual composed work; never blur a live
 // surface or allocate an additional full-size canvas. Stale files are discarded.
 clearFull(){
  this.fullRevision=(this.fullRevision||0)+1
  const old=this.fullPath;this.fullPath=null
  if(!this.dead)this.setData({fullBackdrop:''})
  if(old)try{wx.getFileSystemManager().unlinkSync(old)}catch{}
 },
 async extendFull(r){
  this.clearFull()
  if(!r?.cv||this.data.remoteMode||this.data.worksEmpty||Math.abs(this.height/this.width-16/9)<.02)return
  const revision=this.fullRevision
  try{
   const tiny=M.canvas(12,21);tiny.getContext('2d').drawImage(r.cv,0,0,12,21)
   const blurred=M.canvas(72,128),ctx=blurred.getContext('2d')
   ctx.imageSmoothingEnabled=true;ctx.drawImage(tiny,0,0,72,128)
   const path=await M.tmp(blurred,'jpg')
   if(this.dead||!this.data.full||revision!==this.fullRevision){try{wx.getFileSystemManager().unlinkSync(path)}catch{};return}
   this.fullPath=path;this.setData({fullBackdrop:path})
  }catch{/* Existing static template wall is a bounded fallback. */}
 },
 refreshMotion(r,s,w,epoch=this.epoch){
  if(!w||!w.p.some(p=>s.assets[p.k]?.motion||p.k==='frost'||p.k==='cat'))return
  const valid=()=>!this.dead&&epoch===this.epoch&&r===this.center()&&r.w===w&&s===this.s
  this.motionTask=this.store.prepare(r.cv,s,w,false,true).then(media=>{
   if(!valid())return
   r.media=media
   if(media.issues?.length)this.toast(media.issues.length+' 个动态素材暂无法播放，显示封面；动态导出需重试')
   if(!this.data.picker&&!this.data.editing)this.play()
  }).catch(()=>{if(valid())this.toast('动态素材暂无法播放，显示封面')})
 },
 paint(r=this.center(),ms=0,still=true,reveal=false){
  if(!r.media)return
  const h=Math.round(r.cv.width*16/9)
  if(r.cv.height!==h)r.cv.height=h
  draw(r.cv,r.w,r.media,ms,still,this.data.editing&&!r.d?this.data.active:-1,reveal)
 },
 stop(){
  if(this.raf!=null){if(this.rafCanvas?.cancelAnimationFrame)this.rafCanvas.cancelAnimationFrame(this.raf);else clearTimeout(this.raf)}
  this.raf=null
 },
 play(intro=false){
  this.stop()
  const r=this.center()
  if(!r?.media||this.data.worksEmpty||this.data.remoteMode||this.hidden||this.data.picker||this.data.remote||this.exporting)return
  if(this.s.paused||this.data.editing){this.paint();return}
  const begin=Date.now(),loop=r.w.id<6||r.w.id===7||r.w.p.some(p=>this.s.assets[p.k]?.motion||p.k==='frost'||p.k==='cat')
  let previous=-100
  this.rafCanvas=r.cv.requestAnimationFrame&&r.cv.cancelAnimationFrame?r.cv:null
  const tick=()=>{
   if(this.hidden||this.dead||this.exporting||this.data.broken)return
   const t=Date.now()-begin
   if(!this.drag&&t-previous>=38){this.paint(r,t,false,intro);previous=t}
   if(t<1950||loop)this.raf=this.rafCanvas?r.cv.requestAnimationFrame(tick):setTimeout(tick,40)
  }
  tick()
 },
 expand(){
  if(this.data.editing||this.busy||this.data.expired)return
  if(this.data.worksMode||this.data.inbox)return this.toggleWorkControls()
  this.setData({full:!this.data.full})
  if(this.data.full)this.extendFull(this.center());else this.clearFull()
  if(!this.data.remoteMode)this.rows.forEach(r=>this.paint(r))
  this.arrange(0,500);this.play()
 },
 category(e){
  const next=+e.currentTarget.dataset.i
  if(this.busy||next===this.s.cat)return
  const dir=Math.sign(next-this.s.cat)
  this.s.cat=next
  return this.build(false,dir)
 },
 turn(d){
  if(this.busy)return
  if(!d)return this.arrange(0,260)
  const next=S.current(this.s,d)
  const intended=S.previewWork(this.s,next.id)
  if(!this.rows.some(r=>r.d===d&&r.cv&&r.w?.id===next.id&&JSON.stringify(r.w)===JSON.stringify(intended))){
   S.focus(this.s,next.id)
   return this.build(false,d)
  }
  this.epoch++
  this.stop();this.busy=true;this.setData({readyShare:false});this.shareMenu(false)
  this.arrange(-d,245)
  this.turnTimer=setTimeout(()=>{
   if(this.dead)return
   const t=S.current(this.s,d);S.focus(this.s,t.id)
   for(const r of this.rows){
    r.d-=d
    if(Math.abs(r.d)>1)r.d=d
   }
   this.arrange()
   this.build()
  },250)
 },
 local(a){return [(a.x-this.width/2)*600/this.size+300,(a.y-this.cy)*600/this.size+400]},
 start(e){
  if(this.busy||this.data.worksEmpty||this.data.timelineEntry||this.data.sheet||this.exporting||!e.touches.length||this.data.expired)return
  const a=gesture(e.touches)
  this.drag={...a,time:Date.now(),max:0}
  if(this.data.editing&&e.touches.length===1){
   const j=G.hit(this.center().w,...this.local(a),k=>this.center().media?.sticker(k))
   if(j>=0){this.setData({active:j});this.paint()}
  }
 },
 move(e){
  const start=this.drag
  if(!start||!e.touches.length)return
  const a=gesture(e.touches),dx=a.x-start.x,dy=a.y-start.y
  if(this.data.editing){
   const j=this.data.active,r=this.center(),p=r.w.p[j],b=G.boxes(r.w.id)[j]
   if(!p?.k||!r.media.image(p.k)){this.drag=a;return}
   const f=600/this.size,angle=-(b.angle||0)*Math.PI/180
   const rotate=(x,y)=>[x*Math.cos(angle)-y*Math.sin(angle),x*Math.sin(angle)+y*Math.cos(angle)]
   if(!!a.d===!!start.d){
    const [x,y]=this.local(start)
    const sticker=G.templates[r.w.id].stick||r.media.sticker(p.k)
    S.fit(p,b,sticker,r.media.image(p.k),...rotate(dx*f,dy*f),start.d?a.d/start.d:1,...rotate(x-b.x,y-b.y))
    if(sticker&&start.d>5&&a.d>5){const delta=Math.atan2(Math.sin(a.angle-start.angle),Math.cos(a.angle-start.angle));p.rotation=((p.rotation||0)+delta*180/Math.PI+540)%360-180}
    this.paint()
   }
   this.drag=a;return
  }
  start.max=Math.max(start.max,Math.abs(dx)+Math.abs(dy))
  if(!this.data.inbox&&Math.abs(dx)>6&&Date.now()-(this.lastDrag||0)>14){
   this.lastDrag=Date.now();this.arrange(this.data.worksMode?bound(dx/this.gap,-.28,.28):bound(dx/this.gap,-.99,.99))
  }
 },
 end(e){
  const start=this.drag
  if(!start)return
  this.drag=null
  if(this.data.editing){if(e.touches.length)this.drag=gesture(e.touches);return}
  const [x,y]=point(e.changedTouches[0]),dx=x-start.x,dy=y-start.y
  if(this.data.worksMode||this.data.inbox){
   if(this.data.worksMode&&Math.abs(dx)>Math.abs(dy)&&Math.abs(dx)>45)return this.turnWork(dx>0?-1:1)
   if(this.data.worksMode)this.arrange(0,180)
   if(start.max<12&&Math.abs(dx)+Math.abs(dy)<12)return this.toggleWorkControls()
   return
  }
  if(this.data.full&&Math.abs(dy)>55&&Math.abs(dy)>Math.abs(dx))return this.expand()
  if(!this.data.inbox&&Math.abs(dx)>Math.abs(dy)&&(Math.abs(dx)>this.size*.18||Math.abs(dx)>15&&Math.abs(dx)/Math.max(1,Date.now()-start.time)>.4))return this.turn(dx>0?-1:1)
  if(start.max>=12||Math.abs(dx)+Math.abs(dy)>=12)return this.turn(0)
  if(!this.data.full&&!this.data.inbox){
   const [u,v]=this.local({x,y})
   if(u<0||u>600)return this.turn(u<0?-1:1)
   const j=G.hit(this.center().w,u,v,k=>this.center().media?.sticker(k))
   if(j>=0)return this.openPicker(j)
  }
  this.expand()
 },
 exitFullscreen(){if(this.data.worksMode)return this.closeWorks();if(this.data.inbox)return this.back();return this.expand()},
 cancelTouch(){this.drag=null;this.arrange(0,220)}
}

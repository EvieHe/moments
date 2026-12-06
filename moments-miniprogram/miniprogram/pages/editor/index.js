const N=require('../../core/notebook');
const {openRepository}=require('../../core/repository');
const {render,hit,exportSize}=require('../../core/scene');
const {begin,step}=require('../../core/gesture');
const {createEngine}=require('../../core/wx-inference');
const V=require('../../core/viewport');
const L=require('../../core/layout');
const Lift=require('../../core/lift');
const api=(fn,opts)=>new Promise((resolve,reject)=>fn({...opts,success:resolve,fail:reject}));
const describe=e=>String(e.errMsg||e.message||e);
Page({
 data:{title:'',ready:false,busy:false,selection:'',locked:false,undoable:false,redoable:false,tray:false,stickers:[],status:'',modelReady:false,engineering:false,layoutPreview:false,lifting:false,sourceThumb:''},
 onLoad(o){this.key=o.key;this.assets={};this.undoStack=[];this.redoStack=[];this.dead=false;this.liftSerial=0;},
 onReady(){wx.createSelectorQuery().in(this).select('#paper').fields({node:true,size:true,rect:true}).exec(async result=>{
  try{const c=result&&result[0];if(!c||!c.node)throw Error('Canvas 2D unavailable');this.canvas=c.node;this.ctx=c.node.getContext('2d');this.w=c.width;this.h=c.height;this.left=c.left;this.top=c.top;
   const dpr=Math.min(2,wx.getWindowInfo?wx.getWindowInfo().pixelRatio:wx.getSystemInfoSync().pixelRatio);this.canvas.width=Math.round(this.w*dpr);this.canvas.height=Math.round(this.h*dpr);this.ctx.scale(dpr,dpr);
   this.repo=openRepository(wx);this.value=this.repo.get();const p=N.page(this.value,this.key);this.scene=p.scene;
   const book=this.value.books.find(b=>b.id===p.bookId);this.setData({title:book?book.name+' / '+(book.pages.indexOf(p.id)+1):p.date});
   for(const l of this.scene.layers)if(l.kind!=='text'&&!this.assets[l.asset])await this.decode(l.asset,this.repo.assetPath(l.asset));
   if(this.dead)return;this.fit();this.setData({ready:true,status:this.repo.recovered?'已恢复本地记录':''});this.refresh();this.draw();
  }catch(e){if(!this.dead)this.setData({status:'无法打开记录，原数据未清除：'+describe(e)});}
 });},
 onHide(){this.cancel();if(this.proposal)this.cancelLayout();},onUnload(){this.dead=true;this.abortLift();if(this.engine)this.engine.close();},
 fit(){this.vp=V.fit(this.w,this.h,this.scene);},
 fitPage(){if(this.data.busy||this.lift||this.proposal)return;this.cancel();this.fit();this.draw();},
 selected(){return this.scene&&this.scene.layers.find(l=>l.id===this.selectedId);},
 refresh(){const l=this.selected();this.setData({selection:l?l.kind:'',locked:!!(l&&l.locked),undoable:!!this.undoStack.length,redoable:!!this.redoStack.length,stickers:this.value.stickers.map(s=>({...s,src:this.repo.assetPath(s.asset)}))});},
 decode(id,path){if(this.assets[id])return Promise.resolve(this.assets[id]);return new Promise((resolve,reject)=>{const image=this.canvas.createImage();image.onload=()=>{this.assets[id]=image;resolve(image);};image.onerror=()=>reject(Error('image decode failed'));image.src=path;});},
 save(next,base=this.value){if(this.dead)throw Error('page closed');const v=N.savePage(base,this.key,next);if(JSON.stringify(v)===JSON.stringify(this.value)){this.scene=next;return;}try{this.repo.commit(v);}catch(e){this.setData({ready:false,status:'保存未确认，请重新进入页面。原文件已保留。'});throw e;}this.value=v;this.scene=next;},
 change(next,base=this.value){const before=N.clone(this.scene);if(JSON.stringify(before)===JSON.stringify(next)&&JSON.stringify(base)===JSON.stringify(this.value))return;this.save(next,base);this.undoStack.push(before);if(this.undoStack.length>30)this.undoStack.shift();this.redoStack=[];this.refresh();this.draw();},
 undo(){this.history(this.undoStack,this.redoStack);},redo(){this.history(this.redoStack,this.undoStack);},
 history(from,to){if(!this.data.ready||this.data.busy||this.lift||this.proposal||!from.length)return;this.cancel();try{const before=N.clone(this.scene),next=from[from.length-1];this.save(next);from.pop();to.push(before);this.selectedId=null;this.refresh();this.draw();}catch(e){this.setData({status:'撤销或重做未确认保存：'+describe(e)});}},
 async job(fn){if(!this.data.ready||this.data.busy||this.lift||this.proposal)return;this.cancel();this.setData({busy:true,status:''});try{await fn();}catch(e){if(!this.dead)this.setData({status:'操作未完成：'+describe(e)});}finally{if(!this.dead)this.setData({busy:false});}},
 async mediaLayer(a,kind,sourceAsset){const im=await this.decode(a.id,this.repo.assetPath(a.id)),ratio=Math.min(200/im.width,250/im.height),offset=(this.scene.layers.length%5)*9;return {id:'l_'+N.id(),kind,asset:a.id,...(sourceAsset?{sourceAsset}:{}),x:180+offset,y:220+offset,width:im.width*ratio,height:im.height*ratio,scale:1,angle:0};},
 pick(){return this.job(async()=>{const r=await api(wx.chooseMedia,{count:9,mediaType:['image'],sourceType:['album','camera']});const next=N.clone(this.scene),ids=[];let last;for(const f of r.tempFiles||[]){const a=await this.repo.importImage(f.tempFilePath);last=await this.mediaLayer(a,'photo');const i=next.layers.length%6;last.x=135+(i%2)*90;last.y=140+Math.floor(i/2)*90;next.layers.push(last);ids.push(last.id);}if(!last)return;this.selectedId=last.id;this.change(L.layout(next,{appendIds:ids}));});},
 text(){return this.job(async()=>{const l=this.selected();const current=l&&l.kind==='text'?l:null;if(current&&current.locked)return;const r=await api(wx.showModal,{title:current?'编辑文字':'添加文字',editable:true,content:current?current.text:'',placeholderText:'输入文字',confirmText:'完成'});if(!r.confirm||!r.content||!r.content.trim())return;const text=r.content.slice(0,10000),next=N.clone(this.scene);if(current){const t=next.layers.find(x=>x.id===current.id);t.text=text;t.height=Math.max(44,text.split('\n').length*22);}else{const t={id:'l_'+N.id(),kind:'text',text,x:180,y:150,width:250,height:Math.max(44,text.split('\n').length*22),scale:1,angle:0};next.layers.push(t);this.selectedId=t.id;}this.change(next);});},
 tray(){if(this.data.ready&&!this.data.busy&&!this.lift&&!this.proposal){this.cancel();this.setData({tray:!this.data.tray});}},
 noop(){},
 closeTray(){this.setData({tray:false});},
 useSticker(e){const id=e.currentTarget.dataset.id;return this.job(async()=>{const s=this.value.stickers.find(x=>x.id===id);if(!s)throw Error('sticker unavailable');const l=await this.mediaLayer({id:s.asset},'sticker',s.sourceAsset);const next=N.clone(this.scene);next.layers.push(l);this.selectedId=l.id;this.setData({tray:false});this.change(next);});},
 engineering(){this.setData({engineering:!this.data.engineering});},
 chooseModel(){return this.job(async()=>{const r=await api(wx.chooseMessageFile,{count:1,type:'file',extension:['onnx']});const f=r.tempFiles&&r.tempFiles[0];if(!f)return;const next=await createEngine(wx,f.path);if(this.dead){next.close();return;}if(this.engine)this.engine.close();this.engine=next;this.setData({modelReady:true,status:'模型加载成功 '+next.loadMs+' ms'});});},
 cut(){return this.job(async()=>{const l=this.selected();if(!l||l.kind!=='photo'||!this.engine)throw Error('需先选中照片并加载验证模型');const result=await this.engine.run(this.assets[l.asset]);const a=await this.repo.importImage(await this.png(result.canvas));const added=N.addSticker(this.value,{asset:a.id,sourceAsset:l.asset,width:a.width,height:a.height,name:''});const newLayer=await this.mediaLayer(a,'sticker',l.asset);newLayer.x=l.x+12;newLayer.y=l.y+12;const next=N.clone(this.scene);next.layers.push(newLayer);this.selectedId=newLayer.id;this.change(next,added.value);this.setData({status:'主体贴纸已保存；推理 '+result.inferMs+' ms（单主体测试）'});});},
 mutate(e){if(!this.data.ready||this.data.busy||this.lift||this.proposal)return;this.cancel();const op=e.currentTarget.dataset.op,l=this.selected();if(!l)return;const next=N.clone(this.scene),i=next.layers.findIndex(x=>x.id===l.id),t=next.layers[i];if(op==='delete'){next.layers.splice(i,1);this.selectedId=null;}else if(op==='lock'){t.locked=!t.locked;}else if(op==='copy'){if(t.locked)return;const c={...t,id:'l_'+N.id(),x:t.x+14,y:t.y+14};next.layers.splice(i+1,0,c);this.selectedId=c.id;}else if(op==='front'){next.layers.splice(i,1);next.layers.push(t);}else if(op==='back'){next.layers.splice(i,1);next.layers.unshift(t);}else return;try{this.change(next);}catch(e){this.setData({status:'修改未确认保存：'+describe(e)});}},
 screenPoints(touches){return (touches||[]).map(t=>({id:t.identifier,x:Number.isFinite(t.x)?t.x:t.clientX-this.left,y:Number.isFinite(t.y)?t.y:t.clientY-this.top}));},
 points(e){return this.screenPoints(e.touches).map(p=>({...V.point(this.vp,p),id:p.id}));},
 previewLayout(){if(!this.data.ready||this.data.busy||this.lift||!this.scene.layers.length)return;this.cancel();try{this.proposal=L.layout(this.scene);this.setData({layoutPreview:true,status:'预览排版，尚未保存'});this.draw();}catch(e){this.setData({status:'无法排版：'+describe(e)});}},
 cancelLayout(){this.proposal=null;this.setData({layoutPreview:false,status:''});this.draw();},
 applyLayout(){if(!this.proposal)return;const next=this.proposal;this.proposal=null;this.setData({layoutPreview:false,status:''});try{this.change(next);this.fit();this.draw();this.setData({status:''});}catch(e){this.setData({status:'排版未确认保存：'+describe(e)});this.draw();}},
 source(){const l=this.selected(),asset=l&&l.sourceAsset||this.lastSource;if(asset&&!this.lift&&!this.proposal&&!this.data.busy)wx.previewImage({urls:[this.repo.assetPath(asset)]});},
 sourceCorner(){if(this.lastSource&&!this.lift&&!this.proposal&&!this.data.busy)wx.previewImage({urls:[this.repo.assetPath(this.lastSource)]});},
 rail(){const current=N.page(this.value,this.key),arr=[{key:this.key,label:'当前页'}];const today=N.dateKey();if(today!==this.key)arr.push({key:today,label:'今天'});const pages=Object.values(this.value.pages).filter(p=>p.bookId&&p.id!==current.id).sort((a,b)=>b.updatedAt-a.updatedAt).slice(0,4);
  for(const p of pages){const b=this.value.books.find(b=>b.id===p.bookId);if(b)arr.push({key:p.id,label:b.name.slice(0,5)+' '+(b.pages.indexOf(p.id)+1)});}return arr;},
 overRail(p){if(p.y<this.h-58||p.y>this.h||p.x<0||p.x>=this.w)return null;const targets=this.rail();return targets[Math.min(targets.length-1,Math.floor(p.x/this.w*targets.length))].key;},
 activePaper(){return this.targetScene||this.scene;},
 activeViewport(){return this.targetVp||this.vp;},
 inside(p){const q=V.point(this.activeViewport(),p),s=this.activePaper();return p.x>=0&&p.x<this.w&&p.y>=0&&p.y<this.h-58&&q.x>=0&&q.x<=s.width&&q.y>=0&&q.y<=s.height;},
 armLift(p,l){const token=++this.liftSerial;this.lift=Lift.start(p,l.id,token);this.armTimer=setTimeout(()=>this.loadLift(token),450);},
 clearLiftTimers(){clearTimeout(this.armTimer);clearTimeout(this.dwellTimer);this.armTimer=null;this.dwellTimer=null;},
 abortLift(){this.clearLiftTimers();this.lift=null;this.targetScene=null;this.targetVp=null;this.targetLoading=false;this.targetRequest=(this.targetRequest||0)+1;this.liftSerial++;if(this.data.lifting&&!this.dead)this.setData({lifting:false});},
 async loadLift(token){const state=this.lift;if(!state||state.token!==token||state.phase!=='arming'||!this.engine)return;const photo=this.scene.layers.find(l=>l.id===state.source);if(!photo){this.abortLift();return;}
  if(this.before)this.scene=this.before;this.before=null;this.gesture=null;this.lift={...state,phase:'loading'};this.setData({lifting:true,status:'正在取贴…'});this.draw();
  try{const result=await this.engine.run(this.assets[photo.asset]);if(!this.lift||this.lift.token!==token||this.dead)return;const path=await this.png(result.canvas);if(!this.lift||this.lift.token!==token||this.dead)return;const a=await this.repo.importImage(path);if(!this.lift||this.lift.token!==token||this.dead)return;const l=await this.mediaLayer(a,'sticker',photo.asset);const asset={sticker:{asset:a.id,sourceAsset:photo.asset,width:a.width,height:a.height,name:''},layer:l};const next=Lift.ready(this.lift,token,asset);if(!next||this.dead)return;this.lift=next;this.setData({status:'拖到纸面或手帐'});this.draw();
  }catch(e){if(this.lift&&this.lift.token===token){this.abortLift();this.setData({status:'取贴未完成：'+describe(e)});this.draw();}}
 },
 scheduleTarget(){clearTimeout(this.dwellTimer);const s=this.lift;if(!s||s.phase!=='held'||!s.target||s.target===s.opened)return;const token=s.token,key=s.target;this.dwellTimer=setTimeout(()=>this.openTarget(token,key),Math.max(0,1000-(Date.now()-s.since)));},
 async openTarget(token,key){const s=this.lift;if(!s||s.token!==token||s.target!==key||!Lift.dwell(s,Date.now()))return;const request=this.targetRequest=(this.targetRequest||0)+1;this.targetLoading=true;
  try{const scene=N.page(this.value,key).scene;for(const l of scene.layers)if(l.kind!=='text')await this.decode(l.asset,this.repo.assetPath(l.asset));if(!this.lift||this.lift.token!==token||this.lift.target!==key||request!==this.targetRequest)return;this.targetScene=scene;this.targetVp=V.fit(this.w,this.h-58,scene);this.lift=Lift.opened(this.lift,key);this.draw();}
  catch(e){if(this.lift&&this.lift.token===token)this.setData({status:'无法打开目标手帐'});}finally{if(this.lift&&this.lift.token===token&&request===this.targetRequest)this.targetLoading=false;}
 },
 start(e){if(!this.data.ready||this.data.busy||this.data.tray||this.proposal)return;const raw=this.screenPoints(e.touches);if(!raw.length)return;
  if(this.lift&&raw.length>1){const was=this.lift.phase;this.abortLift();if(was!=='arming'){this.draw();return;}}
  if(this.lift)return;
  if(this.viewGesture){this.viewGesture=V.begin(this.vp,raw);return;}
  const p=this.points(e);if(!this.before){const l=hit(this.scene,p[0]);this.selectedId=l&&l.id;this.refresh();this.draw();if(!l){this.viewBefore={...this.vp};this.viewGesture=V.begin(this.vp,raw);return;}if(l.locked)return;this.before=N.clone(this.scene);if(raw.length===1&&l.kind==='photo'&&this.engine)this.armLift(raw[0],l);}
  const l=this.selected();if(l)this.gesture=begin(l,p);
 },
 move(e){const raw=this.screenPoints(e.touches);if(this.lift){const s=this.lift,p=raw.find(x=>x.id===s.touch);if(!p||raw.length!==1){this.abortLift();this.cancel();return;}const old=s.target;this.lift=Lift.update(s,p,s.phase==='held'?this.overRail(p):null,Date.now(),this.inside(p));if(!this.lift){this.abortLift();}else if(this.lift.phase!=='arming'){if(old!==this.lift.target)this.scheduleTarget();this.draw();return;}}
  if(this.viewGesture){this.vp=V.move(this.viewGesture,raw,Math.min(.15,V.fit(this.w,this.h,this.scene).zoom),5);this.draw();return;}
  if(!this.gesture)return;const p=this.points(e),l=this.selected();if(p.length&&l){Object.assign(l,V.constrain({...l,...step(this.gesture,p)},this.scene));try{this.scene=V.extend(this.scene);}catch(e){}this.draw();}
 },
 end(e){const raw=this.screenPoints(e.touches);
  if(this.lift){const s=this.lift;if(raw.some(p=>p.id===s.touch))return;const p=this.screenPoints(e.changedTouches).find(p=>p.id===s.touch);
   if(s.phase==='held'&&p&&!this.targetLoading&&Lift.canDrop(s,p,this.inside(p),!!this.overRail(p))){const key=s.opened||this.key,pos=V.point(this.activeViewport(),p),asset=s.asset;this.abortLift();try{const result=Lift.place(this.value,key,asset.sticker,asset.layer,pos);if(key===this.key){this.selectedId=result.layer.id;this.change(result.scene,result.value);}else{this.repo.commit(result.value);this.value=result.value;this.refresh();this.draw();}this.lastSource=asset.sticker.sourceAsset;this.setData({status:'已保存至目标页',sourceThumb:this.repo.assetPath(this.lastSource)});}catch(err){this.setData({ready:false,status:'保存未确认，请重新进入。'+describe(err)});this.draw();}return;}
   const arming=s.phase==='arming';this.abortLift();if(!arming){this.setData({status:''});this.draw();return;}
  }
  if(this.viewGesture){if(raw.length){this.viewGesture=V.begin(this.vp,raw);}else{this.viewGesture=null;this.viewBefore=null;}return;}
  if(!this.gesture)return;const p=this.points(e),l=this.selected();if(p.length&&l){this.gesture=begin(l,p);return;}const next=N.clone(this.scene),prior=this.before;this.gesture=null;this.before=null;this.scene=prior;try{if(JSON.stringify(next)!==JSON.stringify(prior))this.change(V.extend(next));}catch(e){this.draw();this.setData({status:'保存未确认：'+describe(e)});}
 },
 cancel(){this.abortLift();if(this.before)this.scene=this.before;if(this.viewBefore)this.vp=this.viewBefore;this.before=null;this.gesture=null;this.viewBefore=null;this.viewGesture=null;this.draw();},
 draw(){if(!this.ctx||!this.vp||!this.scene)return;const c=this.ctx;c.clearRect(0,0,this.w,this.h);try{
  const scene=this.proposal||this.activePaper(),vp=this.proposal?V.fit(this.w,this.h,scene):this.activeViewport();
  render(c,scene,this.assets,vp,this.proposal||this.lift&&this.lift.phase!=='arming'?null:this.selectedId);
  const s=this.lift;if(s&&s.phase==='held'){const photo=this.scene.layers.find(l=>l.id===s.source),im=photo&&this.assets[photo.asset];c.save();if(im){const k=Math.min(54/im.width,54/im.height);c.fillStyle='#fff';c.fillRect(8,8,62,62);c.drawImage(im,12,12,im.width*k,im.height*k);}
   const targets=this.rail(),w=this.w/targets.length;c.fillStyle='#faf9f6';c.fillRect(0,this.h-58,this.w,58);c.font='11px sans-serif';c.textAlign='center';c.textBaseline='middle';targets.forEach((t,i)=>{if(s.target===t.key){c.fillStyle='#ddd1c2';c.fillRect(i*w,this.h-58,w,58);}c.fillStyle='#51463c';c.fillText(t.label,i*w+w/2,this.h-29,w-6);});
   const held=this.assets[s.asset.layer.asset];if(held){const k=Math.min(92/held.width,92/held.height);c.drawImage(held,s.p.x-held.width*k/2,s.p.y-held.height*k/2,held.width*k,held.height*k);}c.restore();}
 }catch(e){this.setData({status:'无法渲染：'+describe(e)});}},
 async png(canvas){const r=await api(wx.canvasToTempFilePath,{canvas,fileType:'png'});if(!r.tempFilePath)throw Error('PNG unavailable');return r.tempFilePath;},
 exportImage(){return this.job(async()=>{const z=exportSize(this.scene);const c=wx.createOffscreenCanvas({type:'2d',width:z.width,height:z.height});c.width=z.width;c.height=z.height;render(c.getContext('2d'),this.scene,this.assets,{x:0,y:0,zoom:z.scale});const path=await this.png(c);await api(wx.previewImage,{urls:[path]});});}
});
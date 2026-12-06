const N=require('../../core/notebook');
const {openRepository}=require('../../core/repository');
const {render,hit,exportSize}=require('../../core/scene');
const {begin,step}=require('../../core/gesture');
const {createEngine}=require('../../core/wx-inference');
const api=(fn,opts)=>new Promise((resolve,reject)=>fn({...opts,success:resolve,fail:reject}));
const describe=e=>String(e.errMsg||e.message||e);
Page({
 data:{title:'',ready:false,busy:false,selection:'',locked:false,undoable:false,redoable:false,tray:false,stickers:[],status:'',modelReady:false,engineering:false},
 onLoad(o){this.key=o.key;this.assets={};this.undoStack=[];this.redoStack=[];this.dead=false;},
 onReady(){wx.createSelectorQuery().in(this).select('#paper').fields({node:true,size:true,rect:true}).exec(async result=>{
  try{const c=result&&result[0];if(!c||!c.node)throw Error('Canvas 2D unavailable');this.canvas=c.node;this.ctx=c.node.getContext('2d');this.w=c.width;this.h=c.height;this.left=c.left;this.top=c.top;
   const dpr=Math.min(2,wx.getWindowInfo?wx.getWindowInfo().pixelRatio:wx.getSystemInfoSync().pixelRatio);this.canvas.width=Math.round(this.w*dpr);this.canvas.height=Math.round(this.h*dpr);this.ctx.scale(dpr,dpr);
   this.repo=openRepository(wx);this.value=this.repo.get();const p=N.page(this.value,this.key);this.scene=p.scene;
   const book=this.value.books.find(b=>b.id===p.bookId);this.setData({title:book?book.name+' / '+(book.pages.indexOf(p.id)+1):p.date});
   for(const l of this.scene.layers)if(l.kind!=='text'&&!this.assets[l.asset])await this.decode(l.asset,this.repo.assetPath(l.asset));
   if(this.dead)return;this.fit();this.setData({ready:true,status:this.repo.recovered?'已恢复本地记录':''});this.refresh();this.draw();
  }catch(e){if(!this.dead)this.setData({status:'无法打开记录，原数据未清除：'+describe(e)});}
 });},
 onHide(){this.cancel();},onUnload(){this.dead=true;if(this.engine)this.engine.close();},
 fit(){const z=Math.min(this.w/this.scene.width,this.h/this.scene.height);this.vp={x:(this.w-this.scene.width*z)/2,y:(this.h-this.scene.height*z)/2,zoom:z};},
 selected(){return this.scene&&this.scene.layers.find(l=>l.id===this.selectedId);},
 refresh(){const l=this.selected();this.setData({selection:l?l.kind:'',locked:!!(l&&l.locked),undoable:!!this.undoStack.length,redoable:!!this.redoStack.length,stickers:this.value.stickers.map(s=>({...s,src:this.repo.assetPath(s.asset)}))});},
 decode(id,path){if(this.assets[id])return Promise.resolve(this.assets[id]);return new Promise((resolve,reject)=>{const image=this.canvas.createImage();image.onload=()=>{this.assets[id]=image;resolve(image);};image.onerror=()=>reject(Error('image decode failed'));image.src=path;});},
 save(next,base=this.value){if(this.dead)throw Error('page closed');const v=N.savePage(base,this.key,next);if(JSON.stringify(v)===JSON.stringify(this.value)){this.scene=next;return;}try{this.repo.commit(v);}catch(e){this.setData({ready:false,status:'保存未确认，请重新进入页面。原文件已保留。'});throw e;}this.value=v;this.scene=next;},
 change(next,base=this.value){const before=N.clone(this.scene);if(JSON.stringify(before)===JSON.stringify(next)&&JSON.stringify(base)===JSON.stringify(this.value))return;this.save(next,base);this.undoStack.push(before);if(this.undoStack.length>30)this.undoStack.shift();this.redoStack=[];this.refresh();this.draw();},
 undo(){this.history(this.undoStack,this.redoStack);},redo(){this.history(this.redoStack,this.undoStack);},
 history(from,to){if(!this.data.ready||this.data.busy||!from.length)return;this.cancel();try{const before=N.clone(this.scene),next=from[from.length-1];this.save(next);from.pop();to.push(before);this.selectedId=null;this.refresh();this.draw();}catch(e){this.setData({status:'撤销或重做未确认保存：'+describe(e)});}},
 async job(fn){if(!this.data.ready||this.data.busy)return;this.cancel();this.setData({busy:true,status:''});try{await fn();}catch(e){if(!this.dead)this.setData({status:'操作未完成：'+describe(e)});}finally{if(!this.dead)this.setData({busy:false});}},
 async mediaLayer(a,kind,sourceAsset){const im=await this.decode(a.id,this.repo.assetPath(a.id)),ratio=Math.min(200/im.width,250/im.height),offset=(this.scene.layers.length%5)*9;return {id:'l_'+N.id(),kind,asset:a.id,...(sourceAsset?{sourceAsset}:{}),x:180+offset,y:220+offset,width:im.width*ratio,height:im.height*ratio,scale:1,angle:0};},
 pick(){return this.job(async()=>{const r=await api(wx.chooseMedia,{count:9,mediaType:['image'],sourceType:['album','camera']});const next=N.clone(this.scene);let last;for(const f of r.tempFiles||[]){const a=await this.repo.importImage(f.tempFilePath);last=await this.mediaLayer(a,'photo');const i=next.layers.length%6;last.x=135+(i%2)*90;last.y=140+Math.floor(i/2)*90;next.layers.push(last);}if(!last)return;this.selectedId=last.id;this.change(next);});},
 text(){return this.job(async()=>{const l=this.selected();const current=l&&l.kind==='text'?l:null;if(current&&current.locked)return;const r=await api(wx.showModal,{title:current?'编辑文字':'添加文字',editable:true,content:current?current.text:'',placeholderText:'输入文字',confirmText:'完成'});if(!r.confirm||!r.content||!r.content.trim())return;const text=r.content.slice(0,10000),next=N.clone(this.scene);if(current){const t=next.layers.find(x=>x.id===current.id);t.text=text;t.height=Math.max(44,text.split('\n').length*22);}else{const t={id:'l_'+N.id(),kind:'text',text,x:180,y:150,width:250,height:Math.max(44,text.split('\n').length*22),scale:1,angle:0};next.layers.push(t);this.selectedId=t.id;}this.change(next);});},
 tray(){if(this.data.ready&&!this.data.busy){this.cancel();this.setData({tray:!this.data.tray});}},
 noop(){},
 closeTray(){this.setData({tray:false});},
 useSticker(e){const id=e.currentTarget.dataset.id;return this.job(async()=>{const s=this.value.stickers.find(x=>x.id===id);if(!s)throw Error('sticker unavailable');const l=await this.mediaLayer({id:s.asset},'sticker',s.sourceAsset);const next=N.clone(this.scene);next.layers.push(l);this.selectedId=l.id;this.setData({tray:false});this.change(next);});},
 engineering(){this.setData({engineering:!this.data.engineering});},
 chooseModel(){return this.job(async()=>{const r=await api(wx.chooseMessageFile,{count:1,type:'file',extension:['onnx']});const f=r.tempFiles&&r.tempFiles[0];if(!f)return;const next=await createEngine(wx,f.path);if(this.dead){next.close();return;}if(this.engine)this.engine.close();this.engine=next;this.setData({modelReady:true,status:'模型加载成功 '+next.loadMs+' ms'});});},
 cut(){return this.job(async()=>{const l=this.selected();if(!l||l.kind!=='photo'||!this.engine)throw Error('需先选中照片并加载验证模型');const result=await this.engine.run(this.assets[l.asset]);const a=await this.repo.importImage(await this.png(result.canvas));const added=N.addSticker(this.value,{asset:a.id,sourceAsset:l.asset,width:a.width,height:a.height,name:''});const newLayer=await this.mediaLayer(a,'sticker',l.asset);newLayer.x=l.x+12;newLayer.y=l.y+12;const next=N.clone(this.scene);next.layers.push(newLayer);this.selectedId=newLayer.id;this.change(next,added.value);this.setData({status:'主体贴纸已保存；推理 '+result.inferMs+' ms（单主体测试）'});});},
 mutate(e){if(!this.data.ready||this.data.busy)return;this.cancel();const op=e.currentTarget.dataset.op,l=this.selected();if(!l)return;const next=N.clone(this.scene),i=next.layers.findIndex(x=>x.id===l.id),t=next.layers[i];if(op==='delete'){next.layers.splice(i,1);this.selectedId=null;}else if(op==='lock'){t.locked=!t.locked;}else if(op==='copy'){if(t.locked)return;const c={...t,id:'l_'+N.id(),x:t.x+14,y:t.y+14};next.layers.splice(i+1,0,c);this.selectedId=c.id;}else if(op==='front'){next.layers.splice(i,1);next.layers.push(t);}else if(op==='back'){next.layers.splice(i,1);next.layers.unshift(t);}else return;try{this.change(next);}catch(e){this.setData({status:'修改未确认保存：'+describe(e)});}},
 points(e){return (e.touches||[]).map(t=>{const x=Number.isFinite(t.x)?t.x:t.clientX-this.left,y=Number.isFinite(t.y)?t.y:t.clientY-this.top;return {id:t.identifier,x:(x-this.vp.x)/this.vp.zoom,y:(y-this.vp.y)/this.vp.zoom};});},
 start(e){if(!this.data.ready||this.data.busy||this.data.tray)return;const p=this.points(e);if(!p.length)return;if(!this.before){const l=hit(this.scene,p[0]);this.selectedId=l&&l.id;this.refresh();this.draw();if(!l||l.locked)return;this.before=N.clone(this.scene);}const l=this.selected();if(l)this.gesture=begin(l,p);},
 move(e){if(!this.gesture)return;const p=this.points(e),l=this.selected();if(p.length&&l){Object.assign(l,step(this.gesture,p));this.draw();}},
 end(e){if(!this.gesture)return;const p=this.points(e),l=this.selected();if(p.length&&l){this.gesture=begin(l,p);return;}const next=N.clone(this.scene),prior=this.before;this.gesture=null;this.before=null;this.scene=prior;try{this.change(next);}catch(e){this.draw();this.setData({status:'保存未确认：'+describe(e)});}},
 cancel(){if(this.before)this.scene=this.before;this.before=null;this.gesture=null;this.draw();},
 draw(){if(!this.ctx||!this.vp)return;this.ctx.clearRect(0,0,this.w,this.h);try{render(this.ctx,this.scene,this.assets,this.vp,this.selectedId);}catch(e){this.setData({status:'无法渲染：'+describe(e)});}},
 async png(canvas){const r=await api(wx.canvasToTempFilePath,{canvas,fileType:'png'});if(!r.tempFilePath)throw Error('PNG unavailable');return r.tempFilePath;},
 exportImage(){return this.job(async()=>{const z=exportSize(this.scene);const c=wx.createOffscreenCanvas({type:'2d',width:z.width,height:z.height});c.width=z.width;c.height=z.height;render(c.getContext('2d'),this.scene,this.assets,{x:0,y:0,zoom:z.scale});const path=await this.png(c);await api(wx.previewImage,{urls:[path]});});}
});
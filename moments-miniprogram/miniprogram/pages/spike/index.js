const {begin,step}=require('../../core/gesture');
const {render,hit,exportSize}=require('../../core/scene');
const {createStorage}=require('../../core/wx-storage');
const {createEngine}=require('../../core/wx-inference');
const describe=e=>String(e.errMsg||e.message||e);
const api=(fn,opts)=>new Promise((resolve,reject)=>fn({...opts,success:resolve,fail:reject}));
const clone=x=>JSON.parse(JSON.stringify(x));
Page({
 data:{ready:false,busy:false,hasImage:false,canCut:false,modelReady:false,status:'等待 Canvas 初始化'},
 onReady(){
  this.assets={};this.scene={width:360,height:480,layers:[]};this.dead=false;
  wx.createSelectorQuery().select('#paper').fields({node:true,size:true,rect:true}).exec(async res=>{
   try{
    const item=res&&res[0];if(!item||!item.node)throw Error('Canvas 2D unavailable');
    this.canvas=item.node;this.ctx=this.canvas.getContext('2d');this.w=item.width;this.h=item.height;this.left=item.left;this.top=item.top;
    this.dpr=Math.min(wx.getWindowInfo?wx.getWindowInfo().pixelRatio:wx.getSystemInfoSync().pixelRatio,2);
    this.canvas.width=Math.round(this.w*this.dpr);this.canvas.height=Math.round(this.h*this.dpr);this.ctx.scale(this.dpr,this.dpr);
    this.zoom=Math.min(this.w/360,this.h/480);this.vp={x:(this.w-360*this.zoom)/2,y:(this.h-480*this.zoom)/2,zoom:this.zoom};
    this.db=createStorage(wx);const saved=this.db.get();if(saved){for(const l of saved.layers)if(l.kind!=='text'&&!this.assets[l.asset])await this.decode(l.asset,this.db.assetPath(l.asset));this.scene=saved;}
    this.setData({ready:true,status:this.db.recovered?'已从上一代快照恢复':'本地验证环境就绪'});this.refresh();this.draw();
   }catch(e){this.setData({status:'初始化失败，原数据未清除：'+describe(e)});}
  });
 },
 onHide(){this.cancel();},
 onUnload(){this.dead=true;if(this.engine)this.engine.close();},
 refresh(){const l=this.selected();this.setData({hasImage:this.scene.layers.length>0,canCut:!!l&&l.kind==='photo'});},
 selected(){return this.scene.layers.find(l=>l.id===this.selectedId);},
 async job(fn){if(!this.data.ready||this.data.busy)return;this.cancel();this.setData({busy:true});try{await fn();}catch(e){if(!this.dead)this.setData({status:'操作未确认成功：'+describe(e)});}finally{if(!this.dead)this.setData({busy:false});}},
 decode(id,path){return new Promise((resolve,reject)=>{const im=this.canvas.createImage();im.onload=()=>{this.assets[id]=im;resolve(im);};im.onerror=()=>reject(Error('image decode failed'));im.src=path;});},
 commit(next){try{this.db.commit(next);}catch(e){this.setData({ready:false,status:'保存状态不确定，请重新进入验证页恢复；原始文件保留'});throw e;}this.scene=next;this.refresh();this.draw();},
 async addImage(path,kind){const asset=await this.db.importImage(path);const im=await this.decode(asset.id,asset.path);const ratio=Math.min(216/im.width,300/im.height);const id='l_'+Date.now()+'_'+Math.random().toString(36).slice(2);const l={id,kind,asset:asset.id,x:180,y:240,width:im.width*ratio,height:im.height*ratio,scale:1,angle:0};if(kind==='sticker'){const from=this.selected();if(from)l.sourceAsset=from.asset;l.x=210;l.y=260;}
  if(this.dead)throw Error('page closed; asset retained without a scene commit');const next=clone(this.scene);next.layers.push(l);this.selectedId=id;this.commit(next);
 },
 pick(){return this.job(async()=>{const r=await api(wx.chooseMedia,{count:1,mediaType:['image'],sourceType:['album','camera']});if(!r.tempFiles||!r.tempFiles[0])return;await this.addImage(r.tempFiles[0].tempFilePath,'photo');this.setData({status:'照片已写入本地验证库'});});},
 chooseModel(){return this.job(async()=>{const r=await api(wx.chooseMessageFile,{count:1,type:'file',extension:['onnx']});const f=r.tempFiles&&r.tempFiles[0];if(!f)return;const next=await createEngine(wx,f.path);if(this.dead){next.close();return;}if(this.engine)this.engine.close();this.engine=next;this.setData({modelReady:true,status:'真实模型加载成功 '+next.loadMs+' ms'});});},
 cut(){return this.job(async()=>{if(!this.engine)throw Error('load verified ONNX first');const l=this.selected();if(!l||l.kind!=='photo')throw Error('select original photo');const result=await this.engine.run(this.assets[l.asset]);const path=await this.png(result.canvas);await this.addImage(path,'sticker');this.setData({status:'主体蒙版已生成；推理 '+result.inferMs+' ms / 总计 '+result.totalMs+' ms（单次，非多物件）'});});},
 async png(canvas){const r=await api(wx.canvasToTempFilePath,{canvas,fileType:'png'});if(!r.tempFilePath)throw Error('PNG export returned no file');return r.tempFilePath;},
 points(e){return (e.touches||[]).map(t=>{const x=Number.isFinite(t.x)?t.x:t.clientX-this.left,y=Number.isFinite(t.y)?t.y:t.clientY-this.top;return {id:t.identifier,x:(x-this.vp.x)/this.zoom,y:(y-this.vp.y)/this.zoom};});},
 start(e){if(!this.data.ready||this.data.busy)return;const p=this.points(e);if(!p.length)return;if(!this.before){const l=hit(this.scene,p[0]);this.selectedId=l&&l.id;this.refresh();this.draw();if(!l||l.locked)return;this.before=clone(this.scene);}const l=this.selected();if(l)this.gesture=begin(l,p);},
 move(e){if(!this.gesture)return;const p=this.points(e),l=this.selected();if(!p.length||!l)return;Object.assign(l,step(this.gesture,p));this.draw();},
 end(e){if(!this.gesture)return;const p=this.points(e),l=this.selected();if(p.length&&l){this.gesture=begin(l,p);return;}const next=clone(this.scene),prior=this.before;this.gesture=null;this.before=null;this.scene=prior;try{this.commit(next);}catch(e){this.draw();this.setData({status:'保存未确认，请重新进入验证页：'+describe(e)});}},
 cancel(){if(this.before)this.scene=this.before;this.before=null;this.gesture=null;this.draw();},
 draw(){if(!this.ctx||!this.vp)return;this.ctx.clearRect(0,0,this.w,this.h);try{render(this.ctx,this.scene,this.assets,this.vp,this.selectedId);}catch(e){this.setData({status:'画布渲染失败：'+describe(e)});}},
 exportImage(){return this.job(async()=>{const z=exportSize(this.scene);const c=wx.createOffscreenCanvas({type:'2d',width:z.width,height:z.height});c.width=z.width;c.height=z.height;render(c.getContext('2d'),this.scene,this.assets,{x:0,y:0,zoom:z.scale});const path=await this.png(c);await api(wx.previewImage,{urls:[path]});});}
});
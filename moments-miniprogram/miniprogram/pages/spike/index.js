const {begin,step}=require('../../core/gesture');
Page({
 data:{ready:false,hasImage:false,status:'等待 Canvas 初始化'},
 onReady(){
  wx.createSelectorQuery().select('#paper').fields({node:true,size:true,rect:true}).exec(res=>{
   const item=res&&res[0]; if(!item||!item.node){this.setData({status:'Canvas 2D 不可用'});return;}
   this.canvas=item.node; this.ctx=this.canvas.getContext('2d'); this.w=item.width; this.h=item.height;
   this.left=item.left;this.top=item.top;
   const dpr=Math.min(wx.getWindowInfo?wx.getWindowInfo().pixelRatio:wx.getSystemInfoSync().pixelRatio,2);
   this.canvas.width=Math.round(this.w*dpr); this.canvas.height=Math.round(this.h*dpr);
   this.ctx.scale(dpr,dpr);this.setData({ready:true,status:'选择真实照片，单指移动、双指旋转缩放'});this.draw();
  });
 },
 pick(){
  if(!this.canvas)return;
  wx.chooseMedia({count:1,mediaType:['image'],sourceType:['album','camera'],success:r=>{
   const file=r.tempFiles&&r.tempFiles[0];if(!file)return;
   const image=this.canvas.createImage();
   image.onload=()=>{this.image=image;this.gesture=null;this.before=null;this.pose={x:this.w/2,y:this.h/2,scale:1,angle:0};this.setData({hasImage:true,status:'照片导入成功（仅本次会话）'});this.draw();};
   image.onerror=()=>this.setData({status:'照片解码失败'});
   image.src=file.tempFilePath;
  },fail:e=>this.setData({status:'未导入照片：'+(e.errMsg||'已取消')})});
 },
 points(e){return (e.touches||[]).map(t=>({id:t.identifier,x:Number.isFinite(t.x)?t.x:t.clientX-this.left,y:Number.isFinite(t.y)?t.y:t.clientY-this.top}));},
 start(e){if(!this.image)return;const p=this.points(e);if(!p.length)return;if(!this.before)this.before={...this.pose};this.gesture=begin(this.pose,p);},
 move(e){if(!this.gesture)return;const p=this.points(e);if(!p.length)return;this.pose=step(this.gesture,p);this.draw();},
 end(e){if(!this.gesture)return;const p=this.points(e);if(p.length){this.gesture=begin(this.pose,p);}else{this.gesture=null;this.before=null;}},
 cancel(){if(this.before)this.pose=this.before;this.before=null;this.gesture=null;this.draw();},
 draw(){if(!this.ctx)return;const c=this.ctx;c.clearRect(0,0,this.w,this.h);c.fillStyle='#fffdf8';c.fillRect(0,0,this.w,this.h);if(!this.image)return;
 const {x,y,scale,angle}=this.pose;const ratio=Math.min(this.w*.66/this.image.width,this.h*.66/this.image.height);const w=this.image.width*ratio,h=this.image.height*ratio;
 c.save();c.translate(x,y);c.rotate(angle);c.scale(scale,scale);c.drawImage(this.image,-w/2,-h/2,w,h);c.restore();
 },
 exportImage(){if(!this.image)return;wx.canvasToTempFilePath({canvas:this.canvas,fileType:'png',success:r=>wx.previewImage({urls:[r.tempFilePath]}),fail:e=>this.setData({status:'导出失败：'+(e.errMsg||'未知原因')})},this);}
});
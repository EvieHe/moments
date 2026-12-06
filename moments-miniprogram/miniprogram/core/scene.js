function sceneModule(){
 const finite=n=>typeof n==='number'&&Number.isFinite(n);
 function validate(scene){
  if(!scene||!finite(scene.width)||!finite(scene.height)||scene.width<=0||scene.height<=0||scene.width>8192||scene.height>32768||!Array.isArray(scene.layers)||scene.layers.length>2000)throw Error('invalid scene');
  const ids=new Set();
  for(const l of scene.layers){
   if(!l||typeof l.id!=='string'||!l.id||ids.has(l.id)||!['photo','sticker','text'].includes(l.kind)||![l.x,l.y,l.width,l.height,l.scale,l.angle].every(finite)||l.width<=0||l.height<=0||l.scale<.2||l.scale>8||Math.abs(l.x)>1e5||Math.abs(l.y)>1e5||l.width>32768||l.height>32768)throw Error('invalid layer');
   if(l.kind==='text'){if(typeof l.text!=='string'||l.text.length>10000)throw Error('invalid text');}
   else if(typeof l.asset!=='string'||!/^m_[a-z0-9_-]{1,100}$/.test(l.asset))throw Error('invalid asset');
   if(l.sourceAsset!==undefined&&(typeof l.sourceAsset!=='string'||!/^m_[a-z0-9_-]{1,100}$/.test(l.sourceAsset)))throw Error('invalid source asset');
   ids.add(l.id);
  }return scene;
 }
 function localPoint(l,p){const x=(p.x-l.x)/l.scale,y=(p.y-l.y)/l.scale,c=Math.cos(l.angle),s=Math.sin(l.angle);return {x:x*c+y*s,y:-x*s+y*c};}
 function hit(scene,p){for(let i=scene.layers.length-1;i>=0;i--){const l=scene.layers[i],q=localPoint(l,p);if(Math.abs(q.x)<=l.width/2&&Math.abs(q.y)<=l.height/2)return l;}return null;}
 function render(ctx,scene,assets,viewport={x:0,y:0,zoom:1},selected){
  validate(scene);ctx.save();try{ctx.translate(viewport.x,viewport.y);ctx.scale(viewport.zoom,viewport.zoom);
  ctx.fillStyle='#fffdf8';ctx.fillRect(0,0,scene.width,scene.height);
  for(const l of scene.layers){ctx.save();try{ctx.translate(l.x,l.y);ctx.rotate(l.angle);ctx.scale(l.scale,l.scale);
  if(l.kind==='text'){ctx.fillStyle='#322d28';ctx.font='16px sans-serif';ctx.textBaseline='top';const lines=l.text.split('\n');for(let i=0;i<lines.length;i++)ctx.fillText(lines[i],-l.width/2,-l.height/2+i*22,l.width);}
  else{const img=assets[l.asset];if(!img)throw Error('missing decoded asset: '+l.asset);ctx.drawImage(img,-l.width/2,-l.height/2,l.width,l.height);}
  if(l.id===selected){ctx.strokeStyle='#8b7964';ctx.lineWidth=1/(viewport.zoom*l.scale);ctx.setLineDash([4/(viewport.zoom*l.scale),3/(viewport.zoom*l.scale)]);ctx.strokeRect(-l.width/2,-l.height/2,l.width,l.height);}
  }finally{ctx.restore();}}
  }finally{ctx.restore();}
 }
 function exportSize(scene,maxPixels=4000000,maxSide=4096){validate(scene);const k=Math.min(2,maxSide/scene.width,maxSide/scene.height,Math.sqrt(maxPixels/(scene.width*scene.height)));return {width:Math.max(1,Math.floor(scene.width*k)),height:Math.max(1,Math.floor(scene.height*k)),scale:k};}
 return {validate,localPoint,hit,render,exportSize};
}
module.exports=sceneModule();

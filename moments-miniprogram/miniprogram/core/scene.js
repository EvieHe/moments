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
   if(l.shape!==undefined&&(l.kind!=='photo'||!['rectangle','rounded','circle','star','stamp'].includes(l.shape)))throw Error('invalid photo shape');
   if(l.edge!==undefined&&(l.kind!=='sticker'||![0,2,4,6].includes(l.edge)))throw Error('invalid sticker edge');
   if(l.fontSize!==undefined&&(l.kind!=='text'||![14,18,24,30].includes(l.fontSize)))throw Error('invalid font size');
   for(const key of ['color','edgeColor'])if(l[key]!==undefined&&!/^#[0-9a-f]{6}$/i.test(l[key]))throw Error('invalid color');
   ids.add(l.id);
  }return scene;
 }
 function localPoint(l,p){const x=(p.x-l.x)/l.scale,y=(p.y-l.y)/l.scale,c=Math.cos(l.angle),s=Math.sin(l.angle);return {x:x*c+y*s,y:-x*s+y*c};}
 function hit(scene,p){for(let i=scene.layers.length-1;i>=0;i--){const l=scene.layers[i],q=localPoint(l,p);if(Math.abs(q.x)<=l.width/2&&Math.abs(q.y)<=l.height/2)return l;}return null;}
 function clipPhoto(c,l){const w=l.width,h=l.height,x=-w/2,y=-h/2;c.beginPath();if(l.shape==='circle'){c.ellipse(0,0,w/2,h/2,0,0,Math.PI*2);}else if(l.shape==='star'){for(let i=0;i<10;i++){const a=-Math.PI/2+i*Math.PI/5,k=i%2?.48:1;const px=Math.cos(a)*w/2*k,py=Math.sin(a)*h/2*k;i?c.lineTo(px,py):c.moveTo(px,py);}}else if(l.shape==='rounded'){const r=Math.min(w,h)*.14;c.moveTo(x+r,y);c.lineTo(x+w-r,y);c.quadraticCurveTo(x+w,y,x+w,y+r);c.lineTo(x+w,y+h-r);c.quadraticCurveTo(x+w,y+h,x+w-r,y+h);c.lineTo(x+r,y+h);c.quadraticCurveTo(x,y+h,x,y+h-r);c.lineTo(x,y+r);c.quadraticCurveTo(x,y,x+r,y);}else if(l.shape==='stamp'){const r=Math.min(w,h)/22;const points=[[x,y],[x+w,y],[x+w,y+h],[x,y+h],[x,y]];c.moveTo(x,y);for(let i=0;i<4;i++){const [a,b]=points[i],[d,e]=points[i+1],n=Math.max(2,Math.round(Math.hypot(d-a,e-b)/(r*2)));for(let j=0;j<n;j++){const u=j/n,v=(j+.5)/n,t=(j+1)/n;c.lineTo(a+(d-a)*u,b+(e-b)*u);c.lineTo(a+(d-a)*v-(e-b)/Math.hypot(d-a,e-b)*r,b+(e-b)*v+(d-a)/Math.hypot(d-a,e-b)*r);c.lineTo(a+(d-a)*t,b+(e-b)*t);}}}else{c.rect(x,y,w,h);}c.closePath();c.clip();}
 function render(ctx,scene,assets,viewport={x:0,y:0,zoom:1},selected){
  validate(scene);ctx.save();try{ctx.translate(viewport.x,viewport.y);ctx.scale(viewport.zoom,viewport.zoom);
  ctx.fillStyle='#fffdf8';ctx.fillRect(0,0,scene.width,scene.height);
  for(const l of scene.layers){ctx.save();try{ctx.translate(l.x,l.y);ctx.rotate(l.angle);ctx.scale(l.scale,l.scale);
  if(l.kind==='text'){ctx.fillStyle=l.color||'#322d28';ctx.font=(l.fontSize||16)+'px sans-serif';ctx.textBaseline='top';const lines=l.text.split('\n');for(let i=0;i<lines.length;i++)ctx.fillText(lines[i],-l.width/2,-l.height/2+i*((l.fontSize||16)+6),l.width);}
  else{const img=assets[l.asset];if(!img)throw Error('missing decoded asset: '+l.asset);ctx.save();try{if(l.kind==='photo'&&l.shape&&l.shape!=='rectangle')clipPhoto(ctx,l);if(l.kind==='sticker'&&l.edge){ctx.shadowColor=l.edgeColor||'#ffffff';ctx.shadowBlur=0;for(let i=0;i<12;i++){ctx.shadowOffsetX=Math.cos(i*Math.PI/6)*l.edge*viewport.zoom*l.scale;ctx.shadowOffsetY=Math.sin(i*Math.PI/6)*l.edge*viewport.zoom*l.scale;ctx.drawImage(img,-l.width/2,-l.height/2,l.width,l.height);}ctx.shadowColor='transparent';ctx.shadowOffsetX=0;ctx.shadowOffsetY=0;}ctx.drawImage(img,-l.width/2,-l.height/2,l.width,l.height);}finally{ctx.restore();}}
  if(l.id===selected){ctx.strokeStyle='#8b7964';ctx.lineWidth=1/(viewport.zoom*l.scale);ctx.setLineDash([4/(viewport.zoom*l.scale),3/(viewport.zoom*l.scale)]);ctx.strokeRect(-l.width/2,-l.height/2,l.width,l.height);}
  }finally{ctx.restore();}}
  }finally{ctx.restore();}
 }
 function exportSize(scene,maxPixels=4000000,maxSide=4096){validate(scene);const k=Math.min(2,maxSide/scene.width,maxSide/scene.height,Math.sqrt(maxPixels/(scene.width*scene.height)));return {width:Math.max(1,Math.floor(scene.width*k)),height:Math.max(1,Math.floor(scene.height*k)),scale:k};}
 return {validate,localPoint,hit,render,exportSize};
}
module.exports=sceneModule();

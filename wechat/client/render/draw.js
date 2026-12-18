// Port of the approved V3.3 canvas recipes, no DOM or browser runtime.
const {B,Y,H,boxes,numbers,templates}=require('../core/geometry')
const D={styles:require('../core/styles')}
const F=require('./frame')
function rounded(c,w,h,r){
 const x=w/2,y=h/2
 c.moveTo(-x+r,-y);c.arcTo(x,-y,x,y,r);c.arcTo(x,y,-x,y,r)
 c.arcTo(-x,y,-x,-y,r);c.arcTo(-x,-y,x,-y,r)
}
const white='#fff9eb';
// The approved CJK weekday labels are simple ideographs. Render these seven
// glyphs as small fixed strokes so missing OS/atlas CJK fonts cannot show tofu.
const weekdays={
 '一':[[[2,8],[14,8]]],
 '二':[[[4,4],[12,4]],[[2,12],[14,12]]],
 '三':[[[4,3],[12,3]],[[5,8],[11,8]],[[2,13],[14,13]]],
 '四':[[[2,3],[14,3],[14,13],[2,13],[2,3]],[[6,3],[6,7],[4,10]],[[10,3],[10,9],[13,9]]],
 '五':[[[3,3],[13,3]],[[7,3],[5,13]],[[4,7],[11,7],[11,13]],[[2,13],[14,13]]],
 '六':[[[7,2],[9,4]],[[2,6],[14,6]],[[6,9],[3,13]],[[10,9],[13,13]]],
 '日':[[[4,2],[12,2],[12,14],[4,14],[4,2]],[[4,8],[12,8]]]
}
function weekday(c,t,x,y,color){
 c.save();c.translate(x-8,y-8);c.strokeStyle=color;c.lineWidth=1.4;c.lineCap='round';c.lineJoin='round'
 c.beginPath();for(const path of weekdays[t]){c.moveTo(...path[0]);for(const p of path.slice(1))c.lineTo(...p)}c.stroke();c.restore()
}
function draw(el,w,media,ms=0,still=false,focus=-1,reveal=false,labels,screen=false,sway=0){
 const img=media.image;const v=screen?F.viewport(el.width,el.height):null
 let id=w.id,bs=boxes(id),q=v?v.q:el.width/600,c=el.getContext('2d'),s=still?0:ms/1000;
 c.save();try{
 c.clearRect(0,0,el.width,el.height);c.scale(q,q);
 const actualH=v?H:el.height/q,ext=(actualH-H)/2,ex=v?v.x:0,ey=v?v.y:0;
 if(v)c.translate(ex,ey);
 if(id!==6){
 let base=img('base'+id);
 // base9 has translucent paper edges; use its actual neutral paper tone.
 if(v&&id===9){c.fillStyle='#d4d2ce';c.fillRect(-ex,-ey,v.w,v.h)}
 if(v&&id===11&&(ex>.001||ey>.001)){
 // A photographic ocean backdrop can safely cover independently of the
 // calendar. Reflecting the shoreline creates an artificial V-shaped wave.
 const scale=Math.max(v.w/base.width,v.h/base.height),bw=base.width*scale,bh=base.height*scale
 c.drawImage(base,(600-bw)/2,(H-bh)/2,bw,bh)
 }else if(v&&(ex>.001||ey>.001)){
 // Opaque backing also covers subpixel raster joins on fractional screens.
 c.drawImage(base,-ex,-ey,v.w,v.h)
 F.extend(c,base,[0,0,base.width,base.height],[0,0,600,H],[-ex,-ey,v.w,v.h])
 }else if(id===5&&ext>0){
 let h=133.3333;
 c.drawImage(base,0,0,base.width,base.height/8,0,0,600,h+ext+.5);
 c.drawImage(base,0,base.height/8,base.width,base.height*.75,0,h+ext,600,800);
 c.drawImage(base,0,base.height*.875,base.width,base.height/8,0,h+ext+800,600,h+ext+.5)
 }else c.drawImage(base,0,0,600,actualH)
 }
 c.translate(0,Y+ext);if(id===6||id===3)bs[0].h=actualH;
 const imgForText=media.glyphs
 function text(t,x,y,font,col=white,space=0){
   const key=JSON.stringify([String(t),font,col,space])
   if(labels){labels[key]={t:String(t),font,col,space};return}
   if(font==='18px S,sans-serif'&&weekdays[t])return weekday(c,t,x,y,col)
   const b=imgForText[key]
   if(b){const [u,v,w,h]=b;c.drawImage(img('glyphs'),u,v,w,h,x-w/4,y-h/4,w/2,h/2);return}
   c.save();c.fillStyle=col;c.font=font;c.textAlign='center';c.textBaseline='middle';c.fillText(String(t),x,y);c.restore()
 }
 function group(a,j,f,tilt=0){
 let k=still||!reveal?1:1-Math.pow(1-Math.min(1,Math.max(0,(s-j*Math.min(.055,.98/bs.length))/.48)),3);
 c.save();c.translate(a.x,a.y+(1-k)*16);c.rotate(((a.angle||0)+tilt+(bs.includes(a)&&a.w<590?sway*(j%2?.8:1):0))*Math.PI/180);c.globalAlpha=.17+.83*k;f();c.restore()
 }
 function slot(j,a,shape='rect',background=false){
 let p=w.p[j],k=p?.k;if(!k)return;
 const frame=media.sample(k,still?null:ms,j,w)
 const asset=frame.image
 let W=frame.width||asset?.videoWidth||asset?.naturalWidth||asset?.width,L=frame.height||asset?.videoHeight||asset?.naturalHeight||asset?.height;
 if(!W)return;
 let ww=a.w,hh=a.h,st=media.sticker(k)||templates[id].stick;
 c.save();
 if(!st&&!(v&&background)){
 c.beginPath();if(a.points)a.points.forEach(([x,y])=>c.lineTo((x-.5)*ww,(y-.5)*hh));else if(shape==='circle')c.arc(0,0,ww/2,0,7);else if(shape==='round')rounded(c,ww,hh,15);else c.rect(-ww/2,-hh/2,ww,hh);c.closePath();c.clip()
 }
 let scale=(st?Math.min:Math.max)(ww/W,hh/L)*p.z,dx=st?ww*.6:Math.max(0,(W*scale-ww)/2),dy=st?hh*.6:Math.max(0,(L*scale-hh)/2),x=Math.min(dx,Math.max(-dx,p.x)),y=Math.min(dy,Math.max(-dy,p.y));
 
 if(st){c.translate(x,y);c.rotate((p.rotation||0)*Math.PI/180);x=0;y=0;c.shadowColor='#17090355';c.shadowBlur=4*q;c.shadowOffsetY=3*q}
 if(v&&background&&!st)F.extend(c,asset,frame.rect||[0,0,W,L],[x-W*scale/2,y-L*scale/2,W*scale,L*scale],[-300-ex,-H/2-ey,v.w,v.h])
 else if(frame.rect)c.drawImage(asset,...frame.rect,x-W*scale/2,y-L*scale/2,W*scale,L*scale)
 else c.drawImage(asset,x-W*scale/2,y-L*scale/2,W*scale,L*scale)
 if(!st&&id>=8){c.fillStyle=id===12?'#201c1635':'#1f18100b';c.fillRect(-ww/2,-hh/2,ww,hh)}
 c.restore()
 }
 function shade(){let g=c.createLinearGradient(0,-Y-ext,0,H-Y+ext);g.addColorStop(0,'#150b0a6b');g.addColorStop(.5,'#12080011');g.addColorStop(1,'#18070785');c.fillStyle=g;c.fillRect(-ex,-Y-ext-ey,600+2*ex,actualH+2*ey)}
 if(id<5){
 let j=0;D.styles[id].nodes.forEach((n,i)=>{
 let isSlot=['sticker','photo'].includes(n.type),a=isSlot?bs[j]:n.passive?B(300,400,600,H):n,phase=Math.sin(s*2.1+i);
 group(a,i,()=>{
 if(n.loop==='glow')c.globalAlpha*=.8+.2*phase;
 if(isSlot)slot(j++,a,'rect',!!n.background);
 else if(n.type==='text')text(n.value,0,0,n.size+'px '+(n.font.includes('Pinyon')?'Pinyon':n.font.includes('Mono')?'Mono':n.font.includes('Caveat')?'Hand':'Sans'),n.color,n.spacing||0);
 else if(n.asset){
 if(n.shadow){c.shadowColor='#12030060';c.shadowBlur=16*q;c.shadowOffsetY=6*q}
 const im=img(n.asset);if(v&&n.passive)F.extend(c,im,[0,0,im.width,im.height],[-a.w/2,-a.h/2,a.w,a.h],[-300-ex,-H/2-ey,v.w,v.h]);else c.drawImage(im,-a.w/2,-a.h/2,a.w,a.h);
 if(n.loop==='trace'){c.globalCompositeOperation='screen';c.globalAlpha=.52+.38*phase;c.drawImage(img(n.asset),-a.w/2,-a.h/2,a.w,a.h)}
 }
 },n.loop==='tilt'?phase*3.6:n.loop==='rock'?phase*5:n.loop==='swing'?phase*6:0);
 if(n.background)shade()
 })
 }else if(id===6){
 c.fillStyle='#4D86AF';c.fillRect(-ex,-Y-ext-ey,600+2*ex,actualH+2*ey);group(bs[0],0,()=>slot(0,bs[0],'rect',true));shade();
 text('A JOURNAL OF SMALL COMPANIONS',300,H*.064-Y,'16px "Avenir Next",Sans',white,2);
 text('ねこの日々',300,H*.15-Y,'91px "Hiragino Sans","Noto Sans CJK JP",sans-serif');
 text('猫のいる暮らし',300,H*.824-Y,'42px "Hiragino Mincho ProN","Noto Serif CJK JP",serif',white,3);
 text('ISSUE 07  ·  SLOW LIVING  ·  PAWS & PEOPLE',300,H*.927-Y,'14px "Avenir Next",Sans',white,1.3)
 }else if(id===5||id===7){
 bs.forEach((a,j)=>group(a,j,()=>slot(j,a),Math.sin(s*2.2+j)*2));
 if(id===5){
 numbers.forEach(([x,y],j)=>text(j+1,(x-50)*5.68+300,(y-50)*7.82+400,'32px "Chalkboard SE", Hand','#b51d25'));
 c.save();c.translate(288,384);for(let [ang,l] of [[13+6*Math.floor(s),136],[250,108]]){c.save();c.rotate(ang*Math.PI/180);c.drawImage(img('hand'),-l*.1,-l,l*.2,l);c.restore()}
 c.fillStyle='#1c2d44';c.beginPath();c.arc(0,0,10,0,7);c.fill();c.restore();
 for(let [t,y,h] of [['a very',432,39],['busy',484,75],['day',540,43]])text(t,300,y,h+'px "Bradley Hand",Hand','#1c2d44')
 }else{
 for(let j=0;j<12;j++){let a=(j-2)*Math.PI/6;text(j+1,300+162*Math.cos(a),400+200*Math.sin(a),'30px "Chalkboard SE",Hand')}
 text('all day, every day.',300,400,'27px Noteworthy,Hand')
 }
 }else{
 if(id<10){
 let col='#413831';text('2026',300,H*.129-Y,'44.4px B',col);c.fillStyle=col;c.fillRect(186,H*.129-Y-2,42,.9);c.fillRect(372,H*.129-Y-2,42,.9);text('YEAR IN REVIEW',300,H*.187-Y,'13.1px N',col,.66);
 bs.forEach((a,j)=>text('JAN FEB MAR APR MAY JUN JUL AUG SEP OCT NOV DEC'.split(' ')[j],a.x,a.y-a.h/2-.0195*H,'14.28px B',col,.3))
 }else if(id===12){
 text('little moments',300,H*.1755-Y,'46.8px Sansino');text('December',300,H*.8256-Y,'22.5px N');bs.forEach((a,j)=>text('('+(j+1)+')',a.x,a.y+86,'17.4px S'))
 }else{
 let sea=id===11,col=sea?'#192b32':'#fff8eb',cell=sea?68.88:68.16;
 text('December',300,(sea?.149:.386)*H-Y,sea?'29.1px DIN':'26.88px N',col);
 (sea?'一 二 三 四 五 六 日':'Sun Mon Tue Wed Thu Fri Sat').split(' ').forEach((v,i)=>text(v,300+(i-3)*cell,(sea?.24:.4395)*H-Y,sea?'18px S,sans-serif':'12.78px S',col));
 if(!sea){c.strokeStyle='#fffbed55';c.lineWidth=.85;for(let i=0;i<35;i++)c.strokeRect(300+(i%7-3.5)*cell,.459*H-Y+Math.floor(i/7)*cell,cell,cell)}
 }
 bs.forEach((a,j)=>group(a,j,()=>{slot(j,a,id===11?'circle':id<10?'round':'rect');
 if(id===10||id===12){c.strokeStyle=id===12?'#eeeeeecc':'#fffbed55';c.lineWidth=1;c.strokeRect(-a.w/2,-a.h/2,a.w,a.h)}
 if(id===10){c.shadowColor='#111';c.shadowBlur=4;text(j+1,-a.w/2+10,-a.h/2+11,'10.3px S')}
 if(id===11&&!w.p[j].k)text(j+1,0,0,'13px N','#192b32')
 }));
 if(id===10)text('31',300+68.16-24,.459*H-Y+4*68.16+11,'10.3px S');
 if(id===11)text('31',300,.30*H-Y+4*.082*H+27,'13px N','#192b32')
 }
 
 if(focus>=0){let a=bs[focus],p=w.p[focus],st=templates[id].stick||media.sticker(p.k);c.save();c.translate(a.x+(st?p.x:0),a.y+(st?p.y:0));if(st)c.scale(p.z,p.z);c.rotate(((a.angle||0)+(st?p.rotation||0:0))*Math.PI/180);c.lineWidth=2;c.shadowColor='black';c.shadowBlur=3;c.strokeStyle='#fff';if(c.setLineDash)c.setLineDash([7,5]);c.strokeRect(-a.w/2+1,-a.h/2+1,a.w-2,a.h-2);c.restore()}
 }finally{c.restore()}
}

module.exports=draw

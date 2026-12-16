
'use strict';
const $=s=>document.querySelector(s), $$=s=>Array.from(document.querySelectorAll(s)),root=$('#root'),veil=$('#veil'),dock=$('#dock'),G={},reduce=()=>matchMedia('(prefers-reduced-motion: reduce)').matches
const signs={back:'M15 5l-7 7 7 7',arrow:'M9 5l7 7-7 7',up:'M6 18 18 6M7 6h11v11',down:'M5 9l7 7 7-7',close:'M5 5l14 14M5 19 19 5',plus:'M12 3v18M3 12h18',dots:'M5 12h.35M11.82 12h.36M18.65 12H19',calendar:'M4 5h16q2 0 2 2v12q0 2-2 2H4q-2 0-2-2V7q0-2 2-2ZM7 3v4m10-4v4M2 10h20M7 14h1m3.5 0h1m3.5 0h1M7 17.5h1m3.5 0h1',grid:'M5 3h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2Zm11 0h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2h-3a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2ZM5 14h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2Zm11 0h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2h-3a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2Z',photo:'M5 3h14q2 0 2 2v14q0 2-2 2H5q-2 0-2-2V5q0-2 2-2ZM3 17l7-7 7 7m-3-3 3-3 4 4M15 7a1 1 0 1 0 .01 0',camera:'M4 6h3l2-3h6l2 3h3q2 0 2 2v10q0 2-2 2H4q-2 0-2-2V8q0-2 2-2ZM12 9a4 4 0 1 1-.01 0',tick:'M4 13l5 5L20 6',share:'M12 15V2m-4 4 4-4 4 4M7 9H5q-2 0-2 2v8q0 2 2 2h14q2 0 2-2v-8q0-2-2-2h-2',swap:'M4 8h16l-4-4M20 16H4l4 4',undo:'M3 5v6h6M3 11q4-7 11-5a8 8 0 0 1 3 14',book:'M6 3h12q2 0 2 2v14q0 2-2 2H6q-2 0-2-2V5q0-2 2-2Zm2 0v18',pen:'m15 5 4 4M4 15 16 3q1-1 2 0l3 3q1 1 0 2L9 20l-6 1z',page:'M5 4q0-2 2-2h7l5 5v13q0 2-2 2H7q-2 0-2-2Zm8-2v6h6'}
const icon=(k,size=20)=>`<svg aria-hidden="true" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${k==='dots'?3:1.65}" stroke-linejoin="round" stroke-linecap="round"><path d="${signs[k]}"/></svg>`
const btn=(act,content,cl='',label='')=>`<button data-do="${act}" class="${cl}" ${label?`aria-label="${label}"`:''}>${content}</button>`
const pic=(k,alt='')=>`<img src="${G[k].src}" alt="${alt}" draggable="false">`
const pad=n=>String(n).padStart(2,'0'),ids=Array.from({length:31},(_,i)=>i+1)
const original={1:'sky-polaroid',2:'latte',4:'lily',5:'books',7:'cherries',8:'iced-americano',10:'envelope',11:'eucalyptus',12:'croissant',13:'headphones',15:'matcha',16:'cake'}
const records={12:original,11:{1:'cherries',4:'latte',11:'lily',16:'croissant',22:'books',24:'cake'}}
const cuts=[...new Set(['cake','matcha','headphones',...Object.values(original),'silver-star','ribbon'])]
const titles=['草莓蛋糕','抹茶','耳机','拍立得','咖啡','百合','书','樱桃','冰美式','信封','尤加利','可颂','星星','丝带']
const names=Object.fromEntries(cuts.map((v,i)=>[v,titles[i]]))
const photos=['cat','flower','coffee','mist','forest','sea']
Object.assign(names,{cat:'小猫',flower:'橙色大丽花',coffee:'午后咖啡',mist:'雾林',sea:'海上纸船',forest:'纸森林'})
const title={quiet:'留白月历',grid:'灯下月历',blue:'暮色月历',hero:'一张照片',pink:'Hello, darling',typed:'今日小记',busy:'A very busy day',stamp:'随身图鉴',pour:'A daily pour',free:'自由手帐',blank:'空白页',post:'生活片段'}
const calendarKinds=['quiet','grid','blue','hero'],tplKinds=['typed','pink','stamp','busy'],photoKinds=['pink','post','pour','typed']
const monthNames='January February March April May June July August September October November December'.split(' ')
let fresh=false,day=16,month=12,mode='home',scene='home',pending=null,active=null,book='日记本',pages=[],sequence=0,trail=[],backList=[],serial=0,undoPage=null,noticeTimer,photoID=0
const base=()=>fresh?{}:records[month]||{}
const count=()=>new Date(2026,month,0).getDate()
const offset=()=>new Date(2026,month-1,1).getDay()
const showTitle=()=>`${month} 月`
const sample=(kind,asset,override={})=>({kind,asset,month,day,records:{...base()},book,zoom:1,...override})
const isCal=k=>calendarKinds.includes(k)
const isCut=k=>cuts.includes(k)
const allKinds=o=>isCal(o.kind)?(o.kind==='hero'&&!Object.keys(o.records).length?['hero','quiet','grid','blue']:calendarKinds):isCut(o.asset)?tplKinds:photoKinds
function fit(){
 const s=Math.min(1.09,(innerHeight-54)/844,(innerWidth-344)/390)
 const st=$('#stage')
 if(innerWidth<=740){st.style.cssText='';return}
 st.style.cssText=`width:${390*s}px;height:${844*s}px;--scale:${s}`
 $('#phone').style.setProperty('--s',s)
}
window.addEventListener('resize',fit);fit()
function motion(e,frames,ms=360,delay=0){
 if(!e||reduce()||!e.animate)return
 return e.animate(frames,{duration:ms,easing:'cubic-bezier(.18,.78,.21,1)',fill:'backwards',delay})
}
function note(t){const el=$('#toast');el.textContent=t;el.hidden=false;clearTimeout(noticeTimer);noticeTimer=setTimeout(()=>el.hidden=true,1700)}
function status(){
 $$('aside .switch button').forEach(b=>{const on=b.dataset.do===(fresh?'new':'regular');b.classList.toggle('active',on);b.setAttribute('aria-pressed',on)})
 const second=scene==='picker'?'点一张照片或贴纸':fresh?'点一张照片':'点一张排好的作品'
 const list=[trail[0]||(fresh?'点月历或手帐样张':'点「做月历」或「用模板」'),trail[1]||second]
 $('#path').innerHTML=list.map((t,i)=>`<div class="pathline ${i<=trail.length?'now':''}"><span>${pad(i+1)}</span>${t}</div>`).join('')+ (mode==='result'?`<div class="pathline now"><span>✓</span>已成页，随时可改</div>`:'')
 $('#asideNote').textContent=mode==='result'?'作品保留在本次体验里。换款沿用同一页，导出可保存 PNG。':fresh?'空白首页用两张样张展示效果。可选示例照片，也可以换成自己的。':'月历用当月已有的贴纸，手帐用眼前这一张。也可以点下方的 ＋ 自己选素材。'
}
function renderPaper(canvas,o,scale=2){
 const {kind:k,asset:a,records:marks,month:m,day:d}=o
 const M=monthNames[m-1],nd=new Date(2026,m,0).getDate(),off=new Date(2026,m-1,1).getDay(),rows=Math.ceil((nd+off)/7)
 const W=360,H=480;canvas.width=W*scale;canvas.height=H*scale
 const c=canvas.getContext('2d',{alpha:false});c.scale(scale,scale);c.imageSmoothingQuality='high'
 function rect(x,y,w,h,fill,r=0){c.beginPath();c.roundRect(x,y,w,h,r);c.fillStyle=fill;c.fill()}
 const bg=f=>rect(0,0,W,H,f)
 function type(t,x,y,size,font='dm-mono',color='#332f27',align='center',max=350){
  c.fillStyle=color;c.font=`${size}px "${font}",serif`;c.textAlign=align;c.textBaseline='middle';c.fillText(t,x,y,max)
 }
 function put(key,x,y,w,h,cover=false,theta=0,r=0,shadow=false,z=1){
  const img=G[key];if(!img)return
  const f=(cover?Math.max:Math.min)(w/img.naturalWidth,h/img.naturalHeight)*z
  c.save();c.translate(x+w/2,y+h/2);c.rotate(theta*Math.PI/180)
  if(cover||r){c.beginPath();c.roundRect(-w/2,-h/2,w,h,r);c.clip()}
  if(shadow){c.shadowColor='#29211022';c.shadowOffsetY=2*scale;c.shadowBlur=4*scale}
  c.drawImage(img,-img.naturalWidth*f/2,-img.naturalHeight*f/2,img.naturalWidth*f,img.naturalHeight*f);c.restore()
 }
 const primary=(x,y,w,h,ang=0,r=0)=>put(a,x,y,w,h,!isCut(a),ang,isCut(a)?0:r,isCut(a),o.zoom)
 function monthgrid(x,y,width,h,theme){
  const cell=width/7,step=h/rows,blue=theme==='blue',grid=theme==='grid',hero=theme==='hero',ink=blue?'#fbf6ee':theme==='quiet'?'#3c5042':'#46372d'
  const line=blue?'#d9e4ee60':'#60432a42'
  if(grid||blue){for(let i=0;i<=rows;i++)rect(x,y+i*step,width,.6,line);for(let i=0;i<8;i++)rect(x+i*cell,y,.6,h,line)}
  ;['SUN','MON','TUE','WED','THU','FRI','SAT'].forEach((t,i)=>type(t,x+(i+.5)*cell,y-11,hero?7.2:8,'dm-mono',ink))
  ids.slice(0,nd).forEach(i=>{
   const j=off+i-1,X=x+(j%7+.5)*cell,Y=y+Math.floor(j/7)*step,v=marks[i]
   if(hero){if(i===d){c.beginPath();c.ellipse(X,Y+step/2,11,9.5,-.23,0,Math.PI*2);c.strokeStyle='#ba563f';c.lineWidth=1.15;c.stroke()}
    type(i,X,Y+step/2,10.8,'dm-mono',ink);return}
   if(!grid&&!blue){const s=Math.min(cell-5,step-11);c.beginPath();c.arc(X,Y+step*.44,s/2,0,Math.PI*2);c.fillStyle='#fcfdf899';c.fill()}
   if(v){const sz=Math.min(cell-3,step-11);put(v,X-sz/2,Y+(step-sz)/2-4,sz,sz,!isCut(v),0,isCut(v)?0:grid?1:sz/2,true)}
   type(i,X,Y+step-6.5,9.6,'dm-mono',ink)
  })
 }
 bg('#fcf9ef')
 if(k==='quiet'){
  bg('#ebefe6');type(M,180,51,54,'caveat','#3d5745');type('2 0 2 6',180,90,9,'dm-mono','#536459')
  monthgrid(20,132,320,315,k)
 }else if(k==='grid'){
  bg('#fbf4e3');type(pad(m),26,60,71,'cormorant-garamond','#8e412d','left',85)
  type(M.toUpperCase(),334,50,13,'dm-mono','#8e412d','right');type('2026',334,70,10,'dm-mono','#8e412d','right')
  monthgrid(24,120,312,331,k)
 }else if(k==='blue'){
  bg('#41556b');type('·      ✧      ·',180,42,13,'Georgia','#ede4d9');type(M,180,80,47,'cormorant-garamond','#f8efe2');type('2  0  2  6',180,115,8.5,'dm-mono','#f8efe2')
  monthgrid(21,152,318,295,k)
 }else if(k==='hero'){
  bg('#f9f7ef');if(isCut(a)){rect(14,14,332,205,'#e9ebe0');primary(82,25,196,178,-4)}else primary(14,14,332,205)
  type(M,26,256,43,'cormorant-garamond','#393f34','left',241);type('2 0 2 6',331,258,10,'dm-mono','#565344','right')
  monthgrid(21,303,318,152,k)
 }else if(k==='pink'){
  bg('#fbf3eb');put('pet-pink-grid',0,0,360,480)
  rect(23,25,314,430,'#fff7ed9e',2)
  type('T H E   G O O D   C O M P A N Y   C L U B',180,46,8.3,'dm-mono','#ac465d')
  type('Hello, darling.',180,99,43,'fraunces','#c24b6b','center',302)
  type('YOU LOOK ABSOLUTELY PURRFECT.',180,144,10,'dm-mono','#a6405b')
  if(isCut(a)) {primary(47,178,268,239,-7);put('silver-star',268,167,43,43,false,13);put('silver-star',37,345,36,36,false,-18)}
  else primary(32,173,296,271,0,2)
 }else if(k==='typed'){
  bg('#faf6eb');type('MOMENTS',25,27,9.5,'dm-mono','#4d4531','left');type(`${pad(m)} . ${pad(d)} . 26`,335,27,9.5,'dm-mono','#4d4531','right')
  rect(24,41,312,.8,'#806d514f')
  type('Little things',180,98,56,'cormorant-garamond','#413b2f')
  type('a page from my day',180,138,11,'dm-mono','#5c614c')
  if(isCut(a)){primary(57,177,246,200,-6);put('ribbon',245,155,53,47,false,19)}
  else primary(35,172,290,207)
  put('ornament',135,401,90,33);type(M+'   /   2026',180,452,9,'dm-mono','#504934')
 }else if(k==='stamp'){
  bg('#526246');rect(18,18,324,444,'#f5efd9',4)
  for(let i=0;i<24;i++){for(let x of [18,342]){c.beginPath();c.arc(x,25+i*18.7,4.5,0,Math.PI*2);c.fillStyle='#526246';c.fill()}}
  type('COLLECTED    ·    '+pad(m)+' / '+pad(d),180,58,11,'dm-mono','#4d5e42')
  put('everyday',47,95,266,266);primary(87,148,186,158,-9);type('One small joy',180,410,35,'caveat','#35462e')
 }else if(k==='busy'){
  bg('#526246');c.beginPath();for(let i=0;i<=180;i++){const t=Math.PI*2*i/180,r=1+.013*Math.sin(t*7)+.018*Math.cos(t*3);c.lineTo(180+170*Math.cos(t)*r,236+205*Math.sin(t)*r)}c.closePath();c.fillStyle='#fcf4e2';c.fill()
  const list=[a,...Object.values(marks).filter(v=>v!==a)].slice(0,12)
  list.forEach((v,i)=>{const t=(i+1)*2*Math.PI/list.length;put(v,180+130*Math.sin(t)-32,231-161*Math.cos(t)-32,64,64,false,-7+i%3*8,0,true)})
  c.strokeStyle='#393c30';c.lineCap='round';c.lineWidth=3;c.beginPath();c.moveTo(134,181);c.lineTo(180,224);c.lineTo(236,150);c.stroke()
  type('a very',180,264,31,'caveat','#263c2d');type('busy day',180,297,38,'caveat','#263c2d')
 }else if(k==='pour'){bg('#eddfbc');type('a daily pour.',180,104,13,'dm-mono','#332b1b');primary(0,209,360,271)}
 else if(k==='post'){bg('#eff0e9');primary(19,19,322,329);type('Slow days',180,392,49,'caveat','#425645');type(`${pad(m)} / ${pad(d)}    2 0 2 6`,180,442,10,'dm-mono','#425645')}
 else if(k==='free'){bg('#fff');isCut(a)?primary(48,115,264,250):primary(12,12,336,456,0,12)}
}


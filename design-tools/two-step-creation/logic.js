
'use strict';
const $=s=>document.querySelector(s), $$=s=>Array.from(document.querySelectorAll(s)),root=$('#root'),veil=$('#veil'),dock=$('#dock'),G={},reduce=()=>matchMedia('(prefers-reduced-motion: reduce)').matches
const signs={back:'M15 5l-7 7 7 7',arrow:'M9 5l7 7-7 7',up:'M6 18 18 6M7 6h11v11',down:'M5 9l7 7 7-7',close:'M5 5l14 14M5 19 19 5',plus:'M12 3v18M3 12h18',dots:'M5 12h.35M11.82 12h.36M18.65 12H19',calendar:'M4 5h16q2 0 2 2v12q0 2-2 2H4q-2 0-2-2V7q0-2 2-2ZM7 3v4m10-4v4M2 10h20M7 14h1m3.5 0h1m3.5 0h1M7 17.5h1m3.5 0h1',grid:'M5 3h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2Zm11 0h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2h-3a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2ZM5 14h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2Zm11 0h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2h-3a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2Z',photo:'M5 3h14q2 0 2 2v14q0 2-2 2H5q-2 0-2-2V5q0-2 2-2ZM3 17l7-7 7 7m-3-3 3-3 4 4M15 7a1 1 0 1 0 .01 0',camera:'M4 6h3l2-3h6l2 3h3q2 0 2 2v10q0 2-2 2H4q-2 0-2-2V8q0-2 2-2ZM12 9a4 4 0 1 1-.01 0',tick:'M4 13l5 5L20 6',share:'M12 15V2m-4 4 4-4 4 4M7 9H5q-2 0-2 2v8q0 2 2 2h14q2 0 2-2v-8q0-2-2-2h-2',swap:'M4 8h16l-4-4M20 16H4l4 4',undo:'M3 5v6h6M3 11q4-7 11-5a8 8 0 0 1 3 14',book:'M6 3h12q2 0 2 2v14q0 2-2 2H6q-2 0-2-2V5q0-2 2-2Zm2 0v18',pen:'m15 5 4 4M4 15 16 3q1-1 2 0l3 3q1 1 0 2L9 20l-6 1z',page:'M5 4q0-2 2-2h7l5 5v13q0 2-2 2H7q-2 0-2-2Zm8-2v6h6'}
const icon=(k,size=20)=>`<svg aria-hidden="true" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${k==='dots'?3:1.65}" stroke-linejoin="round" stroke-linecap="round"><path d="${signs[k]}"/></svg>`
const btn=(act,content,cl='',label='')=>`<button data-do="${act}" class="${cl}" ${label?`aria-label="${label}"`:''}>${content}</button>`
const pic=(k,alt='')=>G[k]?`<img src="${G[k].src}" alt="${alt}" draggable="false">`:""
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


// V4 interaction engine and route prototype.
function v4Engine(seed=[]){
 const s={route:"home",stack:[],session:null,draft:null,pages:[],library:[...seed],next:0,error:false};
 const clone=x=>JSON.parse(JSON.stringify(x));
 function start(origin,route,opts={}){s.stack=[];s.route=route;s.session={origin,month:12,day:16,book:"日记本",target:null,media:[],marks:{},template:null,tab:"template",source:"photo",kind:"layout",category:"all",purpose:"style",...clone(opts)};return s.session}
 function push(route){s.stack.push(s.route);s.route=route}
 function back(){if(s.stack.length)s.route=s.stack.pop();else cancel()}
 function cancel(){if(s.draft){s.draft=null;s.active=null}s.route="home";s.stack=[];s.session=null}
 function toggle(id){let a=s.session.media,i=a.indexOf(id);if(i<0)a.push(id);else a.splice(i,1)}
 function commit(kind,capacity=Infinity){
  const q=s.session;if(!q||q.committed||s.error)return null;
  const all=[...q.media],item={kind,book:q.book,month:q.month,day:q.day,marks:clone(q.marks),manualSlots:clone(q.manualSlots||{}),media:all.slice(0,capacity),overflow:all.slice(capacity)};
  let page=q.target&&s.pages.find(p=>p.id===q.target&&p.book===q.book);
  if(q.target&&!page)return null;
  q.committed=true;
  if(page){if(all.length||Object.keys(q.marks).length)page.additions.push(item);s.route=kind!=="blank"&&!all.length&&!Object.keys(q.marks).length?"editor":"result"}else{page={...item,id:++s.next,additions:[]};if(!all.length&&!Object.keys(q.marks).length){s.draft=page;s.route="editor"}else{s.pages.push(page);s.route="result"}}
  s.active=page;s.stack=[];return page
 }
 function collect(ids){for(const id of ids)if(!s.library.includes(id))s.library.push(id)}
 function saveDraft(){if(!s.draft||s.error)return null;const page=s.draft;s.pages.push(page);s.draft=null;s.route="result";return page}
 return {s,start,push,back,cancel,toggle,commit,collect,saveDraft}
}
(function v4UI(){
 const E=v4Engine(cuts.filter(k=>!["silver-star","ribbon"].includes(k))), S=E.s;
 const catalogs=["quiet","grid","blue","pink","typed","stamp","busy","pour","post"], caps={quiet:31,grid:31,blue:31,hero:1,pink:1,typed:1,stamp:1,busy:12,pour:1,post:1};
 const stickerSeed=[...S.library], books=["日记本","生活手帐"], recordsV={11:Object.fromEntries(Object.entries(records[11]).map(([d,k])=>[d,[k]])),12:Object.fromEntries(Object.entries(original).map(([d,k])=>[d,[k]]))};
 recordsV[12][16]=["cake","latte","cherries"];
 const initialRecords=JSON.parse(JSON.stringify(recordsV));
 let dateMonth=12,dateDay=16,isNew=false,homeTab="home",homeBook=null,focus=0,selectedDaily=[],librarySel=[],reviewSelection=[],reviewCandidates=[],reviewMode="collect",returnHome="home",lastBook="日记本",failure=[],externalCount=0,gesture=null;
 const q=()=>S.session, days=()=>recordsV[dateMonth]||{}, dayItems=()=>days()[dateDay]||[], marks=()=>Object.fromEntries(Object.entries(days()).filter(([,v])=>v.length).map(([d,v])=>[d,v[0]]));
 const esc=x=>String(x??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
 const B=(a,t,c="",l="")=>btn(a,t,c,l), I=(a,k,l)=>B(a,icon(k),"tap",l), txt=(a,t,c="")=>B(a,esc(t),c);
 const name=k=>title[k]||({free:"自由",blank:"空白",layout0:"布局 1",layout1:"布局 2",layout2:"布局 3"}[k])||k;
 const assetName=k=>names[k]||"导入照片";
 const isSticker=k=>S.library.includes(k)||isCut(k), getPhotoIds=()=>[...photos,...Object.keys(G).filter(k=>k.startsWith("user-"))];
 const qMedia=()=>q()?.media||[];
 const clearNotice=()=>{clearTimeout(noticeTimer);$("#toast").hidden=true};
 const session=(origin,route,opts={})=>{clearNotice();failure=[];S.error=false;reviewSelection=[];reviewCandidates=[];returnHome=homeTab;E.start(origin,route,{month:dateMonth,day:dateDay,book:homeBook||"日记本",...opts});render()};
 const go=r=>{E.push(r);render()}, close=()=>{clearNotice();failure=[];S.error=false;E.cancel();homeTab=returnHome;render()}, back=()=>{E.back();render()};
 function actionRow(a,t,k){return B(a,`<span>${icon(k)} ${esc(t)}</span>${icon("arrow",16)}`)}
 function cards(kinds,action,opts={}){return `<div class="works">${kinds.map(k=>B(action+":"+k,`<canvas data-paper="${k}" data-preview="${opts.catalog?"catalog":"session"}"></canvas><span class="under">${esc(name(k))}${icon("arrow",13)}</span>`,"variant")).join("")}</div>`}
 function tabs(items,selected,action){return `<div class="pickswitch">${items.map(([v,t])=>txt(action+":"+v,t,v===selected?"picked":"")).join("")}</div>`}
 function gridItems(items,selected,action){return `<div class="pick">${items.map(k=>B(action+":"+k,`${G[k]?pic(k,assetName(k)):""}${selected.includes(k)?`<span class="v4-check">${selected.indexOf(k)+1}</span>`:""}`,`pic ${isSticker(k)?"cut":""} ${selected.includes(k)?"v4-chosen":""}`,assetName(k))).join("")}</div>`}
 function sheet(label,body,foot=""){veil.hidden=false;veil.innerHTML=`<section class="sheet" role="dialog" aria-label="${esc(label)}"><div class="handle"></div><header class="sheetHeader">${S.stack.length?I("back","back","返回"):"<span></span>"}<strong>${esc(label)}</strong>${I("cancel","close","关闭")}</header><div class="scroll">${body}</div>${foot}</section>`}
 const footer=(a,t,disabled=false)=>`<div class="choiceFoot"><span>${qMedia().length?`已选 ${qMedia().length}`:""}</span><button data-do="${a}" ${disabled?"disabled":""} class="v4-primary">${esc(t)} ${icon("arrow",14)}</button></div>`;
 function draw(canvas,kind,media,opts={}){
  const marks=opts.marks||{}, o={kind,asset:media[0],month:opts.month||dateMonth,day:opts.day||dateDay,records:{...marks},book:opts.book||"日记本",zoom:1};
  if(kind==="busy")o.records=Object.fromEntries(media.slice(1).map((k,i)=>[i+1,k]));
  if(!kind.startsWith("layout")&&kind!=="free"&&kind!=="blank"){renderPaper(canvas,o,1.5);return}
  const W=360,H=480;canvas.width=W*1.5;canvas.height=H*1.5;const c=canvas.getContext("2d");c.scale(1.5,1.5);c.fillStyle="#fffdf8";c.fillRect(0,0,W,H);
  if(!media.length)return;
  function imageAt(k,x,y,w,h,cover){const g=G[k];if(!g||!g.naturalWidth)return;const f=(cover?Math.max:Math.min)(w/g.naturalWidth,h/g.naturalHeight);c.save();c.beginPath();c.roundRect(x,y,w,h,8);c.clip();c.drawImage(g,x+(w-g.naturalWidth*f)/2,y+(h-g.naturalHeight*f)/2,g.naturalWidth*f,g.naturalHeight*f);c.restore()}
  if(kind==="free"){media.forEach((k,i)=>{let n=Math.min(i,10),w=media.length===1?290:158,h=media.length===1?380:172;imageAt(k,(W-w)/2+n*6-30*(media.length>1),(H-h)/2+n*6-30*(media.length>1),w,h,false)});return}
  let n=media.length, variant=Number(kind.slice(-1)),cols=n===1?1:variant===1?Math.min(3,n):n<=4?2:3,rows=Math.ceil(n/cols);
  if(variant===2&&n>=2){imageAt(media[0],12,12,336,220,!isSticker(media[0]));let col=Math.min(3,n-1),row=Math.ceil((n-1)/col),w=(336-(col-1)*8)/col,h=(228-(row-1)*8)/row;media.slice(1).forEach((k,i)=>imageAt(k,12+i%col*(w+8),240+Math.floor(i/col)*(h+8),w,h,!isSticker(k)));return}
  let h=(456-(rows-1)*8)/rows;media.forEach((k,i)=>{let row=Math.floor(i/cols),inRow=Math.min(cols,n-row*cols),w=(336-(inRow-1)*8)/inRow;imageAt(k,12+i%cols*(w+8),12+row*(h+8),w,h,!isSticker(k))});
 }
 function calendarOptions(){return q().origin==="month"&&Object.keys(q().marks).length?["quiet","grid","blue"]:["quiet","grid","blue"]}
 function previewMedia(k,catalog=false){
  if(catalog)return calendarKinds.includes(k)?{media:k==="hero"?["coffee"]:[],marks:marks()}:{media:[k==="pink"?"cat":k==="pour"?"coffee":"cake"],marks:{}};
  const a=qMedia(),m=q()?.marks||{};
  return {media:a,marks:calendarKinds.includes(k)?Object.keys(m).length?m:Object.fromEntries(a.slice(0,31).map((v,i)=>[i+1,v])):{}}
 }
 function paint(){for(const c of $$("canvas[data-paper]")){const k=c.dataset.paper;if(c.dataset.preview==="result"){let p=S.active;draw(c,p.kind,p.media,{...p,marks:Object.keys(p.marks).length?p.marks:p.manualSlots||{}});continue}let d=previewMedia(k,c.dataset.preview==="catalog");draw(c,k,d.media,{...q(),marks:d.marks})}}
 function home(){
  const list=dayItems(),current=list[Math.min(focus,Math.max(0,list.length-1))], prev=list[focus-1]||Object.values(days()).flat().find(k=>k!==current),next=list[focus+1]||Object.values(days()).flat().reverse().find(k=>k!==current);
  const nd=new Date(2026,dateMonth,0).getDate(),off=new Date(2026,dateMonth-1,1).getDay();
  return `<div class="home"><div class="toprow">${B("month-prev",icon("back"),"tap","上月")}<span class="date"><b>${pad(dateMonth)}</b> / 2026</span>${B("month-next",icon("arrow"),"tap","下月")}<span class="flex"></span>${B("month-create",icon("share",19),"tap","导出月历")}</div><div class="week">${["S","M","T","W","T","F","S"].map(t=>`<span>${t}</span>`).join("")}</div><div class="grid" id="calendar-grid">${Array.from({length:off},()=>"<span></span>").join("")}${Array.from({length:nd},(_,i)=>{let d=i+1,k=days()[d]?.[0];return B("day:"+d,k?`<i>${d}</i>${pic(k)}`:String(d),`day ${k?"mark":""} ${dateDay===d?"on":""}`,`${dateMonth}月${d}日`)}).join("")}</div><section class="focus"><div class="ribbon" id="daily-ribbon">${prev?B("focus-prev",pic(prev),"side","上一贴纸"):""}${current?B("daily-open",pic(current),"main","查看每日贴纸"):B("daily-add",icon("plus",44),"main","添加每日贴纸")}${next?B("focus-next",pic(next),"side next","下一贴纸"):""}</div><div class="flowrow">${B(current?"daily-open":"daily-add",`${pad(dateMonth)}.${pad(dateDay)} ${["Sun","Mon","Tue","Wed","Thu","Fri","Sat"][new Date(2026,dateMonth-1,dateDay).getDay()]} ${icon("arrow",9)}`,"num","查看每日记录")}</div></section><div class="list v4-books">${books.map(k=>actionRow("book:"+k,k,"book")).join("")}</div></div>`
 }
 function library(){return `<div class="home"><header class="toprow"><strong>Stickers</strong><span class="flex"></span>${I("library-add","plus","添加贴纸")}</header>${gridItems(S.library,librarySel,"lib-select")}<div class="choiceFoot">${txt("lib-clear","取消")}${txt("lib-create","贴到手帐","v4-primary")}</div></div>`}
 function daily(){return `<div class="home"><header class="toprow">${I("home","back","返回")}<strong>${dateMonth}.${dateDay}</strong><span class="flex"></span>${I("daily-add","plus","添加每日贴纸")}</header>${gridItems(dayItems(),selectedDaily,"daily-select")}<div class="choiceFoot">${txt("daily-clear","取消")}${txt("daily-create","生成手帐","v4-primary")}</div></div>`}
 function bookView(){return `<div class="home"><header class="toprow">${I("home","back","返回")}<strong>${esc(homeBook)}</strong><span class="flex"></span>${I("plus","plus","新增页面")}</header><div class="works">${S.pages.filter(p=>p.book===homeBook).map(p=>B("open-page:"+p.id,`<span class="v4-page">${icon("book",40)}</span><span>${esc(name(p.kind))}</span>`,"variant")).join("")}</div></div>`}
 function baseView(){dock.hidden=homeTab==="daily"||homeTab==="book";root.innerHTML=homeTab==="library"?library():homeTab==="daily"?daily():homeTab==="book"?bookView():home();dock.innerHTML=I("home","book","首页")+B("plus",icon("plus",25),"plus","全局加号")+I("library","grid","贴纸列表")}
 function render(){
  veil.hidden=true;const r=S.route,t=q();baseView();
  if(r==="center"){
   let content=`<div class="v4-quick">${[["photo","photo","相册"],["camera","camera","拍摄"],["make","pen","制作贴纸"],["blank","page","空白页"]].map(([a,k,l])=>B(a,icon(k,23)+`<span>${l}</span>`)).join("")}</div>${tabs([["template","模板"],["sticker","贴纸"]],t.tab,"center-tab")}`;
   if(t.tab==="template"){const cats=[["all","全部"],["calendar","日历"],["life","生活"],["coffee","咖啡"],["pet","宠物"],["mine","我的"]];let ks=t.category==="all"?catalogs:t.category==="calendar"?catalogs.filter(isCal):t.category==="coffee"?["pour"]:t.category==="pet"?["pink"]:t.category==="mine"?[]:["typed","stamp","busy","post"];content+=tabs(cats,t.category,"category")+cards(ks,"template",{catalog:true});if(!ks.length)content+='<div class="smallnote">暂无模板</div>'}
   else content+=gridItems(S.library,t.media,"select");
   sheet("创作",content,`<div class="choiceFoot">${txt("target",t.book+" ▾")}${t.tab==="sticker"?`<button data-do="to-style" ${t.media.length?"":"disabled"} class="v4-primary">创作 ${icon("arrow",14)}</button>`:""}</div>`)
  }else if(r==="picker"){
   let src=t.source,assets=src==="photo"?getPhotoIds():S.library;
   let content=tabs([["photo","照片"],["sticker","贴纸"]],src,"source")+`<div class="choiceFoot">${src==="photo"?B("import",icon("photo",16)+" 相册")+B("take",icon("camera",16)+" 相机"):""}${t.purpose==="style"&&src==="photo"?txt("extract-selected","提取主体"):""}</div>`+gridItems(assets,t.media,"select");
   if(failure.length)content+=`<div class="list">${failure.map(k=>actionRow("retry:"+k.id,"重试 "+assetName(k.id),"undo")).join("")}</div>`;
   sheet("选择素材",content,footer("pick-done",t.purpose==="fill"?"填充并使用":t.purpose==="review"?"下一步":"下一步",!t.media.length))
  }else if(r==="style"||r==="calstyle"){
   const n=t.media.length;
   let kinds=r==="calstyle"?calendarOptions():t.kind==="layout"?["free",...(n<=12?["layout0","layout1","layout2"]:[])]:[...catalogs].sort((a,b)=>{let score=k=>caps[k]===n?0:caps[k]>n?1:2;return score(a)-score(b)||Math.abs(caps[a]-n)-Math.abs(caps[b]-n)});
   let content=(r==="style"?tabs([["layout","布局"],["template","模板"]],t.kind,"style-tab"):"")+cards(kinds,r==="calstyle"&&!Object.keys(t.marks).length?"template":"apply");
   // Empty month: choose the actual template card before filling.
   if(r==="style"&&!n)content+=`<div class="list">${actionRow("more-media","选择素材","photo")}</div>`;
   sheet(r==="calstyle"?"月历":"选择款式",content,`<div class="choiceFoot">${txt("target",t.book+" ▾")}${r==="style"?txt("more-media","选材"):""}</div>`)
  }else if(r==="detail"){
   const k=t.template,filled=!!t.media.length;
   sheet("模板",`<div class="v4-template"><canvas data-paper="${k}" data-preview="session"></canvas></div><div class="list">${actionRow("fill-photo","从相册或相机填充","photo")}${actionRow("fill-sticker","从贴纸列表填充","grid")}${actionRow("use-template",filled?"使用已选素材":"直接使用","tick")}</div>`,`<div class="choiceFoot">${txt("target",t.book+" ▾")}</div>`)
  }else if(r==="review"){
   sheet("主体预览",gridItems(reviewCandidates,reviewSelection,"review-toggle")+`<div class="list">${actionRow("review-confirm",reviewMode==="daily"?"记录到当日":"收藏贴纸","tick")}${reviewMode!=="daily"?actionRow("review-create","用于创作","book"):""}</div>`)
  }else if(r==="target"){
   sheet("选择手帐本",`<div class="list">${books.map(k=>actionRow("choose-book:"+k,k,"book")).join("")}${S.pages.filter(p=>p.book===t.book).map(p=>actionRow("choose-page:"+p.id,"追加："+name(p.kind),"page")).join("")}${actionRow("new-book","新建手帐本","plus")}</div>`)
  }else if(r==="newbook"){
   sheet("新建手帐本",'<div class="list"><input id="v4-book-name" placeholder="名称" maxlength="30" style="padding:12px;border:1px solid #ccd3ca;border-radius:10px;font:inherit"></div>',footer("save-book","确定"))
  }else if(r==="result"||r==="editor"){
   dock.hidden=true;let p=S.active;root.innerHTML=`<div class="result"><header class="resultHeader">${I(r==="editor"&&!S.draft?"result-return":"result-close","back","返回")}<strong>${esc(p.book)}</strong>${S.draft?txt("draft-done","完成"):I("share","share","分享")}</header><div class="fullpaper"><canvas id="result-paper" data-paper="${p.kind}" data-preview="result"></canvas></div>${r==="result"?`<div class="actions">${B("editor",icon("pen",17)+" 编辑")}</div>`:""}</div>`
  }
  paint();
  $$("aside .switch button").forEach(b=>b.classList.toggle("active",b.dataset.do===(isNew?"new":"regular")));
  $("#path").textContent=({home:"首页",center:"创作",picker:"选择素材",style:"选择款式",calstyle:"选择月历",detail:"模板预览",review:"主体预览",target:"选择目标",newbook:"新建本",result:"已成页",editor:"原生编辑器边界"})[r]||r;
  $("#asideNote").textContent=(r==="editor"?"完整原生编辑器不在本轮修改范围；此处仅验证跳转。":r==="review"?"主体预览使用现有贴纸样例模拟，未实现真实抠图。":r==="picker"?"相册为样例及浏览器导入；不模拟 iOS 权限、Live Photo。":"V4 路径原型；不作为原生视觉改版标准。")+` 本次作品 ${S.pages.length}；收藏 ${S.library.length}。`+(S.active?.overflow.length?` 页外素材 ${S.active.overflow.length}。`:"");
 }
 function pick(purpose,src="photo"){q().purpose=purpose;q().source=src;go("picker")}
 function create(kind){
  const t=q();if(!t||t.committed)return;
  if(kind==="blank")t.media=[];
  if(isCal(kind)&&!Object.keys(t.marks).length&&kind!=="hero")t.manualSlots=Object.fromEntries(t.media.slice(0,31).map((k,i)=>[i+1,k]));
  const p=E.commit(kind,caps[kind]??Infinity);
  if(p){clearNotice();if(t.newBook&&!S.draft&&!books.includes(t.newBook))books.push(t.newBook);lastBook=t.book;render()}else note("未生成，保留选材后重试")
 }
 function review(mode){reviewMode=mode;reviewCandidates=qMedia().map((k,i)=>isSticker(k)?k:stickerSeed[i%stickerSeed.length]).filter((v,i,a)=>a.indexOf(v)===i);reviewSelection=[...reviewCandidates];go("review")}
 function handle(raw){
  const [a,...parts]=raw.split(":"),v=parts.join(":"),t=q();
  switch(a){
   case "regular":case "new":clearNotice();isNew=a==="new";for(const k of Object.keys(recordsV))delete recordsV[k];if(!isNew)Object.assign(recordsV,JSON.parse(JSON.stringify(initialRecords)));S.library=isNew?[]:[...stickerSeed];S.pages=[];S.next=0;S.active=null;failure=[];books.splice(0,books.length,"日记本","生活手帐");homeTab="home";homeBook=null;lastBook="日记本";dateMonth=12;dateDay=16;focus=0;selectedDaily=[];librarySel=[];E.cancel();render();return;
   case "reset":case "home":clearNotice();E.cancel();homeTab="home";homeBook=null;render();return;
   case "library":E.cancel();homeTab="library";homeBook=null;render();return;
   case "month-prev":case "month-next":dateMonth=Math.max(1,Math.min(12,dateMonth+(a==="month-prev"?-1:1)));dateDay=Math.min(dateDay,new Date(2026,dateMonth,0).getDate());focus=0;selectedDaily=[];break;
   case "day":dateDay=Number(v);focus=0;selectedDaily=[];break;
   case "focus-prev":case "focus-next":focus=Math.max(0,Math.min(dayItems().length-1,focus+(a==="focus-prev"?-1:1)));break;
   case "daily-open":homeTab="daily";selectedDaily=[];break;
   case "daily-select":selectedDaily=selectedDaily.includes(v)?selectedDaily.filter(k=>k!==v):[...selectedDaily,v];break;
   case "daily-clear":selectedDaily=[];break;
   case "daily-add":session("daily-record","picker",{purpose:"review",source:"photo"});reviewMode="daily";return;
   case "library-add":session("library-import","picker",{purpose:"review",source:"photo"});reviewMode="collect";return;
   case "lib-select":librarySel=librarySel.includes(v)?librarySel.filter(k=>k!==v):[...librarySel,v];break;
   case "lib-clear":librarySel=[];break;
   case "lib-create":if(librarySel.length)session("library","style",{media:[...librarySel]});return;
   case "book":homeBook=v;homeTab="book";break;
   case "open-page":S.active=S.pages.find(p=>p.id===Number(v));returnHome=homeTab;S.route="result";break;
   case "plus":session(homeTab==="book"?"book":"global","center");return;
   case "month-create":session("month","calstyle",{marks:marks()});return;
   case "daily-create":{let a=selectedDaily.length&&homeTab==="daily"?selectedDaily:dayItems();session("daily",a.length?"style":"picker",{media:[...a],kind:"template",purpose:"style"});return}
   case "back":back();return;
   case "cancel":close();return;
   case "center-tab":t.tab=v;break;
   case "category":t.category=v;break;
   case "style-tab":t.kind=v;break;
   case "source":t.source=v;break;
   case "select":E.toggle(v);break;
   case "photo":pick("style","photo");return;
   case "camera":pick("style","photo");$("#camera").click();return;
   case "make":reviewMode="collect";pick("review","photo");return;
   case "blank":create("blank");return;
   case "template":t.template=v;if(S.route==="center"){t.marks={};t.manualSlots={}}go("detail");return;
   
   case "fill-photo":pick("fill","photo");return;
   case "fill-sticker":pick("fill","sticker");return;
   case "more-media":pick("style",t.source);return;
   case "use-template":create(t.template);return;
   case "pick-done":if(!t.media.length)return;if(t.purpose==="fill"&&S.stack.at(-1)==="detail"){create(t.template);return}if(t.purpose==="review"){review(reviewMode);return}if(S.stack.at(-1)==="style"){back();return}t.kind=t.origin==="daily"?"template":"layout";go("style");return;
   case "to-style":if(t.media.length){t.kind="layout";go("style")}return;
   case "extract-selected":if(t.media.length){review("collect")}return;
   case "review-toggle":reviewSelection=reviewSelection.includes(v)?reviewSelection.filter(k=>k!==v):[...reviewSelection,v];break;
   case "review-confirm":if(!reviewSelection.length)return;E.collect(reviewSelection);if(reviewMode==="daily"){let m=recordsV[dateMonth]??(recordsV[dateMonth]={});m[dateDay]=[...new Set([...(m[dateDay]||[]),...reviewSelection])]}close();return;
   case "review-create":if(!reviewSelection.length)return;t.media=[...reviewSelection];t.kind="template";go("style");return;
   case "apply":if(S.route==="style"&&!t.media.length)return;create(v);return;
   case "target":go("target");return;
   case "choose-book":t.book=v;t.newBook=null;t.target=null;back();return;
   case "choose-page":t.target=Number(v);back();return;
   case "new-book":go("newbook");return;
   case "save-book":{let k=$("#v4-book-name").value.trim();if(!k)return;t.newBook=books.includes(k)?null:k;t.book=k;t.target=null;E.back();E.back();break}
   case "draft-done":if(E.saveDraft()){if(t?.newBook&&!books.includes(t.newBook))books.push(t.newBook);render()}else note("未保存，保留草稿后重试");return;
   case "result-close":close();return;
   case "editor":S.route="editor";break;
   case "result-return":S.route="result";break;
   case "share":{let c=$("#result-paper");if(!c)return;const l=document.createElement("a");l.download="Moments.png";l.href=c.toDataURL("image/png");l.click();return}
   case "import":$("#input").click();return;
   case "take":$("#camera").click();return;
   case "retry":{const item=failure.find(k=>k.id===v);failure=failure.filter(k=>k.id!==v);if(item&&!t.media.includes(v))t.media.splice(Math.min(item.index,t.media.length),0,v);break}
  }
  render()
 }
 async function filesChanged(event){const target=event.target,items=[...target.files];target.value="";if(!q())return;let snapshot=q();for(const f of items){let k="user-"+(++externalCount);try{let url=URL.createObjectURL(f),img=new Image();img.src=url;await img.decode();G[k]=img;names[k]=f.name;if(q()===snapshot)snapshot.media.push(k)}catch{if(q()===snapshot)note("部分素材无法读取，可重新选择")}}if(q()===snapshot)render()}
 document.addEventListener("click",e=>{let b=e.target.closest("[data-do]");if(b&&!b.disabled){e.preventDefault();handle(b.dataset.do)}else if(e.target===veil)close()});
 document.addEventListener("keydown",e=>{if(e.key==="Escape"&&!veil.hidden)back()});
 document.addEventListener("pointerdown",e=>{if(e.target.closest("#calendar-grid,#daily-ribbon"))gesture={x:e.clientX,y:e.clientY,calendar:!!e.target.closest("#calendar-grid")}});
 document.addEventListener("pointerup",e=>{if(!gesture)return;let g=gesture;gesture=null;if(Math.abs(e.clientX-g.x)>45&&Math.abs(e.clientY-g.y)<35)handle(g.calendar?(e.clientX<g.x?"month-next":"month-prev"):(e.clientX<g.x?"focus-next":"focus-prev"))});
 $("#input").multiple=true;$("#input").addEventListener("change",filesChanged);$("#camera").addEventListener("change",filesChanged);
 const style=document.createElement("style");style.textContent=".v4-quick{display:grid;grid-template-columns:repeat(4,1fr);padding:6px 14px 12px;gap:4px}.v4-quick button{flex-direction:column;gap:6px;min-height:60px;font-size:12px}.v4-check{position:absolute;top:5px;right:5px;border-radius:50%;background:#355747;color:white;min-width:23px;height:23px;display:grid;place-items:center;font-size:12px}.v4-chosen{outline:2px solid #355747;outline-offset:-2px}.v4-primary{color:#315948;font-weight:600;min-height:42px}.v4-template{padding:5px 38px 10px}.v4-template canvas{width:100%;border-radius:10px}.v4-books{margin-top:20px;background:#fff8;border-radius:16px}.v4-page{height:110px;background:#eee9dc;border-radius:12px;display:grid;place-items:center}.scroll .pickswitch{overflow-x:auto;white-space:nowrap}.sheet .scroll{max-height:63cqh}.list button>span{display:flex;align-items:center;gap:8px}";document.head.append(style);
 window.v4Test={state:S,handle,failImport(k,index=qMedia().length){failure.push({id:k,index});render()},failCommit(on){S.error=on},engine:E,records:recordsV};
 Promise.all(Object.entries(files).map(async ([k,src])=>{let im=new Image();im.src=src;try{await im.decode();G[k]=im}catch{console.warn("asset",k)}})).then(()=>{if(G.mist)$("#wall").style.backgroundImage=`url("${G.mist.src}")`;render();window.v4Ready=true})
})();

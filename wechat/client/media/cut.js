const M=require('./store')
const {session}=require('./packs')
const {sourceCells,fitSquare}=require('./cut-layout')
const {components,cleanSpecks}=require('./components')
function tensor(data){
 const input=new Float32Array(307200)
 for(let j=0;j<3;j++)for(let i=0;i<102400;i++)input[i+102400*j]=(data[4*i+j]/255-[.485,.456,.406][j])/[.229,.224,.225][j]
 return input
}
// A common lightweight-model failure is translucent white fur inside a
// foreground silhouette. Rebuild only the confident interior, keeping the
// original fractional boundary; do not use brightness as a background mask.
function flatBackdrop(rgba,out,rect,lo,hi){
 if(!rgba)return null
 // A flat studio backdrop is estimated only from low-confidence near-edge
 // samples. Require the same color on multiple sides; never assume white fur
 // itself is background just because it is light.
 const buckets=new Map(),margin=Math.max(5,Math.round(Math.min(rect.w,rect.h)*.065));let total=0
 for(let side=0;side<4;side++)for(let j=0;j<(side%2?rect.h:rect.w);j+=3){
  const x=side%2?(side===1?rect.x+rect.w-1-margin:rect.x+margin):rect.x+j,y=side%2?rect.y+j:(side===0?rect.y+margin:rect.y+rect.h-1-margin)
  const i=y*320+x,k=i*4,r=rgba[k],g=rgba[k+1],b=rgba[k+2]
  if((out[i]-lo)/(hi-lo)>.13||Math.min(r,g,b)<155||Math.max(r,g,b)-Math.min(r,g,b)>45)continue
  total++;const key=(r>>3)*1024+(g>>3)*32+(b>>3),q=buckets.get(key)||{count:0,r:0,g:0,b:0,sides:0}
  q.count++;q.r+=r;q.g+=g;q.b+=b;q.sides|=1<<side;buckets.set(key,q)
 }
 const q=[...buckets.values()].sort((a,b)=>b.count-a.count)[0]
 if(!q||q.count<Math.max(18,total*.22)||(q.sides&(q.sides-1))===0)return null
 return [q.r/q.count,q.g/q.count,q.b/q.count]
}
function repairInterior(out,data,rect,lo,hi,rgba){
 const size=102400,keep=new Uint8Array(size),outside=new Uint8Array(size),queue=new Int32Array(size),distance=new Uint16Array(size)
 let strong=0,support=0,soft=0
 const bg=flatBackdrop(rgba,out,rect,lo,hi)
 for(let y=rect.y;y<rect.y+rect.h;y++)for(let x=rect.x;x<rect.x+rect.w;x++){
  const i=y*320+x,v=(out[i]-lo)/(hi-lo),a=data[i*4+3]
  const k=i*4,edge=Math.min(x-rect.x,y-rect.y,rect.x+rect.w-1-x,rect.y+rect.h-1-y)
  const different=bg&&v>=.035&&Math.max(Math.abs(rgba[k]-bg[0]),Math.abs(rgba[k+1]-bg[1]),Math.abs(rgba[k+2]-bg[2]))>16&&!(edge<10&&Math.min(rgba[k],rgba[k+1],rgba[k+2])>=243)
  if(v>=.14||different){keep[i]=different?2:1;support++}if(a>=220)strong++;else if(a>8)soft++
 }
 // Only refine a substantial mask, and avoid unstable near-full-frame support.
 if(strong<350||soft<(strong+soft)*.045||support>rect.w*rect.h*.94||support>(strong+soft)*1.75)return
 let head=0,tail=0
 const push=(x,y)=>{if(x<rect.x||y<rect.y||x>=rect.x+rect.w||y>=rect.y+rect.h)return;const i=y*320+x;if(!keep[i]&&!outside[i]){outside[i]=1;queue[tail++]=i}}
 for(let x=rect.x;x<rect.x+rect.w;x++){push(x,rect.y);push(x,rect.y+rect.h-1)}
 for(let y=rect.y;y<rect.y+rect.h;y++){push(rect.x,y);push(rect.x+rect.w-1,y)}
 while(head<tail){const i=queue[head++],x=i%320,y=Math.floor(i/320);push(x-1,y);push(x+1,y);push(x,y-1);push(x,y+1)}
 for(let y=rect.y;y<rect.y+rect.h;y++)for(let x=rect.x;x<rect.x+rect.w;x++){
  const i=y*320+x;let d=outside[i]?0:1000
  if(x>rect.x)d=Math.min(d,distance[i-1]+1);if(y>rect.y)d=Math.min(d,distance[i-320]+1);distance[i]=d
 }
 for(let y=rect.y+rect.h-1;y>=rect.y;y--)for(let x=rect.x+rect.w-1;x>=rect.x;x--){
  const i=y*320+x;let d=distance[i];if(x<rect.x+rect.w-1)d=Math.min(d,distance[i+1]+1);if(y<rect.y+rect.h-1)d=Math.min(d,distance[i+320]+1);distance[i]=d
  if(d>=4&&(!keep[i]||keep[i]===2||(out[i]-lo)/(hi-lo)>=.20))data[i*4+3]=Math.max(data[i*4+3],255*Math.min(1,(d-3)/5))
 }
}
function mask(out,rect={x:0,y:0,w:320,h:320},rgba){
 if(out.length!==102400)throw Error('主体不清晰')
 let lo=1,hi=0,left=320,top=320,right=-1,bottom=-1
 for(let y=rect.y;y<rect.y+rect.h;y++)for(let x=rect.x;x<rect.x+rect.w;x++){const a=out[y*320+x];if(!Number.isFinite(a))throw Error('主体不清晰');lo=Math.min(lo,a);hi=Math.max(hi,a)}
 if(hi<.28||hi-lo<.12)throw Error('主体不清晰')
 const data=new Uint8ClampedArray(409600)
 let solid=0
 for(let y=rect.y;y<rect.y+rect.h;y++)for(let x=rect.x;x<rect.x+rect.w;x++){
  const i=y*320+x,a=Math.min(1,Math.max(0,((out[i]-lo)/(hi-lo)-.24)/.52));data[i*4+3]=255*a
  if(a>.6)solid++
  if(a>.04){left=Math.min(left,x);top=Math.min(top,y);right=Math.max(right,x);bottom=Math.max(bottom,y)}
 }
 if(solid<Math.max(48,rect.w*rect.h*.0025))throw Error('主体过小或不清晰')
 repairInterior(out,data,rect,lo,hi,rgba)
 const bg=flatBackdrop(rgba,out,rect,lo,hi),original=new Uint8ClampedArray(data)
 for(let y=rect.y+1;y<rect.y+rect.h-1;y++)for(let x=rect.x+1;x<rect.x+rect.w-1;x++){
  const i=y*320+x,k=i*4,v=(out[i]-lo)/(hi-lo)
  if(v<.16||v>=.24||original[k+3]>10)continue
  const neighbors=[i-1,i+1,i-320,i+320].filter(j=>original[j*4+3]>=120).length
  const contrast=bg&&Math.max(Math.abs(rgba[k]-bg[0]),Math.abs(rgba[k+1]-bg[1]),Math.abs(rgba[k+2]-bg[2]))
  if(neighbors>=2||neighbors===1&&(contrast>18||v>.21))data[k+3]=Math.min(54,Math.round((v-.14)*450))
 }
 cleanSpecks(data,320,320)
 left=320;top=320;right=-1;bottom=-1
 for(let y=rect.y;y<rect.y+rect.h;y++)for(let x=rect.x;x<rect.x+rect.w;x++)if(data[(y*320+x)*4+3]>10){left=Math.min(left,x);top=Math.min(top,y);right=Math.max(right,x);bottom=Math.max(bottom,y)}
 if(right<=left||bottom<=top)throw Error('未识别到主体')
 const x=Math.max(rect.x,left-2),y=Math.max(rect.y,top-2)
 return {data,x,y,w:Math.min(right+3,rect.x+rect.w)-x,h:Math.min(bottom+3,rect.y+rect.h)-y}
}
async function loadSource(s,k){
 const c=M.canvas(1,1)
 try{return await M.load(c,M.originalSource(s,k))}catch(e){
  const proxy=s.assets[k]?.proxy
  if(!proxy||proxy===M.originalSource(s,k))throw e
  return M.load(c,proxy)
 }
}
async function cutTileMany(src,tile,transparent,separate=false,limit=30,reuse=[]){
 const c=M.canvas(320,320),x=c.getContext('2d'),rect=fitSquare(tile.w,tile.h)
 if(!transparent){x.fillStyle='#e8e8e8';x.fillRect(0,0,320,320)}
 x.drawImage(src,tile.x,tile.y,tile.w,tile.h,rect.x,rect.y,rect.w,rect.h)
 let a,regions
 if(transparent){
  const data=x.getImageData(0,0,320,320).data;let l=320,t=320,r=-1,b=-1
  for(let y=rect.y;y<rect.y+rect.h;y++)for(let i=rect.x;i<rect.x+rect.w;i++)if(data[(y*320+i)*4+3]>10){l=Math.min(l,i);t=Math.min(t,y);r=Math.max(r,i);b=Math.max(b,y)}
  if(r<=l||b<=t)throw Error('未识别到主体')
  const bx=Math.max(rect.x,l-2),by=Math.max(rect.y,t-2)
  a={x:bx,y:by,w:Math.min(r+3,rect.x+rect.w)-bx,h:Math.min(b+3,rect.y+rect.h)-by}
  if(separate){regions=components(data,320,320);if(!regions)return {original:true,paths:[],total:1}}
 }else{
  const model=await session(),rgba=x.getImageData(0,0,320,320).data,input=tensor(rgba)
  const result=await model.run({'input.1':{type:'float32',shape:[1,3,320,320],data:input.buffer}})
  a=mask(new Float32Array(result['1959'].data),rect,rgba)
  if(separate)regions=components(a.data,320,320)
 }
 const candidates=regions||[a],paths=[];let rejected=0,lastError=''
 for(const [j,bounds] of candidates.slice(0,limit).entries()){
 if(reuse[j]){paths[j]=reuse[j];continue}
 try{
 const bx=Math.max(rect.x,bounds.x),by=Math.max(rect.y,bounds.y)
 a={...bounds,x:bx,y:by,w:Math.min(rect.x+rect.w,bounds.x+bounds.w)-bx,h:Math.min(rect.y+rect.h,bounds.y+bounds.h)-by}
 if(a.data){const im=x.createImageData(320,320);im.data.set(a.data);x.putImageData(im,0,0)}
 const W=tile.w/rect.w,H=tile.h/rect.h,canvas=M.canvas(...M.scale(a.w*W,a.h*H,960)),z=canvas.getContext('2d')
 z.drawImage(src,tile.x+(a.x-rect.x)*W,tile.y+(a.y-rect.y)*H,a.w*W,a.h*H,0,0,canvas.width,canvas.height)
 if(a.data){z.globalCompositeOperation='destination-in';z.drawImage(c,a.x,a.y,a.w,a.h,0,0,canvas.width,canvas.height)}
 const path=await M.tmp(canvas)
 // Verify the encoded file itself, not just the inference mask. On some devices
 // a failed Canvas export used to appear as a selectable blank sticker.
 const probe=M.canvas(96,96),px=probe.getContext('2d')
 const decoded=await M.load(probe,path)
 px.drawImage(decoded,0,0,96,96)
 const pixels=px.getImageData(0,0,96,96).data
 let visible=0
 for(let i=3;i<pixels.length;i+=4)if(pixels[i]>24)visible++
 if(visible<24)throw Error('抠图结果为空白')
 paths[j]=path
 }catch(e){rejected++;lastError=e.message}
 }
 return {paths,total:candidates.length,rejected,lastError}
}
async function cutTile(src,tile,transparent){const r=await cutTileMany(src,tile,transparent,false,1);if(!r.paths[0])throw Error(r.lastError||'未识别到主体');return r.paths[0]}
async function cutMany(s,k,limit=30,progress=()=>{},active=()=>true){
 const asset=s.assets[k]
 if(M.builtIn.has(k)||asset?.sticker&&(asset.parent||asset.stickerReady))return {keys:[k],rejected:0,omitted:0}
 if(asset?.motion){if(asset.sticker)return {keys:[k],rejected:0,omitted:0};throw Error('该动图没有透明背景，暂不支持动态抠图；可用于照片模板')}
 const src=await loadSource(s,k),[w,h]=M.scale(src.width,src.height,768),c=M.canvas(w,h),x=c.getContext('2d')
 x.drawImage(src,0,0,w,h)
 const sheet=sourceCells(x.getImageData(0,0,w,h).data,w,h,src.width,src.height)
 const tiles=sheet||[{x:0,y:0,w:src.width,h:src.height}],keys=[];let rejected=0,lastError='',omitted=0
 for(let i=0;i<tiles.length;i++){
  if(!active())return {keys:[],rejected:0,omitted:0}
  if(keys.length>=limit){omitted+=tiles.length-i;break}
  progress(i+1,tiles.length)
  // Cache independent derived keys; keep original source and older drafts valid.
  const prefix='cut4_'+k+'_'+i+'_',first=Array.from({length:30},(_,j)=>s.assets[prefix+j]).find(Boolean)
  try{
   const room=limit-keys.length
   if(first&&Number.isInteger(first.cutTotal)&&Array.from({length:Math.min(room,first.cutTotal)},(_,j)=>s.assets[prefix+j]).every(Boolean)){
    keys.push(...Array.from({length:Math.min(room,first.cutTotal)},(_,j)=>prefix+j));omitted+=Math.max(0,first.cutTotal-room);continue
   }
   const result=await cutTileMany(src,tiles[i],!!asset?.sticker,!sheet,room,Array.from({length:Math.min(room,first?.cutTotal||0)},(_,j)=>s.assets[prefix+j]?.path))
   if(!active())return {keys:[],rejected:0,omitted:0}
   if(result.original){asset.stickerReady=true;keys.push(k);continue}
   result.paths.forEach((path,j)=>{
    const key=prefix+j
    if(!s.assets[key])s.assets[key]={key,parent:k,path,proxy:path,sticker:true,cutTotal:result.total,personalOrigin:require('../core/session').personal(s,k),sample:!require('../core/session').personal(s,k)}
    keys.push(key)
   })
   rejected+=result.rejected||0;if(result.lastError)lastError=result.lastError
   omitted+=Math.max(0,result.total-room)
  }catch(e){rejected++;lastError=e.message}
 }
 return {keys,rejected,omitted,lastError}
}
async function cut(s,k){const a=await cutMany(s,k,1);if(!a.keys.length)throw Error(a.lastError||'未识别到主体');return a.keys[0]}
module.exports={cut,cutMany,tensor,mask,cutTile}

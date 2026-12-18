// Conservative geometric separation of already segmented foreground, not semantic
// instance detection. Connected or ambiguous subjects remain a single sticker.
function label(data,w,h){
 const size=w*h,labels=new Int32Array(size),queue=new Int32Array(size),parts=[]
 for(let i=0;i<size;i++){
  if(labels[i]||data[i*4+3]<=10)continue
  const id=parts.length+1,q={id,count:0,strong:0,x:w,y:h,r:-1,b:-1}
  let head=0,tail=0;labels[i]=id;queue[tail++]=i
  while(head<tail){
   const j=queue[head++],x=j%w,y=Math.floor(j/w)
   q.count++;if(data[j*4+3]>=160)q.strong++
   q.x=Math.min(q.x,x);q.y=Math.min(q.y,y);q.r=Math.max(q.r,x);q.b=Math.max(q.b,y)
   for(let dy=-1;dy<=1;dy++)for(let dx=-1;dx<=1;dx++){
    const X=x+dx,Y=y+dy,k=Y*w+X
    if(X<0||Y<0||X>=w||Y>=h||labels[k]||data[k*4+3]<=10)continue
    labels[k]=id;queue[tail++]=k
   }
  }
  parts.push(q)
 }
 return {labels,parts}
}
const gap=(a,b)=>Math.max(0,Math.max(a.x-b.r,b.x-a.r),Math.max(a.y-b.b,b.y-a.b))
function cleanSpecks(data,w,h){
 const {labels,parts}=label(data,w,h),main=parts.filter(p=>p.strong>=Math.max(40,w*h*.002))
 if(!main.length)return
 const largest=main.reduce((n,p)=>Math.max(n,p.count),0),margin=Math.max(8,Math.round(Math.min(w,h)*.04))
 const noise=new Set(parts.filter(p=>p.count<Math.min(85,largest*.003)&&main.every(m=>gap(m,p)>margin)).map(p=>p.id))
 if(noise.size)for(let i=0;i<labels.length;i++)if(noise.has(labels[i]))data[i*4+3]=0
}
function components(data,w,h){
 const {labels,parts}=label(data,w,h),size=w*h
 const largest=parts.reduce((n,p)=>Math.max(n,p.strong),0)
 const main=parts.filter(p=>p.strong>=Math.max(35,largest*.065,size*.0015))
 if(!main.length)return null
 const margin=Math.max(4,Math.round(Math.min(w,h)*.035)),groups=[]
 function merge(a,b){a.x=Math.min(a.x,b.x);a.y=Math.min(a.y,b.y);a.r=Math.max(a.r,b.r);a.b=Math.max(a.b,b.b);a.ids.push(...b.ids)}
 for(const p of main){
  const q={...p,ids:[p.id]}
  for(let i=groups.length-1;i>=0;i--)if(gap(q,groups[i])<=margin){merge(q,groups[i]);groups.splice(i,1);i=groups.length}
  groups.push(q)
 }
 for(const p of parts){
  if(main.includes(p))continue
  const candidates=groups.map(g=>({g,d:gap(g,p)})).sort((a,b)=>a.d-b.d)
  if(candidates[0].d<=margin*2)merge(candidates[0].g,{...p,ids:[p.id]})
  // A substantial disconnected region that cannot be associated reliably means
  // the geometry is ambiguous. Preserve the original composite instead.
  else if(p.count>=Math.max(20,largest*.004))return null
 }
 if(groups.length<2||groups.length>30)return null
 groups.sort((a,b)=>Math.abs(a.y-b.y)<margin*2?a.x-b.x:a.y-b.y)
 return groups.map(g=>{
  const ids=new Set(g.ids)
  const x=Math.max(0,g.x-2),y=Math.max(0,g.y-2)
  return {get data(){const rgba=new Uint8ClampedArray(data.length);for(let i=0;i<size;i++)if(ids.has(labels[i]))rgba[i*4+3]=data[i*4+3];return rgba},x,y,w:Math.min(w,g.r+3)-x,h:Math.min(h,g.b+3)-y}
 })
}
module.exports={components,cleanSpecks}

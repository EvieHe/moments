// Conservative sheet detection: only split a two-dimensional regular grid when
// every internal seam is blank and every cell contains visible content.
const blank=(d,i)=>d[i+3]<16||Math.min(d[i],d[i+1],d[i+2])>=239&&Math.max(d[i],d[i+1],d[i+2])-Math.min(d[i],d[i+1],d[i+2])<=18
function grid(data,w,h){
 if(w<96||h<96||data.length!==w*h*4)return null
 const line=(vertical)=>{
  const len=vertical?w:h,span=vertical?h:w,out=[]
  for(let p=0;p<len;p++){
   let n=0
   for(let q=0;q<span;q++)if(blank(data,(vertical?q*w+p:p*w+q)*4))n++
   out.push(n/span>=.989)
  }
  const runs=[];let start=-1
  for(let p=0;p<=len;p++){
   if(out[p]){if(start<0)start=p}
   else if(start>=0){if(p-start>=1)runs.push({start,end:p,mid:(start+p)/2});start=-1}
  }
  return runs.filter(r=>r.start>len*.10&&r.end<len*.90)
 }
 function axis(vertical){
  const len=vertical?w:h,runs=line(vertical)
  for(let n=5;n>=2;n--){
   let seams=[]
   for(let j=1;j<n;j++){
    const target=j*len/n,near=runs.filter(r=>Math.abs(r.mid-target)<len/n*.14).sort((a,b)=>Math.abs(a.mid-target)-Math.abs(b.mid-target))[0]
    if(!near)break
    seams.push(near)
   }
   if(seams.length===n-1){
    const bounds=[0,...seams.map(r=>Math.round(r.mid)),len]
    if(bounds.every((p,i)=>!i||p-bounds[i-1]>=len/n*.72))return bounds
   }
  }
  return null
 }
 const xs=axis(true),ys=axis(false)
 if(!xs||!ys||((xs.length-1)*(ys.length-1)>25))return null
 const cells=[]
 for(let row=1;row<ys.length;row++)for(let col=1;col<xs.length;col++){
  const x=xs[col-1],y=ys[row-1],cw=xs[col]-x,ch=ys[row]-y;let visible=0,total=0
  for(let a=y;a<y+ch;a+=2)for(let b=x;b<x+cw;b+=2){total++;if(!blank(data,(a*w+b)*4))visible++}
  if(visible/total<.035)return null
  cells.push({x,y,w:cw,h:ch})
 }
 return cells
}
function sourceCells(data,w,h,W,H){
 const cells=grid(data,w,h)
 if(!cells)return null
 return cells.map(c=>{const x=Math.round(c.x*W/w),y=Math.round(c.y*H/h);return{x,y,w:Math.round((c.x+c.w)*W/w)-x,h:Math.round((c.y+c.h)*H/h)-y}})
}
// Match original geometry when a letterboxed square was used for inference.
function fitSquare(w,h,size=320){
 const f=Math.min(size/w,size/h),dw=Math.max(1,Math.round(w*f)),dh=Math.max(1,Math.round(h*f))
 return {x:Math.floor((size-dw)/2),y:Math.floor((size-dh)/2),w:dw,h:dh}
}
module.exports={grid,sourceCells,fitSquare}

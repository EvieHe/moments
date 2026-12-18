// Fullscreen is a presentation viewport, not a different work or export size.
const {H}=require('../core/geometry')
function viewport(width,height){
 const q=Math.min(width/600,height/H),w=width/q,h=height/q
 return {q,w,h,x:(w-600)/2,y:(h-H)/2}
}
function surfaceSize(width,height,baseWidth){
 // Same upper pixel budget as the original 9:16 canvas, even on wide devices.
 const q=Math.min(baseWidth/Math.min(width,height*9/16),Math.sqrt(baseWidth*baseWidth*16/9/(width*height)),
  baseWidth*16/9/Math.max(width,height))
 return {width:Math.max(1,Math.round(width*q)),height:Math.max(1,Math.round(height*q))}
}
// Draw the original region unchanged, use reflected edge strips only where
// the viewport extends past it. The join shares the same source pixels.
// For a photo, pass its *uncropped* destination so actual source pixels are
// revealed first. No readback, blur filter or extra surface per frame.
function extend(ctx,image,src,dst,view){
 const [sx,sy,sw,sh]=src,[x,y,w,h]=dst,[vx,vy,vw,vh]=view
 function axis(s,n,d,length,start,total){
  const a=[]
  const before=Math.max(0,d-start),after=Math.max(0,start+total-d-length)
  if(before){const k=Math.min(n,before*n/length);a.push([s,k,d-before,before,true])}
  a.push([s,n,d,length,false])
  if(after){const k=Math.min(n,after*n/length);a.push([s+n-k,k,d+length,after,true])}
  return a
 }
 for(const [u,uw,dx,dw,fx] of axis(sx,sw,x,w,vx,vw)){
  for(const [v,sourceH,dy,dh,fy] of axis(sy,sh,y,h,vy,vh)){
   if(!fx&&!fy){ctx.drawImage(image,u,v,uw,sourceH,dx,dy,dw,dh);continue}
   ctx.save();ctx.translate(dx+(fx?dw:0),dy+(fy?dh:0));ctx.scale(fx?-1:1,fy?-1:1)
   ctx.drawImage(image,u,v,uw,sourceH,0,0,dw,dh);ctx.restore()
  }
 }
}
module.exports={viewport,surfaceSize,extend}

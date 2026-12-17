const M=require('./store')
const {session}=require('./packs')
function tensor(data){
 const input=new Float32Array(307200)
 for(let j=0;j<3;j++)for(let i=0;i<102400;i++)input[i+102400*j]=(data[4*i+j]/255-[.485,.456,.406][j])/[.229,.224,.225][j]
 return input
}
function mask(out){
 let lo=1,hi=0,left=320,top=320,right=0,bottom=0
 for(const a of out){lo=Math.min(lo,a);hi=Math.max(hi,a)}
 if(out.length!==102400||hi<.28||hi-lo<.12)throw Error('主体不清晰')
 const data=new Uint8ClampedArray(409600)
 for(let i=0;i<out.length;i++){
  const a=Math.min(1,Math.max(0,((out[i]-lo)/(hi-lo)-.24)/.52))
  data[i*4+3]=255*a
  if(a>.04){const x=i%320,y=Math.floor(i/320);left=Math.min(left,x);top=Math.min(top,y);right=Math.max(right,x);bottom=Math.max(bottom,y)}
 }
 if(right<=left||bottom<=top)throw Error('未识别到主体')
 const x=Math.max(0,left-2),y=Math.max(0,top-2)
 return {data,x,y,w:Math.min(right+3,320)-x,h:Math.min(bottom+3,320)-y}
}
async function cut(s,k){
 if(M.builtIn.has(k)||s.assets[k]?.sticker)return k
 if(s.assets[k]?.motion)throw Error('该动图没有透明背景，暂不支持动态抠图；可用于照片模板')
 const key='cut_'+k
 if(s.assets[key])return key
 const c=M.canvas(320,320),x=c.getContext('2d')
 let src
 try{src=await M.load(c,M.originalSource(s,k))}catch(e){
  const proxy=s.assets[k]?.proxy
  if(!proxy||proxy===M.originalSource(s,k))throw e
  src=await M.load(c,proxy)
 }
 x.drawImage(src,0,0,320,320)
 const model=await session()
 const input=tensor(x.getImageData(0,0,320,320).data)
 const result=await model.run({'input.1':{type:'float32',shape:[1,3,320,320],data:input.buffer}})
 const a=mask(new Float32Array(result['1959'].data)),im=x.createImageData(320,320)
 im.data.set(a.data);x.putImageData(im,0,0)
 const W=src.width/320,H=src.height/320
 const canvas=M.canvas(...M.scale(a.w*W,a.h*H,960)),z=canvas.getContext('2d')
 z.drawImage(src,a.x*W,a.y*H,a.w*W,a.h*H,0,0,canvas.width,canvas.height)
 z.globalCompositeOperation='destination-in';z.drawImage(c,a.x,a.y,a.w,a.h,0,0,canvas.width,canvas.height)
 const path=await M.tmp(canvas)
 s.assets[key]={key,parent:k,path,proxy:path,sticker:true}
 return key
}
module.exports={cut,tensor,mask}

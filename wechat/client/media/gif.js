// GIF89a streaming decoder. Keep a canvas and one restore rectangle, not N full RGBA frames.
function reader(buffer,metadataOnly=false){
 const a=new Uint8Array(buffer)
 let p=0,delay=100,transparent=-1,dispose=0,frames=0,pixels=0
 function part(n){if(n<0||p+n>a.length)throw Error('GIF 数据不完整');p+=n;return a.subarray(p-n,p)}
 const byte=()=>part(1)[0],word=()=>byte()+byte()*256
 if(!/^GIF8[79]a$/.test(String.fromCharCode(...part(6))))throw Error('GIF 格式错误')
 const width=word(),height=word(),flags=byte()
 if(!width||!height||width*height>4000000)throw Error('GIF 尺寸过大')
 part(2)
 const palette=f=>f&128?part(6<<(f&7)):null,global=palette(flags),rgba=metadataOnly?null:new Uint8ClampedArray(width*height*4)
 let prev=null
 function blocks(){
  let n,b=[],len=0
  while((n=byte())){b.push(part(n));len+=n}
  let out=new Uint8Array(len),off=0
  for(const x of b){out.set(x,off);off+=x.length}
  return out
 }
 function next(){
  for(;;){
   const op=byte()
   if(op===59)return null
   if(op===33){
    if(byte()===249){
     if(byte()!==4)throw Error('GIF 控制块错误')
     const f=byte();dispose=f>>2&7;delay=word()*10||100
     const t=byte();transparent=f&1?t:-1;byte()
    }else blocks()
    continue
   }
   if(op!==44)throw Error('GIF 帧错误')
   const x=word(),y=word(),w=word(),h=word(),f=byte(),colors=palette(f)||global
   if(!w||!h||x+w>width||y+h>height||!colors||++frames>400||(pixels+=width*height)>65000000)throw Error('GIF 超出处理范围')
   if(metadataOnly){byte();blocks();const frame={delay};dispose=0;transparent=-1;delay=100;return frame}
   if(prev?.mode===2)for(let j=0;j<prev.h;j++){const i=((prev.y+j)*width+prev.x)*4;rgba.fill(0,i,i+prev.w*4)}
   if(prev?.mode===3)rgba.set(prev.old)
   prev={mode:dispose,x,y,w,h,old:dispose===3?rgba.slice():null}
   const data=decode(byte(),blocks(),w*h)
   let idx=0
   for(const [start,step] of f&64?[[0,8],[4,8],[2,4],[1,2]]:[[0,1]]){
    for(let j=start;j<h;j+=step)for(let i=0;i<w;i++){
     const v=data[idx++],z=((j+y)*width+i+x)*4
     if(v===transparent)continue
     if(3*v>=colors.length)throw Error('GIF 色表错误')
     rgba[z]=colors[3*v];rgba[z+1]=colors[3*v+1];rgba[z+2]=colors[3*v+2];rgba[z+3]=255
    }
   }
   const frame={data:rgba,delay}
   dispose=0;transparent=-1;delay=100;return frame
  }
 }
 return {width,height,next}
}
function decode(min,b,len){
 if(min<2||min>8)throw Error('GIF 编码错误')
 const clear=1<<min,end=clear+1,out=new Uint8Array(len),parent=new Uint16Array(4096),value=new Uint8Array(4096),stack=new Uint8Array(4097)
 let prev=-1,first=0,at=0,bit=0,size=min+1,free=end+1
 while(bit+size<=b.length*8&&at<len){
  const i=bit>>3,code=((b[i]|b[i+1]<<8|b[i+2]<<16)>>(bit&7))&((1<<size)-1)
  bit+=size
  if(code===clear){prev=-1;free=end+1;size=min+1;continue}
  if(code===end)break
  if(code>free||prev<0&&code>=clear)throw Error('GIF 字典错误')
  let k=code,n=0
  if(k===free){stack[n++]=first;k=prev}
  while(k>=clear){if(n>=4096||k>=free)throw Error('GIF 索引错误');stack[n++]=value[k];k=parent[k]}
  first=k;out[at++]=first
  while(n)out[at++]=stack[--n]
  if(prev>=0&&free<4096){
   parent[free]=prev;value[free++]=first
   if(free===(1<<size)&&size<12)size++
  }
  prev=code
 }
 if(at!==len)throw Error('GIF 缺帧')
 return out
}
// Adaptive median-cut local palettes on a 5/5/5 histogram.
function quantize(rgba){
 const freq=new Int32Array(32768),map=new Uint8Array(32768),codes=new Uint16Array(rgba.length/4)
 const used=[]
 for(let i=0,j=0;i<rgba.length;i+=4,j++){
  const c=(rgba[i]>>3)<<10|(rgba[i+1]>>3)<<5|rgba[i+2]>>3
  if(freq[c]++===0)used.push(c)
  codes[j]=c
 }
 function box(a){
  const lo=[31,31,31],hi=[0,0,0];let count=0
  for(const c of a){count+=freq[c];for(let j=0;j<3;j++){const v=c>>(5*j)&31;lo[j]=Math.min(lo[j],v);hi[j]=Math.max(hi[j],v)}}
  const ranges=hi.map((v,i)=>v-lo[i]),max=Math.max(...ranges)
  return {a,count,rank:max*Math.sqrt(count),shift:ranges.indexOf(max)*5}
 }
 const groups=[box(used)]
 while(groups.length<256){
  let idx=0
  for(let i=1;i<groups.length;i++)if(groups[i].rank>groups[idx].rank)idx=i
  const {a,count,rank,shift}=groups[idx]
  if(!rank)break
  a.sort((x,y)=>(x>>shift&31)-(y>>shift&31))
  let n=0,i=0
  while(i<a.length-1&&n<count/2)n+=freq[a[i++]]
  groups[idx]=box(a.slice(0,i));groups.push(box(a.slice(i)))
 }
 const pal=new Uint8Array(768),ind=new Uint8Array(codes.length)
 groups.forEach(({a,count},i)=>{
  const acc=[0,0,0]
  for(const c of a){map[c]=i;for(let j=0;j<3;j++)acc[j]+=(c>>(10-j*5)&31)*freq[c]}
  for(let j=0;j<3;j++)pal[3*i+j]=Math.round(255/31*acc[j]/count)
 })
 for(let i=0;i<ind.length;i++)ind[i]=map[codes[i]]
 return {pal,ind}
}
function encoder(w,h){
 const le=x=>[x&255,x>>8]
 const chunks=[new Uint8Array([71,73,70,56,57,97,...le(w),...le(h),112,0,0,33,255,11,78,69,84,83,67,65,80,69,50,46,48,3,1,0,0,0])]
 function add(rgba,delay){
  const {pal,ind}=quantize(rgba)
  chunks.push(new Uint8Array([33,249,4,4,...le(Math.round(delay/10)),0,0,44,0,0,0,0,...le(w),...le(h),135]),pal)
  const b=[8];let shift=0,bits=0,width=9,free=258,table=new Map(),offset=0
  function push(v){if(!offset||b[offset]===255){offset=b.length;b.push(0)}b[offset]++;b.push(v&255)}
  function emit(c){bits|=c<<shift;shift+=width;while(shift>=8){push(bits);bits>>>=8;shift-=8}}
  emit(256)
  let prev=ind[0]
  for(let i=1;i<ind.length;i++){
   const code=prev*256+ind[i],next=table.get(code)
   if(next!==undefined){prev=next;continue}
   emit(prev)
   if(free===(1<<width)&&width<12)width++
   if(free===4096){emit(256);table.clear();free=258;width=9}
   else table.set(code,free++)
   prev=ind[i]
  }
  emit(prev);if(free===(1<<width)&&width<12)width++;emit(257);if(shift)push(bits)
  b.push(0);chunks.push(new Uint8Array(b))
 }
 function finish(){
  const a=new Uint8Array(1+chunks.reduce((n,b)=>n+b.length,0));let p=0
  for(const b of chunks){a.set(b,p);p+=b.length}
  a[p]=59;return a.buffer
 }
 return {add,finish}
}
module.exports={reader,encoder}

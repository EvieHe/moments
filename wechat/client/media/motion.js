const gif=require('./gif'),T=require('./task')
const sleep=ms=>new Promise(r=>setTimeout(r,ms))
const io=()=>wx.getFileSystemManager()
const off=(width,height)=>wx.createOffscreenCanvas({type:'2d',width,height})
const fail=m=>{throw Error(m)}
function file(path,position=0,length){
 return T.wait(new Promise((ok,no)=>io().readFile({filePath:path,position,...(length?{length}:{}),success:r=>ok(r.data),fail:no})),8000,'读取素材')
}
function detect(buf){
 const b=new Uint8Array(buf),s=String.fromCharCode(...b.subarray(0,16))
 if(/^GIF8[79]a/.test(s))return 'gif'
 // VP8X animation bit: never flatten a known animated WebP silently.
 if(s.slice(0,4)==='RIFF'&&s.slice(8,12)==='WEBP'&&s.slice(12,16)==='VP8X'&&(b[20]&2))return 'animated-webp'
 if(s.slice(4,8)==='ftyp'&&!/heic|heix|hevc|hevx|heim|heis|hevm|hevs|mif1|msf1|avif|avis/.test(s))return 'video'
 return 'image'
}
function embedded(buffer){
 const a=new Uint8Array(buffer),view=new DataView(buffer)
 // Only accept a structurally bounded ISO media suffix containing both media and metadata.
 for(let i=12;i<a.length-16;i++){
  if(a[i]!==102||a[i+1]!==116||a[i+2]!==121||a[i+3]!==112)continue
  const start=i-4
  let p=start,moov=false,mdat=false
  while(p+8<=a.length){
   const size=view.getUint32(p),kind=view.getUint32(p+4)
   if(size<8||size>a.length-p)break
   if(kind===0x6d6f6f76)moov=true
   if(kind===0x6d646174)mdat=true
   p+=size
  }
  if(p===a.length&&moov&&mdat)return start
 }
 return -1
}
function rgba(c,data){
 const x=c.getContext('2d'),p=x.createImageData(c.width,c.height)
 if(data.byteLength!==p.data.length)fail('视频像素格式暂不支持')
 p.data.set(new Uint8Array(data));x.putImageData(p,0,0)
}
async function ingest(entry,key,wantLive,M,active,gifOnly=false,wantMotion=false){
 T.check(active)
 if(/\.livp$/i.test(entry.name||entry.tempFilePath||entry.path||'')){
  entry=await require('./pair').fromFiles([{...entry,path:entry.tempFilePath||entry.path}],file)
  T.check(active);wantLive=true
 }
 let path=entry.tempFilePath||entry.path
 const header=await file(path,0,32),kind=detect(header);T.check(active)
 if(kind==='animated-webp')fail('暂不支持动态 WebP，请使用 GIF 或视频')
 if(gifOnly&&kind!=='gif')fail('未取得 GIF 原件，请从文件导入')
 if(kind!=='gif'&&(/\.gif$/i.test(entry.name||path)||entry.fileType==='gif'))fail('相册未返回GIF原件，请从文件导入')
 let still,live=false,liveSource=''
 wantLive=wantLive||entry.isLivePhoto===true||entry.fileType==='livePhoto'||entry.mediaType==='livePhoto'
 const paired=entry.videoTempFilePath||entry.livePhotoVideoPath
 // Honor explicit motion intent or actual picker metadata. An ordinary JPEG
 // without indicators is indistinguishable from a system-flattened Live Photo.
 // The short XMP probe avoids reading every still photo in full.
 let embeddedHint=false
 const head=new Uint8Array(header),isJpeg=head[0]===255&&head[1]===216,isHeif=String.fromCharCode(...head.subarray(4,8))==='ftyp'
 if(kind==='image'&&(isJpeg||isHeif)&&!wantLive&&!paired&&entry.size>=32&&entry.size<=48*1024*1024){
  const b=new Uint8Array(await file(path,0,Math.min(entry.size,65536)))
  let hint=''
  for(let i=0;i<b.length;i+=4096)hint+=String.fromCharCode(...b.subarray(i,i+4096))
  T.check(active)
  embeddedHint=/(?:MicroVideo|MotionPhoto)\s*=\s*["']1["']|Item:Semantic=["']MotionPhoto["']/.test(hint)
 }
 if(kind==='image'&&entry.fileType!=='video'&&(wantLive||paired||embeddedHint||wantMotion&&!gifOnly)){
  if(paired){
   if(paired===path||detect(await file(paired,0,16))!=='video')fail('未取得有效的实况运动文件')
   still=path;path=paired;liveSource=entry.pairSource||'picker-pair'
  }
  else{
   if(entry.size>48*1024*1024)fail('实况文件过大')
   const bytes=await file(path),pos=embedded(bytes)
   if(pos<0)fail(wantMotion&&!wantLive?'未取得动态原件（M2）':'未获取实况运动段，可从相册另选短视频')
   still=path;path=wx.env.USER_DATA_PATH+'/m33-pair-'+Date.now()+key+'.mp4'
   io().writeFileSync(path,bytes.slice(pos));liveSource='embedded-motion'
  }
  live=true
 }
 if(kind==='gif'){
  if(entry.size>32*1024*1024)fail('GIF 文件过大')
  const d=gif.reader(await file(path)),c=off(d.width,d.height)
  let sticker=false,duration=0,f,n=0,poster=false
  while((f=d.next())){
   T.check(active);duration+=f.delay
   let visible=0,clear=0
   for(let i=3;i<f.data.length;i+=4){if(f.data[i]>=24)visible++;if(f.data[i]<24)clear++}
   // A transparent opening frame is legitimate animation, not a usable poster.
   if(visible){if(clear)sticker=true;if(!poster){rgba(c,f.data);poster=true}}
   if(++n%2===0)await sleep(0)
  }
  if(!poster)fail('GIF 无可见画面')
  if((gifOnly||wantMotion)&&n<2)fail('该 GIF 只有一帧，没有动态效果')
  const proxy=await T.wait(M.tmp(c,sticker?'png':'jpg'),8000,'生成封面',active)
  return n<2?{key,path,proxy,sticker}:{key,path,proxy,sticker,motion:'gif',tag:'GIF',duration:duration/1000}
 }
 if(kind==='video'||entry.fileType==='video'||live){
  if(!wx.createVideoDecoder)fail('当前微信不支持视频解码')
  const info=await T.wait(M.call('getVideoInfo',{src:path}),8000,'识别视频',active)
  if(!info.duration||!info.width||info.duration>120)fail('请选择两分钟内的短片')
  const clip={key,path,video:true,motion:'video',duration:info.duration,tag:live?'实况':'视频',rotation:info.orientation,liveSource}
  const first=await videoFrames(clip,1,640,active)
  clip.proxy=await T.wait(M.tmp(first.surface,'jpg'),8000,'生成封面',active)
  if(still)try{clip.proxy=(await M.still(still,key)).proxy;clip.stillPath=still}catch{}
  return clip
 }
 return T.wait(M.still(path,key),15000,'读取照片',active)
}
function atlas(w,h,count,limit){
 const f=Math.min(1,limit/Math.max(w,h)),width=Math.max(1,Math.round(w*f)),height=Math.max(1,Math.round(h*f))
 const cols=Math.ceil(Math.sqrt(count)),surface=off(width*cols,height*Math.ceil(count/cols))
 const x=surface.getContext('2d'),frames=[]
 function add(c,end,rot=0){
  const a=frames.length%cols*width,b=Math.floor(frames.length/cols)*height
  x.save();x.translate(a+width/2,b+height/2);x.rotate(rot*Math.PI/180)
  const [W,H]=Math.abs(rot)%180?[height,width]:[width,height]
  x.drawImage(c,-W/2,-H/2,W,H);x.restore()
  frames.push({end,rect:[a,b,width,height]})
 }
 return {surface,add,frames,sample(ms){
  const t=ms%frames[frames.length-1].end
  return {image:surface,width,height,rect:(frames.find(f=>t<f.end)||frames[0]).rect}
 }}
}
async function gifFrames(a,budget,limit,active){
 const buf=await T.wait(file(a.path),8000,'读取动图',active),d=gif.reader(buf,true),c=off(d.width,d.height)
 const frames=atlas(d.width,d.height,budget,limit)
 let next=0,time=0,n=0,f
 // Uniformly bound stored samples even for long, variable-delay inputs.
 const delays=[]
 while((f=d.next())){T.check(active);delays.push(f.delay);time+=f.delay;if(delays.length%12===0)await sleep(0)}
 if(!delays.length)fail('GIF 无画面')
 const replay=gif.reader(buf),step=time/budget
 let end=0
 while((f=replay.next())){
  T.check(active);end+=f.delay
  if(next<end&&frames.frames.length<budget){
   rgba(c,f.data);frames.add(c,end)
   next=delays.length<=budget?end:Math.ceil(end/step)*step
  }
  if(++n%2===0)await sleep(0)
 }
 frames.frames[frames.frames.length-1].end=time
 return frames
}
async function videoFrames(a,budget,limit,active){
 T.check(active)
 const decoder=wx.createVideoDecoder()
 try{
  let ended=false
  decoder.on?.('ended',()=>{ended=true})
  await T.wait(decoder.start({source:a.path,mode:1,abortAudio:true}),5000,'启动视频解码',active)
  const end=Math.min(a.duration*1000,5200),step=end/budget
  let frames,c,next=0,origin=null,deadline=Date.now()+12000
  const rot=({right:90,left:-90,down:180})[a.rotation]||Number(a.rotation)||0
  while(Date.now()<deadline){
   T.check(active);let f=decoder.getFrameData()
   if(f&&typeof f.then==='function')f=await T.wait(f,1500,'读取视频帧',active)
   if(!f){
    if(ended||frames&&next>=end-step*.75)break
    await sleep(12);continue
   }
   if(!Number.isFinite(f.pkPts))fail('视频时间戳不可用')
   if(origin===null)origin=f.pkPts
   const t=f.pkPts-origin
   if(t<0){await sleep(0);continue}
   if(t>=end)break
   if(t<next){await sleep(0);continue}
   if(!frames){
    if(f.width*f.height>9000000)fail('视频尺寸过大')
    c=off(f.width,f.height)
    frames=atlas(...(Math.abs(rot)%180?[f.height,f.width]:[f.width,f.height]),budget,limit)
   }
   rgba(c,f.data);next=Math.min(end,(Math.floor(t/step)+1)*step);frames.add(c,next,rot)
   if(frames.frames.length>=budget)break
   await sleep(0)
  }
  if(!frames||budget>1&&frames.frames.length<2)fail('无法解码运动片段')
  if(budget>1)frames.frames[frames.frames.length-1].end=Math.min(end,Math.max(next,frames.frames[frames.frames.length-1].end))
  return frames
 }finally{try{await T.wait(decoder.stop(),800,'停止解码')}catch{}try{decoder.remove()}catch{}}
}
function timeline(w,s){
 const order=[...new Set(w.p.filter(p=>s.assets[p.k]?.motion||p.k==='frost'||p.k==='cat').map(p=>p.k))]
 const n=order.length,groups=n>6?Math.ceil(n/5):1
 return {order,groups,at(k,ms){
  const i=order.indexOf(k)
  if(groups===1)return ms
  const group=Math.floor(i/5),t=ms%(groups*1400)-group*1400
  return t<0||t>=1400?null:t
 }}
}
// Export uses a separate, bounded atlas profile. Reserve canvas cells, not
// nominal sampled frames, so even square inputs stay under the byte ceiling.
const exportBytes=48*1024*1024,previewBytes=24*1024*1024
function profile(n,high=false){
 n=Math.max(1,n)
 const count=n>12?14:n>5?20:n>2?32:48
 const previewSide=n>12?112:n>5?144:n>2?192:256
 const cols=Math.ceil(Math.sqrt(count)),cells=cols*Math.ceil(count/cols)
 const side=Math.min(high?640:previewSide,Math.floor(Math.sqrt((high?exportBytes:previewBytes)/(4*n*cells))))
 return {count,side,cells,bytes:4*n*cells*side*side}
}
async function prepare(a,n,high=false,active){
 const {count,side}=profile(n,high)
 return a.motion==='gif'?gifFrames(a,count,side,active):videoFrames(a,count,side,active)
}
module.exports={file,detect,embedded,ingest,prepare,profile,exportBytes,previewBytes,timeline,videoFrames}

// Deterministic frame clock for GIF, native WebGL recording and share derivatives.
const draw=require('../render/draw'),T=require('./task')
const {encoder}=require('./gif')
const {timeline}=require('./motion')
const {tmp,call}=require('./store')
function blit(c){
 const gl=c.getContext('webgl',{preserveDrawingBuffer:true,alpha:false})
 if(!gl)throw Error('设备无法创建视频画布')
 const program=gl.createProgram(),shaders=[]
 function shader(type,src){
  const sh=gl.createShader(type);gl.shaderSource(sh,src);gl.compileShader(sh)
  if(!gl.getShaderParameter(sh,gl.COMPILE_STATUS))throw Error('无法初始化视频渲染')
  gl.attachShader(program,sh);shaders.push(sh)
 }
 shader(gl.VERTEX_SHADER,'attribute vec2 p; varying vec2 uv;void main(){uv=vec2(.5+p.x*.5,.5-p.y*.5); gl_Position=vec4(p,0.,1.);}')
 shader(gl.FRAGMENT_SHADER,'precision mediump float; varying vec2 uv; uniform sampler2D tex;void main(){gl_FragColor=texture2D(tex,uv);}')
 gl.linkProgram(program)
 if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error('视频渲染初始化失败')
 gl.useProgram(program)
 const v=gl.createBuffer();gl.bindBuffer(gl.ARRAY_BUFFER,v)
 gl.bufferData(gl.ARRAY_BUFFER,new Float32Array([-1,-1,1,-1,-1,1,1,1]),gl.STATIC_DRAW)
 const pos=gl.getAttribLocation(program,'p')
 gl.enableVertexAttribArray(pos);gl.vertexAttribPointer(pos,2,gl.FLOAT,false,0,0)
 const tex=gl.createTexture()
 gl.bindTexture(gl.TEXTURE_2D,tex)
 for(const param of [gl.TEXTURE_MIN_FILTER,gl.TEXTURE_MAG_FILTER])gl.texParameteri(gl.TEXTURE_2D,param,gl.LINEAR)
 for(const param of [gl.TEXTURE_WRAP_S,gl.TEXTURE_WRAP_T])gl.texParameteri(gl.TEXTURE_2D,param,gl.CLAMP_TO_EDGE)
 gl.viewport(0,0,c.width,c.height)
 return {frame(data){
  gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,c.width,c.height,0,gl.RGBA,gl.UNSIGNED_BYTE,new Uint8Array(data.buffer))
  gl.drawArrays(gl.TRIANGLE_STRIP,0,4);gl.flush()
  if(gl.getError()!==gl.NO_ERROR)throw Error('视频帧写入失败')
 },close(){
  gl.deleteTexture(tex);gl.deleteBuffer(v);gl.deleteProgram(program);shaders.forEach(s=>gl.deleteShader(s))
 }}
}
function timed(start,ms=12000){
 return new Promise((ok,no)=>{
  const timer=setTimeout(()=>no(Error('系统录制超时')),ms)
  start(x=>{clearTimeout(timer);ok(x)},e=>{clearTimeout(timer);no(e)})
 })
}
function event(rec,name,fn){return timed((ok,no)=>{
 rec.on(name,ok)
 try{rec.on('error',()=>no(Error('系统录制失败')))}catch{}
 try{const result=fn();result?.then?.(v=>{if(name==='start'||v?.tempFilePath)ok(v)},no)}catch(e){no(e)}
})}
// Native requestFrame calls back when it is ready for drawing, then encodes
// that frame. Await its Promise as well, not merely the callback invocation.
function requestFrame(rec,render){
 return timed((ok,no)=>{
  let result,called=false,finished=false,returned=false
  const complete=()=>{if(called&&returned&&finished)ok()}
  try{
   result=rec.requestFrame(()=>{try{render();called=true;complete()}catch(e){no(e)}})
   returned=true
   if(result&&typeof result.then==='function')result.then(()=>{finished=true;complete()},no)
   else{finished=true;complete()}
  }catch(e){no(e)}
 })
}
async function output(page,w,type,progress,active){
 const c=page.output,video=type==='mp4',gif=type==='gif'
 const width=gif||video?720:1080,height=width*16/9
 c.width=width;c.height=height
 progress(5,'准备素材')
 const media=await T.wait(page.store.prepare(c,page.s,w,true,video||gif,active),60000,'准备素材',active)
 const check=()=>{if(!active())throw Error('已取消')}
 check()
 if(!video&&!gif){progress(35,'高清渲染');draw(c,w,media,0,true);check();progress(85,'生成图片');return T.wait(tmp(c),12000,'生成图片',active)}
 const line=timeline(w,page.s),fps=video?20:12.5
 const duration=line.groups>1?line.groups*1400:Math.max(4000,...w.p.map(p=>p.k==='frost'?5200:Math.min(5200,1000*(page.s.assets[p.k]?.duration||0))))
 // Keep GIFs within our own decode budget so exported files can be imported again.
 const maxFrames=Math.floor(65000000/(width*height))
 const delay=gif?Math.max(80,Math.ceil(duration/maxFrames/10)*10):1000/fps
 const total=Math.ceil(duration/delay)
 let rec,gl,g,started=false
 try{
  if(video){
   if(!wx.createMediaRecorder||!page.encoder)throw Error('当前微信暂不支持视频录制')
   page.encoder.width=width;page.encoder.height=height
   gl=blit(page.encoder)
   rec=wx.createMediaRecorder(page.encoder,{fps,width,height,videoBitsPerSecond:3000,duration:120})
   await T.wait(event(rec,'start',()=>rec.start()),12000,'启动录制',active);started=true
  }else g=encoder(width,height)
  for(let i=0;i<total;i++){
   check()
   const render=()=>{
    check()
    draw(c,w,media,i*delay,false,-1,false)
    const pixels=c.getContext('2d').getImageData(0,0,width,height).data
    if(gif)g.add(pixels,delay)
    else gl.frame(pixels)
   }
   if(gif)render()
   else await T.wait(requestFrame(rec,render),12000,'写入视频帧',active)
   progress(10+Math.round((i+1)/total*75),'逐帧渲染')
   await new Promise(r=>setTimeout(r,0))
  }
  check()
  progress(88,'编码封装')
  if(gif){
   const path=wx.env.USER_DATA_PATH+'/m33-gif-'+Date.now()+'.gif'
   wx.getFileSystemManager().writeFileSync(path,g.finish());return path
  }
  const result=await T.wait(event(rec,'stop',()=>rec.stop()),12000,'编码视频',active);started=false
  if(!result.tempFilePath)throw Error('视频文件未生成')
  const info=await T.wait(call('getVideoInfo',{src:result.tempFilePath}),8000,'校验视频',active)
  if(info.width!==width||info.height!==height||Math.abs(info.duration-total/fps)>.6)throw Error('视频尺寸或时长不符')
  return result.tempFilePath
 }finally{
  if(started)try{await T.wait(Promise.resolve(rec.stop()),1000,'停止录制')}catch{}
  try{await T.wait(Promise.resolve(rec?.destroy?.()),1000,'释放录制')}catch{}
  gl?.close()
 }
}
module.exports={output}

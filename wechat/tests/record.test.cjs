const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),os=require('node:os')
const {createCanvas,loadImage}=require('@napi-rs/canvas')
const {spawn,execFileSync}=require('node:child_process')
const {once}=require('node:events')
const {output}=require('../client/media/output')
const {validate,match,livp}=require('../client/media/pair')
const {videoFrames}=require('../client/media/motion')
const S=require('../client/core/session'),paths=require('../client/core/paths')
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'rec-'))
test.after(()=>fs.rmSync(dir,{recursive:true,force:true}))
test('explicit live pair: reject name and identifier mismatch',()=>{
 const a={name:'a.jpg'},b={name:'b.mov'}
 assert.throws(()=>match([a,b]))
 assert.equal(match([a,{name:'A.MOV'}]).photo,a)
 const str='3f43a114-2a1c-4f98-bc58-41af1120000'
 assert.throws(()=>validate(Buffer.from(str+'1'),Buffer.from(str+'2')))
 validate(Buffer.from(str+'2'),Buffer.from(str+'2'))
 assert.throws(()=>livp(new ArrayBuffer(44)))
})
test('deterministic native recorder orchestration with CPU pixel capture, real FFmpeg and decode sample',async()=>{
 const c=createCanvas(720,1280),file=dir+'/render.mp4'
 const page={output:c,s:S.empty(),encoder:{getContext:()=>gl}}
 const w=S.work(page.s,0),images={}
 for(const k of ['base0','glyphs',w.p[0].k,...require('../client/core/styles')[0].nodes.map(n=>n.asset).filter(Boolean)]){
  images[k]=await loadImage(fs.readFileSync('client'+paths[k]))
 }
 page.store={prepare:async()=>({image:k=>images[k],glyphs:require('../client/core/glyphs'),sample:k=>({image:images[k]}),sticker:()=>false})}
 let pending,worker,num=0
 const gl=new Proxy({NO_ERROR:0,getError:()=>0,texImage2D(...a){pending=Buffer.from(a.at(-1))}},{get:(o,k)=>o[k]??(()=>true)})
 const events={}
 global.wx={
  createOffscreenCanvas:({width,height})=>createCanvas(width,height),
  createMediaRecorder:(canvas,conf)=>({
   on:(k,f)=>events[k]=f,
   start(){
    worker=spawn('ffmpeg',['-v','error','-f','rawvideo','-pix_fmt','rgba','-s','720x1280','-r',String(conf.fps),'-i','pipe:0','-c:v','libx264','-threads','2','-preset','veryfast','-pix_fmt','yuv420p',file])
    events.start()
   },
   requestFrame(cb){assert.equal(pending.length,720*1280*4);num++;worker.stdin.write(pending,cb)},
   async stop(){worker.stdin.end();const [code]=await once(worker,'close');if(code)events.error();else events.stop({tempFilePath:file})}
  }),
  getVideoInfo(o){
   const stream=JSON.parse(execFileSync('ffprobe',['-v','error','-show_streams','-of','json',o.src])).streams[0]
   o.success(stream)
  }
 }
 assert.equal(await output(page,w,'mp4',()=>{},()=>true),file)
 assert.equal(num,80)
 const frames=execFileSync('ffmpeg',['-v','error','-i',file,'-vf','scale=90:160','-pix_fmt','rgba','-f','rawvideo','pipe:1'],{maxBuffer:8e6})
 let i=0
 wx.createVideoDecoder=()=>({start:async()=>{},stop:async()=>{},remove(){},getFrameData(){
  const size=90*160*4
  if(i===80)return null
  const r={width:90,height:160,data:Uint8Array.from(frames.subarray(i*size,(i+1)*size)).buffer,pkPts:i*50};i++;return r
 }})
 const atlas=await videoFrames({path:file,duration:4},20,90)
 assert.equal(atlas.frames.length,20);assert.notDeepEqual(atlas.sample(0).rect,atlas.sample(600).rect)
 if(process.env.REVIEW)fs.copyFileSync(file,process.env.REVIEW+'/render.mp4')
})

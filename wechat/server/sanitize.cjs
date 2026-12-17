const {execFile}=require('node:child_process')
const run=require('node:util').promisify(execFile)
const fs=require('node:fs/promises'),path=require('node:path')
const base=['-v','error','-protocol_whitelist','file','-format_whitelist','mov','-enable_drefs','0']
async function clean(root,b){
 if(b.length<24||b.toString('ascii',4,8)!=='ftyp')throw Error('format')
 const dir=await fs.mkdtemp(path.join(root,'job-')),src=path.join(dir,'in.mp4'),dest=path.join(dir,'out.mp4')
 try{
  await fs.writeFile(src,b,{mode:0o600})
  const {stdout}=await run('ffprobe',[...base,'-show_entries','stream=codec_name,codec_type,width,height,duration,nb_frames','-of','json',src],{timeout:8000,maxBuffer:32768})
  const {streams}=JSON.parse(stdout),v=streams.find(t=>t.codec_type==='video')
  if(!v||v.codec_name!=='h264'||v.width!==720||v.height!==1280||!(+v.duration>=1&&+v.duration<=10)||!(+v.nb_frames>=10&&+v.nb_frames<=300))throw Error('invalid')
  // Only the visible, silent, fixed-size video survives. No input metadata or side streams.
  await run('ffmpeg',['-nostdin',...base,'-threads','2','-noautorotate','-i',src,'-map','0:v:0','-map_metadata','-1','-map_chapters','-1','-an','-sn','-dn','-vf','scale=720:1280,setsar=1,fps=20','-t','10','-c:v','libx264','-threads','2','-preset','veryfast','-crf','17','-maxrate','6M','-bufsize','6M','-pix_fmt','yuv420p','-movflags','+faststart',dest],{timeout:40000,maxBuffer:65536})
  const out=await fs.readFile(dest)
  if(out.length>12*1024*1024)throw Error('size')
  return out
 }finally{await fs.rm(dir,{recursive:true,force:true})}
}
module.exports=clean

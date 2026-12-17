self.onmessage=async({data})=>{
 try{
 const stream=new Blob([data.wasm]).stream().pipeThrough(new DecompressionStream('gzip'))
 const binary=await new Response(stream).arrayBuffer()
 const ff=await createFFmpegCore({wasmBinary:new Uint8Array(binary)})
 ff.FS.writeFile('source.mov',new Uint8Array(data.clip))
 const out=data.h264?'motion.mp4':'motion.webm'
 const args=data.h264?['-c:v','libx264','-preset','ultrafast','-crf','20']:['-c:v','libvpx','-deadline','realtime','-cpu-used','8','-b:v','2100k']
 ff.exec('-v','error','-threads','1','-i','source.mov','-map','0:v:0','-an','-map_metadata','-1','-vf','fps=18,scale=720:720:force_original_aspect_ratio=decrease:force_divisible_by=2,format=yuv420p','-t','8','-threads','1',...args,out)
 const u=ff.FS.readFile(out)
 if(!u.length)throw Error('无法转码')
 postMessage({u},[u.buffer])
 }catch(e){postMessage({error:String(e)})}
}

const gif=GIFEncoder()
self.onmessage=({data:{pixels,w,h,delay,final}})=>{
 try{
 const rgba=new Uint8Array(pixels),palette=quantize(rgba,256,{format:'rgb565'})
 const frame=applyPalette(rgba,palette,'rgb565')
 gif.writeFrame(frame,w,h,{palette,delay,repeat:0})
 if(final){gif.finish();const bytes=gif.bytes();postMessage(bytes,[bytes.buffer])}else postMessage(true)
 }catch(e){postMessage(false)}
}

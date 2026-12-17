// Controlled 12MP geometry, 3 repeated synthetic JPEGs; do not equate to real camera inputs.
const sharp=require('sharp'),fs=require('fs'),assert=require('node:assert/strict'),crypto=require('crypto')
sharp.cache(false);sharp.concurrency(1)
const files=['cat.png','noel-01.jpg','noel-05.jpg'].map((v,i)=>['lab-out/'+v,'lab-out/test'+i+'.jpg'])
async function main(){
 const mode=process.argv[2]
 if(mode==='prep'){
  for(const [src,dst] of files)await sharp(src).resize(4032,3024).jpeg({quality:92}).toFile(dst)
  return
 }
 assert(['full','proxy'].includes(mode))
 const k=Number(process.argv[3])
 assert([1,3].includes(k))
 const result=[],start=performance.now()
 let next=0
 async function work(){
  while(next<30){
   const i=next++,path=files[i%3][1]
   let pipe=sharp(path)
   if(mode==='full'){
    const {data,info}=await pipe.ensureAlpha().raw().toBuffer({resolveWithObject:true})
    pipe=sharp(data,{raw:info})
   }
   result[i]=await pipe.resize(256,192).ensureAlpha().raw().toBuffer()
   assert.equal(result[i].length,256*192*4)
  }
 }
 await Promise.all(Array.from({length:k},work))
 console.log(JSON.stringify({mode,k,ms:Math.round(performance.now()-start),peakKiBLinux:process.resourceUsage().maxRSS,bytes:result.reduce((a,b)=>a+b.length,0),sha:crypto.createHash('sha256').update(Buffer.concat(result)).digest('hex')}))
}
main().catch(e=>{console.error(e);process.exitCode=1})

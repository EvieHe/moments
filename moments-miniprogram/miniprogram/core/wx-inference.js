const {input,normalize,composite,selectMasks}=require('./mask');
const {bounds}=require('./creation');
const MODEL_MD5='8e83ca70e441ab06c318d82300c84806';
async function createEngine(wx,modelPath){
 if(typeof wx.createInferenceSession!=='function'||typeof wx.createOffscreenCanvas!=='function')throw Error('device lacks inference or offscreen canvas');
 const fs=wx.getFileSystemManager();
 const info=await new Promise((resolve,reject)=>fs.getFileInfo({filePath:modelPath,digestAlgorithm:'md5',success:resolve,fail:reject}));
 if(info.digest.toLowerCase()!==MODEL_MD5)throw Error('model checksum mismatch');
 const start=Date.now();const session=wx.createInferenceSession({model:modelPath,precisionLevel:4,allowNPU:false,allowQuantize:false});
 let destroyed=false,busy=false,cached=null,analysis=null;
 function close(){if(!destroyed){destroyed=true;cached=null;session.destroy();}}
 try{await new Promise((resolve,reject)=>{const timer=setTimeout(()=>reject(Error('model load timeout')),30000);session.onError(e=>{clearTimeout(timer);reject(e);});session.onLoad(()=>{clearTimeout(timer);resolve();});});}catch(e){close();throw e;}
 const loadMs=Date.now()-start;
 function surface(w,h){const c=wx.createOffscreenCanvas({type:'2d',width:w,height:h});c.width=w;c.height=h;return c;}
 async function analyze(image){
  if(destroyed)throw Error('engine unavailable');if(cached&&cached.image===image)return cached;
  if(analysis){await analysis;return analyze(image);}
  analysis=(async()=>{const t=Date.now(),small=surface(320,320),sc=small.getContext('2d');sc.drawImage(image,0,0,320,320);
   const tensor=input(sc.getImageData(0,0,320,320).data,320,320),preMs=Date.now()-t;
   const a=Date.now(),result=await session.run({'input.1':{type:'float32',shape:[1,3,320,320],data:tensor.buffer}}),inferMs=Date.now()-a;
   const raw=result['1959'];if(!raw||raw.type!=='float32'||!raw.shape||raw.shape.join(',')!=='1,1,320,320'||!(raw.data instanceof ArrayBuffer))throw Error('unexpected model tensor contract');
   if(destroyed)throw Error('engine unavailable');cached={image,mask:normalize(new Float32Array(raw.data),320,320),preMs,inferMs};return cached;
  })();
  try{return await analysis;}finally{analysis=null;}
 }
 async function run(image,options={}){
  if(destroyed||busy)throw Error('engine unavailable or busy');busy=true;try{
  const t=Date.now(),{mask,preMs,inferMs}=await analyze(image),k=Math.min(1,(options.all?900:1600)/Math.max(image.width,image.height)),w=Math.max(1,Math.round(image.width*k)),h=Math.max(1,Math.round(image.height*k));
  const output=surface(w,h),ctx=output.getContext('2d');ctx.drawImage(image,0,0,w,h);const original=ctx.getImageData(0,0,w,h),masks=selectMasks(mask,320,320,options),results=[];
  for(const selected of masks){const data=ctx.createImageData(w,h);data.data.set(composite(original.data,w,h,selected,320,320));const box=bounds(data.data,w,h);ctx.putImageData(data,0,0);const cropped=surface(box.width,box.height);cropped.getContext('2d').drawImage(output,box.x,box.y,box.width,box.height,0,0,box.width,box.height);results.push({canvas:cropped,width:box.width,height:box.height,loadMs,preMs,inferMs,totalMs:Date.now()-t});}
  return options.all?results:results[0];
  }finally{busy=false;}
 }
 return {run,analyze,close,loadMs};
}
module.exports={createEngine,MODEL_MD5};
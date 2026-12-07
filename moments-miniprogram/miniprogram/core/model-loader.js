const {MODEL_MD5,createEngine}=require('./wx-inference');
let pending=null;
const api=(fn,o)=>new Promise((resolve,reject)=>fn({...o,success:resolve,fail:reject}));
async function pathFor(wx,loaders){
 const fs=wx.getFileSystemManager(),path=wx.env.USER_DATA_PATH+'/moments-u2netp-v1.onnx';
 const info=()=>api(fs.getFileInfo.bind(fs),{filePath:path,digestAlgorithm:'md5'});
 try{if((await info()).digest===MODEL_MD5)return path;}catch(e){}
 if(!loaders||typeof wx.base64ToArrayBuffer!=='function')throw Error('此版本未包含端侧模型');
 const chunks=[];
 for(const load of loaders){const encoded=await load();if(typeof encoded!=='string'||!encoded.length)throw Error('模型分包不可用');chunks.push(new Uint8Array(wx.base64ToArrayBuffer(encoded)));}
 const joined=new Uint8Array(chunks.reduce((n,x)=>n+x.length,0));let pos=0;for(const c of chunks){joined.set(c,pos);pos+=c.length;}
 fs.writeFileSync(path,joined.buffer);
 if((await info()).digest!==MODEL_MD5){try{fs.unlinkSync(path);}catch(e){}throw Error('模型校验失败');}
 return path;
}
function defaultLoaders(){if(typeof require.async!=='function')return null;return [()=>require.async('../modelpart0/weights.js'),()=>require.async('../modelpart1/weights.js'),()=>require.async('../modelpart2/weights.js'),()=>require.async('../modelpart3/weights.js')];}
async function prepare(wx){if(!pending)pending=pathFor(wx,defaultLoaders()).finally(()=>{pending=null;});return createEngine(wx,await pending);}
module.exports={prepare,pathFor};

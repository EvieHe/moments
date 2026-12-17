// Materialize only requested assets from independent native resource subpackages.
// The canvas and thumbnails use JPEG/PNG throughout, including alpha.
const index=require('../core/asset-index')
const loaders=require('../core/asset-parts')
const pending=new Map(),files=new Map()
function part(i){
 if(!pending.has(i)){
  pending.set(i,new Promise((resolve,reject)=>{
   const timer=setTimeout(()=>reject(Error('模板资源下载超时')),20000)
   const done=value=>{clearTimeout(timer);resolve(value)}
   const fail=()=>{clearTimeout(timer);reject(Error('模板资源下载失败'))}
   try{
    const result=loaders[i](done,fail)
    if(result&&typeof result==='object')done(result)
   }catch{fail()}
  }).catch(e=>{pending.delete(i);throw e}))
 }
 return pending.get(i)
}
async function resolve(path){
 const item=index.lookup[path]
 if(!item)return path
 const name=wx.env.USER_DATA_PATH+'/m33-art-'+item.digest+'-'+path.split('/').pop()
 if(files.get(path)===name)return name
 const fs=wx.getFileSystemManager()
 try{fs.accessSync(name);files.set(path,name);return name}catch{}
 const bytes=(await part(item.part))[path]
 if(!bytes)throw Error('模板资源缺失')
 fs.writeFileSync(name,wx.base64ToArrayBuffer(bytes))
 files.set(path,name)
 return name
}
function clean(){
 try{
  const keep=new Set(Object.entries(index.lookup).map(([p,a])=>'m33-art-'+a.digest+'-'+p.split('/').pop()))
  const fs=wx.getFileSystemManager(),root=wx.env.USER_DATA_PATH
  for(const name of fs.readdirSync(root))if(name.startsWith('m33-art-')&&!keep.has(name))try{fs.unlinkSync(root+'/'+name)}catch{}
 }catch{}
}
module.exports={resolve,clean,thumbnails:index.thumbnails}

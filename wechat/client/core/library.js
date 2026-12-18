// Private local media repository. Persist only owned media and committed drafts;
// never serialize a remote viewer or an in-flight preview.
const S=require('./session')
const KEY='moments.m33.library.v1'
const ROOT=()=>wx.env.USER_DATA_PATH+'/m33-library'
const fs=()=>wx.getFileSystemManager()
const fields=['path','proxy','stillPath']
const key=()=> 'u'+Date.now().toString(36)+'_'+Math.random().toString(36).slice(2,12)
function exists(p){try{fs().accessSync(p);return true}catch{return false}}
function own(a){
 const f=fs(),root=ROOT(),copied=[],paths=new Map(),out={...a}
 try{if(!exists(root))f.mkdirSync(root,true)
  for(const name of fields){
   const src=a[name];if(!src)continue
   if(src.startsWith(root+'/')){if(!exists(src))throw Error('素材文件已失效');continue}
   if(paths.has(src)){out[name]=paths.get(src);continue}
   const ext=(src.match(/\.[a-zA-Z0-9]{2,5}$/)||['.bin'])[0]
   const dst=root+'/'+key()+'-'+name+ext
   f.copyFileSync(src,dst);copied.push(dst);paths.set(src,dst);out[name]=dst
  }
  if(!out.path||!out.proxy)throw Error('素材文件不完整')
  return out
 }catch(e){for(const p of copied)try{f.unlinkSync(p)}catch{};throw Error('无法保存素材，请检查微信存储空间')}
}
function save(s){
 // Copy before storing: no page mutations or remote preview objects enter the DB.
 const refs=new Set(s.pool)
 for(const works of [s.drafts,s.undo])for(const w of Object.values(works))for(const p of w.p)if(p.k)refs.add(p.k)
 for(const entry of s.works||[])for(const p of entry.work.p)if(p.k)refs.add(p.k)
 const assets=Object.fromEntries(Object.entries(s.assets).filter(([k])=>refs.has(k)))
 wx.setStorageSync(KEY,JSON.stringify({...s,assets,v:2}))
}
function restore(clean=false){
 let raw
 try{raw=wx.getStorageSync(KEY)}catch{return {state:S.empty(),recovered:0}}
 if(!raw)return {state:S.empty(),recovered:0}
 try{
  const d=typeof raw==='string'?JSON.parse(raw):raw
  if(d.v!==2||!Array.isArray(d.pool)||!d.assets||!d.drafts||!d.undo)throw Error('version')
  const s={...S.empty(),...d},invalid=new Set()
  if(!Array.isArray(s.works))s.works=[]
  if(!s.restored||typeof s.restored!=='object'||Array.isArray(s.restored))s.restored={}
  const G=require('./geometry')
  if(!Number.isInteger(s.cat)||!G.tabs[s.cat]||!Array.isArray(s.index)||G.tabs.some((tab,i)=>!Number.isInteger(s.index[i])||!tab[s.index[i]]))throw Error('invalid selection')
  for(const [k,a] of Object.entries(s.assets)){
   if(!a?.path||!a.proxy||fields.some(n=>a[n]&&(!a[n].startsWith(ROOT()+'/')||!exists(a[n]))))invalid.add(k)
  }
  for(const k of invalid)delete s.assets[k]
  s.pool=s.pool.filter(k=>s.assets[k])
  for(const works of [s.drafts,s.undo])for(const w of Object.values(works)){
   if(!Array.isArray(w?.p))throw Error('invalid draft')
   for(const p of w.p)if(invalid.has(p.k)||p.k&&/^(?:u[0-9]|cut[0-9_])/.test(p.k)&&!s.assets[p.k])p.k=null
  }
  // Validate each saved snapshot independently; a damaged entry cannot wipe the library.
  const seen=new Set()
  s.works=s.works.filter(e=>e&&typeof e.id==='string'&&!seen.has(e.id)&&G.templates[e.work?.id]&&Array.isArray(e.work.p)&&e.work.p.length===G.templates[e.work.id].keys.length&&e.work.p.every(p=>p&&typeof p==='object')&&seen.add(e.id))
  for(const e of s.works)for(const p of e.work.p)if(invalid.has(p.k)||p.k&&!s.assets[p.k])p.k=null
  if(clean){
   const kept=new Set(Object.values(s.assets).flatMap(a=>fields.map(n=>a[n])).filter(Boolean))
   try{for(const name of fs().readdirSync(ROOT())){const p=ROOT()+'/'+name;if(!kept.has(p))try{fs().unlinkSync(p)}catch{}}}catch{}
  }
  return {state:s,recovered:invalid.size}
 }catch{return {state:S.empty(),recovered:1}}
}
module.exports={own,save,restore,key,KEY}

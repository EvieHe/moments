// Match an explicitly selected photo + MOV without guessing from unrelated album entries.
function ids(bytes){
 const a=new Uint8Array(bytes)
 // Photo metadata and QuickTime moov may live at opposite ends.
 const chunks=[a.subarray(0,1048576),a.subarray(Math.max(0,a.length-1048576))]
 const found=new Set()
 for(const b of chunks){
  let text=''
  for(let j=0;j<b.length;j+=4096)text+=String.fromCharCode(...b.subarray(j,j+4096))
  for(const id of text.toLowerCase().match(/[\da-f]{8}-(?:[\da-f]{4}-){3}[\da-f]{12}/g)||[])found.add(id)
 }
 return found
}
function validate(photo,video){
 const a=ids(photo),b=ids(video)
 if(a.size&&b.size&&![...a].some(id=>b.has(id)))throw Error('实况配对标识不一致')
}
function match(files){
 const stem=f=>f.name.toLowerCase().replace(/\.[^.]+$/,'')
 const photos=files.filter(f=>/\.(jpe?g|heic|heif)$/i.test(f.name))
 const movies=files.filter(f=>/\.(mov|mp4)$/i.test(f.name))
 if(photos.length!==1||movies.length!==1||stem(photos[0])!==stem(movies[0]))throw Error('请选择同名照片与 MOV 或 MP4')
 return {photo:photos[0],video:movies[0]}
}
// Parse stored entries in the central directory without extracting arbitrary paths.
function livp(buffer){
 const v=new DataView(buffer),a=new Uint8Array(buffer),u16=i=>v.getUint16(i,true),u32=i=>v.getUint32(i,true)
 let p=a.length-22
 while(p>=Math.max(0,a.length-65557)&&u32(p)!==0x06054b50)p--
 if(p<0||u32(p)!==0x06054b50||u16(p+10)>16)throw Error('无法读取 LIVP')
 const files=[]
 let pos=u32(p+16)
 for(let i=0;i<u16(p+10);i++){
  if(u32(pos)!==0x02014b50)throw Error('LIVP 目录错误')
  const n=u16(pos+28),name=String.fromCharCode(...a.subarray(pos+46,pos+46+n))
  if(/\.(jpe?g|heic|heif|mov|mp4)$/i.test(name)){
   const header=u32(pos+42),size=u32(pos+20)
   if(u16(pos+8)&1||u16(pos+10)!==0||size!==u32(pos+24)||u32(header)!==0x04034b50)throw Error('请选未压缩的实况包或同名配对文件')
   const start=header+30+u16(header+26)+u16(header+28)
   if(start+size>p||size<16)throw Error('实况包不完整')
   files.push({name,data:buffer.slice(start,start+size)})
  }
  pos+=46+n+u16(pos+30)+u16(pos+32)
 }
 const photo=files.filter(f=>/\.(jpe?g|heic|heif)$/i.test(f.name)),video=files.filter(f=>/\.(mov|mp4)$/i.test(f.name))
 if(photo.length!==1||video.length!==1)throw Error('实况包须包含一张照片和一段运动')
 return {photo:photo[0].data,video:video[0].data}
}
async function choose(M,read){
 const {tempFiles}=await M.call('chooseMessageFile',{type:'file',count:2,extension:['livp','jpg','jpeg','heic','heif','mov','mp4','MOV','HEIC','JPG']})
 return fromFiles(tempFiles,read)
}
async function fromFiles(tempFiles,read){
 if(tempFiles.reduce((n,f)=>n+(Number(f.size)||0),0)>48*1024*1024)throw Error('实况文件过大')
 let photo,video,path,videoPath
 if(tempFiles.length===1&&/\.livp$/i.test(tempFiles[0].name)){
  ;({photo,video}=livp(await read(tempFiles[0].path)))
  validate(photo,video)
  const prefix=wx.env.USER_DATA_PATH+'/m33-pair-'+Date.now()
  path=prefix+'.jpg';videoPath=prefix+'.mov'
  const fs=wx.getFileSystemManager()
  fs.writeFileSync(path,photo);fs.writeFileSync(videoPath,video)
 }else{
  const pair=match(tempFiles)
  path=pair.photo.path;videoPath=pair.video.path
  validate(await read(path),await read(videoPath))
 }
 return {tempFilePath:path,videoTempFilePath:videoPath,fileType:'image',pairSource:'manual-pair'}
}
module.exports={validate,match,livp,choose,fromFiles}

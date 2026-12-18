function cancelled(e){return /cancel/i.test(e?.errMsg||e?.message||'')}
function message(e){
 const raw=String(e?.errMsg||e?.message||'')
 if(/privacy api banned|api banned/i.test(raw))return '微信平台限制了隐私接口 · I6'
 if(Number(e?.errno??e?.errCode)===112||/not declared|not configured|未声明|未配置/i.test(raw))return '微信未识别相册隐私声明 · I5'
 if(/privacy|private|隐私/i.test(raw))return '请同意小程序隐私说明后重试 · I1'
 if(/auth deny|permission|authorize|scope\.|denied|权限/i.test(raw))return '相册访问未授权，请检查微信设置 · I2'
 if(/invalid|param/i.test(raw))return '相册接口参数不兼容 · I3'
 const n=e?.errCode??e?.errno
 return '相册读取失败 · I4'+(Number.isInteger(n)?'-'+n:'')
}
async function choose(M,room,sticker,videoOnly=false,gifOnly=false){
 // iOS implementations can reject count > 9. Keep batches portable;
 // the session pool accepts up to 30 through repeated ordered imports.
 const count=Math.min(9,room)
 if(!wx.chooseMedia){
  if(videoOnly)throw Error('当前微信版本不支持视频选择')
  const r=await M.call('chooseImage',{count,sourceType:['album'],sizeType:['original']})
  return {tempFiles:r.tempFilePaths.map((tempFilePath,i)=>({tempFilePath,fileType:'image',size:r.tempFiles?.[i]?.size}))}
 }
 return M.call('chooseMedia',{count,mediaType:sticker||gifOnly?['image']:videoOnly?['video']:['image','video'],sourceType:['album'],sizeType:['original']})
}
// wx.chooseMedia/chooseImage are privacy-protected APIs themselves. With no
// custom authorization callback registered, WeChat owns the consent dialog.
// The explicit probe is read-only and runs only after a genuine failure.
async function details(M,e){
 const raw=String(e?.errMsg||e?.message||'未知错误')
 // Only expose platform error text; never include user file paths or payloads.
 const safe=raw.replace(/(?:wxfile|https?|file):\/\/[^\s]+/gi,'[路径已隐藏]').slice(0,180)
 let version='',privacy='无法读取'
 try{
  const a=wx.getAccountInfoSync?.().miniProgram
  if(a)version='版本环境：'+a.envVersion+'\nAppID：'+a.appId
 }catch{}
 if(wx.getPrivacySetting){
  let timer
  try{
   const r=await Promise.race([M.call('getPrivacySetting',{}),new Promise((_,reject)=>{timer=setTimeout(()=>reject(Error('timeout')),1500)})])
   privacy=r.needAuthorization?'需要用户授权':'微信返回无需再次授权'
  }catch{}finally{clearTimeout(timer)}
 }
 const code=e?.errno??e?.errCode
 return [message(e),safe,code!=null?'微信错误码：'+code:'','隐私状态：'+privacy,version].filter(Boolean).join('\n')
}
async function chooseFiles(M,room,sticker){
 if(!wx.chooseMessageFile)throw Error('当前微信不支持聊天文件选择')
 const extension=['gif','png','jpg','jpeg','webp','heic','heif','GIF','PNG','JPG','JPEG','WEBP','HEIC','HEIF']
 if(!sticker)extension.push('mov','mp4','MOV','MP4')
 const result=await M.call('chooseMessageFile',{count:Math.min(9,room),type:'file',extension})
 return {tempFiles:(result.tempFiles||[]).map(f=>({...f,tempFilePath:f.path,fileType:/\.(mov|mp4)$/i.test(f.name)?'video':'image'}))}
}
module.exports={choose,chooseFiles,cancelled,message,details}

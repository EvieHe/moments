function cancelled(e){return /cancel/i.test(e?.errMsg||e?.message||'')}
function message(e){
 const raw=String(e?.errMsg||e?.message||'')
 if(Number(e?.errno??e?.errCode)===112||/not declared|not configured|未声明|未配置/i.test(raw))return '相册隐私接口尚未在微信后台声明 · I5'
 if(/privacy|private|隐私/i.test(raw))return '请同意小程序隐私说明后重试 · I1'
 if(/auth deny|permission|authorize|scope\.|denied|权限/i.test(raw))return '相册访问未授权，请检查微信设置 · I2'
 if(/invalid|param/i.test(raw))return '相册接口参数不兼容 · I3'
 const n=e?.errCode??e?.errno
 return '相册读取失败 · I4'+(Number.isInteger(n)?'-'+n:'')
}
async function choose(M,room,sticker){
 // iOS implementations can reject count > 9. Keep batches portable;
 // the session pool accepts up to 30 through repeated ordered imports.
 const count=Math.min(9,room)
 if(!wx.chooseMedia){
  const r=await M.call('chooseImage',{count,sourceType:['album'],sizeType:['original']})
  return {tempFiles:r.tempFilePaths.map((tempFilePath,i)=>({tempFilePath,fileType:'image',size:r.tempFiles?.[i]?.size}))}
 }
 return M.call('chooseMedia',{count,mediaType:sticker?['image']:['image','video'],sourceType:['album'],sizeType:['original']})
}
module.exports={choose,cancelled,message}

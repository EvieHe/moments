const api=(fn,o)=>new Promise((resolve,reject)=>fn({...o,success:resolve,fail:reject}));
let seq=0;
async function exportPng(wx,canvas){
 try{const r=await api(wx.canvasToTempFilePath,{canvas,fileType:'png'});if(r&&r.tempFilePath)return r.tempFilePath;}catch(e){}
 if(!canvas||typeof canvas.toDataURL!=='function')throw Error('设备无法导出透明图片');
 const url=canvas.toDataURL('image/png'),prefix='data:image/png;base64,';
 if(typeof url!=='string'||!url.startsWith(prefix)||url.length<=prefix.length)throw Error('PNG 编码失败');
 const fs=wx.getFileSystemManager(),path=wx.env.USER_DATA_PATH+'/moments-png-temp-'+Date.now()+'-'+(++seq)+'.png';
 fs.writeFileSync(path,url.slice(prefix.length),'base64');return path;
}
function disposePng(wx,path){if(typeof path==='string'&&path.startsWith(wx.env.USER_DATA_PATH+'/moments-png-temp-')&&/\/moments-png-temp-\d+-\d+\.png$/.test(path)){try{wx.getFileSystemManager().unlinkSync(path);}catch(e){}}}
module.exports={exportPng,disposePng};

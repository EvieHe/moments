// Keep historical test QR codes and old public share paths resolvable.
const main='pages/studio'
const legacy=['pages/home/index','pages/book/index','pages/editor/index','pages/spike/index','pages/index/index']
function fallback({path='',query={}}={}){
 if(path.replace(/^\//,'')===main)return
 const pairs=[]
 if(/^(?:[0-9]|1[0-2])$/.test(String(query.t)))pairs.push('t='+query.t)
 if(typeof query.r==='string'&&/^[A-Za-z0-9_-]{32}\.[A-Za-z0-9_-]{43}$/.test(query.r))pairs.push('r='+query.r)
 if(pairs.length&&/^\d{1,4}$/.test(String(query.v)))pairs.push('v='+query.v)
 wx.reLaunch({url:'/'+main+(pairs.length?'?'+pairs.join('&'):'')})
}
module.exports={main,legacy,fallback}

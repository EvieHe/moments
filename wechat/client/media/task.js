// Native callbacks are not guaranteed to settle (backgrounding or decoder errors).
// Bound each wait and observe task ownership; late callbacks have no UI authority.
function check(active){if(active&&!active())throw Error('已取消')}
function wait(p,ms,label,active){
 return new Promise((resolve,reject)=>{
  let done=false,tick,timer
  const finish=(fn,value)=>{if(done)return;done=true;clearTimeout(timer);clearInterval(tick);fn(value)}
  timer=setTimeout(()=>finish(reject,Error(label+'超时')),ms)
  if(active){const poll=()=>{if(!active())finish(reject,Error('已取消'))};tick=setInterval(poll,40);poll()}
  Promise.resolve(p).then(v=>finish(resolve,v),e=>finish(reject,e))
 })
}
module.exports={check,wait}

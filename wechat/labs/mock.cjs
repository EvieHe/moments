const assert=require('node:assert/strict')
let page,clock=0,queue=[],draws=0
const ctx={drawImage(){draws++},fillRect(){}}
const c={createImage:()=>({set src(v){this.onload()}}),getContext:()=>ctx,requestAnimationFrame:f=>queue.push(f)}
global.Page=p=>page=p
global.wx={createSelectorQuery:()=>({in(){return this},select(){return this},fields(){return this},exec(cb){cb([{node:c}])}})}
Date.now=()=>clock
require(process.cwd()+'/device-lab/lab.js')
page.setData=o=>Object.assign(page.data,o)
page.onReady()
setImmediate(()=>{
 for(const count of [1,3,12,30]){
  draws=0
  page.bench({currentTarget:{dataset:{count}}})
  while(queue.length){clock+=20;queue.shift()()}
  const r=JSON.parse(page.data.report)
  assert.equal(r.active,count);assert.equal(r.p95ms,20)
  assert.equal(draws,(count+30)*(r.intervals+1))
 }
 page.bench({currentTarget:{dataset:{count:3}}})
 page.onHide();queue.shift()();assert.equal(queue.length,0)
 console.log('Mock clock and draw counts OK. Not WeChat or timing evidence.')
})

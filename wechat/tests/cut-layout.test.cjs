const test=require('node:test'),assert=require('node:assert/strict'),{createCanvas}=require('@napi-rs/canvas')
const {grid,sourceCells,fitSquare}=require('../client/media/cut-layout')
const S=require('../client/core/session'),M=require('../client/media/store'),C=require('../client/media/cut')
function synthetic(transparent=false){
 const c=createCanvas(450,450),x=c.getContext('2d');if(!transparent){x.fillStyle='#fff';x.fillRect(0,0,450,450)}
 for(let y=0;y<3;y++)for(let i=0;i<3;i++){
  x.fillStyle='#353535';x.fillRect(i*150+25,y*150+25,100,100)
  x.fillStyle='#fafafa';x.fillRect(i*150+57,y*150+60,35,45)
 }
 return c
}
test('regular white and transparent 3x3 sheets yield nine ordered source regions',()=>{
 for(const tr of [false,true]){const c=synthetic(tr),d=c.getContext('2d').getImageData(0,0,450,450).data
  const a=sourceCells(d,450,450,1254,1254);assert.equal(a.length,9);assert.equal(a[0].x,0);assert.ok(a[1].x>a[0].x);assert.ok(a[3].y>a[0].y);assert.equal(a[8].x+a[8].w,1254);assert.equal(a[8].y+a[8].h,1254)}
})
test('single subject and incomplete grid are not arbitrarily split',()=>{
 const c=createCanvas(450,450),x=c.getContext('2d');x.fillStyle='white';x.fillRect(0,0,450,450);x.fillStyle='#333';x.fillRect(90,60,270,330)
 assert.equal(grid(x.getImageData(0,0,450,450).data,450,450),null)
 const d=synthetic(),z=d.getContext('2d');z.fillStyle='white';z.fillRect(0,0,150,150);assert.equal(grid(z.getImageData(0,0,450,450).data,450,450),null)
 assert.deepEqual(fitSquare(640,320),{x:0,y:80,w:320,h:160})
})
test('multi-result extraction preserves source, trims transparent tiles, supports capacity and cache',async()=>{
 const source=synthetic(true),s=S.empty();S.append(s,[{key:'u1',path:'original',proxy:'original',sticker:true}]);let writes=0
 const old={canvas:M.canvas,load:M.load,tmp:M.tmp}
 M.canvas=createCanvas;M.load=async()=>source;M.tmp=async c=>{assert(c.width<150&&c.height<150);assert(c.getContext('2d').getImageData(0,0,1,1).data[3]<255);return 'generated-'+(++writes)}
 try{
  const a=await C.cutMany(s,'u1',5);assert.equal(a.keys.length,5);assert.equal(a.omitted,4);assert.equal(s.pool.length,1);assert.equal(s.assets.u1.path,'original')
  const b=await C.cutMany(s,'u1');assert.equal(b.keys.length,9);assert.equal(writes,9);assert.equal(new Set(b.keys).size,9);assert(b.keys.every(k=>s.assets[k].parent==='u1'))
  S.focus(s,7);const w=S.work(s),r=S.assign(w,b.keys,-1,{clearSample:k=>!S.personal(s,k)});const sum=S.summary(s,r);assert.equal(sum.repeat,0);assert.equal(sum.unused,0)
  const again=await C.cutMany(s,'u1');assert.deepEqual(again.keys,b.keys);assert.equal(writes,9)
 }finally{Object.assign(M,old)}
})
test('matte repair fills translucent interior but retains background and fractional edge',()=>{
 const out=new Float32Array(320*320)
 for(let y=70;y<250;y++)for(let x=70;x<250;x++)out[y*320+x]=x===70||y===70||x===249||y===249?.5:1
 for(let y=125;y<195;y++)for(let x=125;x<195;x++)out[y*320+x]=.39
 const a=C.mask(out)
 assert.equal(a.data[(160*320+160)*4+3],255)
 assert.equal(a.data[(20*320+20)*4+3],0)
 assert(a.data[(70*320+160)*4+3]>0&&a.data[(70*320+160)*4+3]<255)
})
test('picker reviews separate outputs and one-slot users can choose another candidate',async()=>{
 const pick=require('../client/pages/pick'),s=S.empty();S.append(s,[{key:'u1',path:'original'}]);const old=C.cutMany
 const keys=Array.from({length:9},(_,i)=>'cut2_u1_'+i)
 C.cutMany=async()=>({keys,rejected:0,omitted:0})
 try{const p={s,chosen:['u1'],ticket:0,data:{limit:1,picker:true},setData(v){Object.assign(this.data,v)},grid(){},toast(){assert.fail('unexpected toast')}}
  await pick.extract.call(p);assert.deepEqual(p.review,keys);assert.deepEqual(p.chosen,[keys[0]])
  p.keys=keys;pick.choose.call(p,{currentTarget:{dataset:{i:6}}});assert.deepEqual(p.chosen,[keys[6]])
 }finally{C.cutMany=old}
})

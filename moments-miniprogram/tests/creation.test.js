const assert=require('node:assert/strict'),V=require('../miniprogram/core/viewport'),L=require('../miniprogram/core/layout'),F=require('../miniprogram/core/lift'),N=require('../miniprogram/core/notebook');
let count=0;const ok=x=>{count++;assert.ok(x);},eq=(x,y)=>{count++;assert.deepEqual(x,y);},near=(x,y)=>ok(Math.abs(x-y)<1e-7),bad=f=>{count++;assert.throws(f);};
const p=(id,x,y)=>({id,x,y});
const photo={id:'l_a',kind:'photo',asset:'m_a',x:180,y:240,width:100,height:80,scale:1,angle:0};
const base={width:360,height:480,layers:[photo]};
for(let i=1;i<=200;i++){const v={x:i/3,y:-i/2,zoom:.3+i/100},g=V.begin(v,[p(1,100,100),p(2,200,100)]),q=V.point(v,{x:150,y:100}),next=V.move(g,[p(2,260,120),p(1,80,120)]);const r=V.point(next,{x:170,y:120});near(q.x,r.x);near(q.y,r.y);const pan=V.move(V.begin(v,[p(1,0,0)]),[p(1,10,20)]);near(pan.x,v.x+10);near(pan.y,v.y+20);}
const zoom=V.move(V.begin({x:0,y:0,zoom:1},[p(1,0,0),p(2,10,0)]),[p(1,0,0),p(2,1000,0)]);eq(zoom.zoom,5);
eq(V.move(V.begin({x:0,y:0,zoom:1},[p(1,0,0)]),[p(2,10,0)]),{x:0,y:0,zoom:1});
const extended=V.extend({...base,layers:[{...photo,y:900}]});ok(extended.height>=964);eq(base.height,480);bad(()=>V.extend({...base,layers:[{...photo,y:32768}]}));
const locked={...photo,id:'l_lock',locked:true,x:180,y:180},other=Array.from({length:30},(_,i)=>({...photo,id:'l_'+i,width:40+i*8,height:30+i*5,angle:i/5,kind:i%4===0?'text':'photo',...(i%4===0?{text:'sample'}:{})}));
const scene={...base,layers:[locked,...other]},original=JSON.stringify(scene),out=L.layout(scene);
eq(JSON.stringify(scene),original);eq(out.layers[0],locked);eq(out.layers.length,scene.layers.length);eq(L.layout(scene),out);
for(let i=1;i<out.layers.length;i++){const a=V.bounds(out.layers[i]);ok(a.left>=0&&a.right<=360&&a.top>=0&&a.bottom<=out.height);for(let j=0;j<i;j++){const b=V.bounds(out.layers[j]);ok(a.right<=b.left||a.left>=b.right||a.bottom<=b.top||a.top>=b.bottom);}}
const appended=L.layout(scene,{appendIds:['l_0','l_1']});eq(appended.layers[3],scene.layers[3]);eq(appended.layers[0],locked);
const a=F.start(p(7,10,20),'l_a',1);eq(F.update(a,p(8,40,20),null,0,true),a);eq(F.update(a,p(7,19,20),null,0,true),null);ok(F.update(a,p(7,17,20),null,0,true));
const loading={...a,phase:'loading'};eq(F.ready(loading,2,{}),null);eq(F.ready(a,1,{}),null);const held=F.ready(loading,1,{});eq(held.phase,'held');ok(!F.canDrop(held,p(7,10,20),true,false));ok(F.canDrop(held,p(7,30,20),true,false));ok(!F.canDrop(held,p(8,30,20),true,false));
const t=F.update(held,p(7,200,400),'today',100,true);ok(!F.dwell(t,1099));ok(F.dwell(t,1100));const switched=F.update(t,p(7,230,400),'other',1090,false);ok(!F.dwell(switched,1100));
const opened=F.opened(t,'today');ok(!F.canDrop(opened,p(7,200,400),true,false));const moved=F.update(opened,p(7,200,300),null,1200,true);ok(F.canDrop(moved,p(7,200,300),true,false));ok(!F.canDrop(moved,p(7,200,300),false,false));ok(!F.canDrop(moved,p(7,200,300),true,true));
const d='2026-12-06',otherDate='2026-12-07',value=N.savePage(N.empty(),d,base),sticker={asset:'m_b',sourceAsset:'m_a',width:100,height:80,name:''},layer={...photo,id:'l_sticker',kind:'sticker',asset:'m_b',sourceAsset:'m_a'};
const placed=F.place(value,otherDate,sticker,layer,{x:150,y:200});eq(N.page(placed.value,d).scene,base);eq(Object.keys(value.pages).length,1);eq(value.stickers.length,0);eq(placed.value.stickers.length,1);eq(N.page(placed.value,otherDate).scene.layers.length,1);eq(placed.layer.x,150);eq(placed.layer.y,200);
const again=F.place(placed.value,d,sticker,layer,{x:100,y:200});eq(again.value.stickers.length,1);eq(N.page(again.value,d).scene.layers.length,2);eq(N.page(again.value,otherDate).scene.layers.length,1);
console.log('PASS '+count+' viewport, layout, lift and atomic placement assertions');
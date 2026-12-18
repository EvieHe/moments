// V3.3 design units. All cropping, gesture hit tests and export share these boxes.
const D={styles:require('./styles')}
const H=3200/3,Y=(H-800)/2
const list=s=>s.split(' '),cats=list('m4 m13 m20 m22 m23 m29 m35 m37 m40 m53 m66 m89'),year=list('sun2 green3 sun5 rain-building sun1 sky green1 espresso sea wall sun4 snow'),days=list('green3 table portrait window cat green1 espresso sea hero street sun3 rain-interior tea snow dog people girl sun5 green4 sun1 rain-drink umbrella sun4 green2 detail moon-sky forest wide cookie sun2');
const groups=['圣诞','宠物','2026','12 月'];
const templates=[
 ['x69','x35'],['x88','x1 x8 x69'],['x19','x2'],['x44','x48'],['x12','m47 m9 m76 m1 m4 m13 m29 m66 m89 m40 m53 m35',1],
 ['m81',cats,1],['x92','c2'],['m84',cats,1],
 ['b8516793',year],['b4421289',year],
 ['b7468962',days],['b15902765',days],['b28588326','detail window hero table drop-coffee sun4 wide sun1 alone']
].map(([bg,k,stick],id)=>({bg,id,stick:!!stick,keys:typeof k==='string'?list(k):k,group:id<5?0:id<8?1:id<10?2:3}));
const tabs=groups.map((_,i)=>templates.filter(t=>t.group===i))
const fresh=k=>({k,x:0,y:0,z:1});
function handleSlot(t,j){
 if(t.id===8||t.id===9)return (j+1)+' 月';
 if(t.id===10||t.id===11)return '12 月 '+(j+1)+' 日';
 if(t.id===1)return '第 '+(3-j)+' 格';
 if(t.id===5||t.id===7)return (j+1)+' 点';
 return t.keys.length===1?'':('第 '+(j+1)+' 格')
}
const B=(x,y,w,h,a=0)=>({x,y,w,h,angle:a}),centers=[[70,24],[80,37],[81,50],[77,64],[67,77],[49,83],[28,77],[18,64],[17,50],[20,35],[30,23],[50,19]],numbers=[[75,15],[90,30],[94,46],[91,63],[79,82],[49,93],[17,84],[8,66],[6,49],[10,29],[25,15],[50,9]];
function boxes(id){
 if(id<5)return D.styles[id].nodes.filter(a=>['photo','sticker'].includes(a.type)).map(a=>a.background?B(300,400,600,H):a);
 if(id===6)return [B(300,400,600,H)];
 return templates[id].keys.map((_,j)=>{
 let u=(j-2)*Math.PI/6,x=j%3,y=Math.floor(j/3);
 if(id===5)return B((centers[j][0]-50)*5.77+300,(centers[j][1]-50)*7.82+400,111,111);
 if(id===7)return B(300+234*Math.cos(u),400+280*Math.sin(u),120,120);
 if(id<10)return B(120+180*x,(.358+.165*y)*H-Y,123.6,.104*H);
 if(id===12)return B(147+x*153,400+(-30.75+y*31.3)*6,129,129);
 let sea=id===11,v=j+(sea?1:2),w=sea?68.88:68.16;
 return B(300+(v%7-3)*w,(sea?.30:.459)*H-Y+Math.floor(v/7)*(sea?.082*H:w)+(sea?27.12:w/2),sea?54.24:w,sea?54.24:w)
 })
}
function hit(w,x,y,isSticker=()=>false){
 const t=templates[w.id],bs=boxes(t.id);let candidates=[];
 for(let i=0;i<bs.length;i++){
 let a=bs[i],p=w.p[i],r=-(a.angle||0)*Math.PI/180;
 let u=(x-a.x)*Math.cos(r)-(y-a.y)*Math.sin(r),v=(x-a.x)*Math.sin(r)+(y-a.y)*Math.cos(r);
 const st=t.stick||isSticker(p.k);let dx=st?u-p.x:u,dy=st?v-p.y:v;
 if(st&&p.rotation){const a=-p.rotation*Math.PI/180;[dx,dy]=[dx*Math.cos(a)-dy*Math.sin(a),dx*Math.sin(a)+dy*Math.cos(a)]}
 let scale=st?p.z:1,extra=t.id>=8?7:st?4:1;
 if(Math.abs(dx)>a.w*scale/2+extra||Math.abs(dy)>a.h*scale/2+extra)continue;
 if(a.points&&!st){
 let inside=false,px=u/a.w+.5,py=v/a.h+.5;
 for(let n=0,m=a.points.length-1;n<a.points.length;m=n++){
 const [ax,ay]=a.points[n],[bx,by]=a.points[m];
 if((ay>py)!==(by>py)&&px<(bx-ax)*(py-ay)/(by-ay)+ax)inside=!inside
 }
 if(!inside)continue
 }
 if(t.id===11&&Math.hypot(dx,dy)>a.w/2+6)continue;
 candidates.push([Math.hypot(dx,dy),i])
 }
 return candidates.sort((a,b)=>a[0]-b[0])[0]?.[1]??-1
}
function orderFor(t){
 const b=boxes(t.id),indices=t.keys.map((_,i)=>i);
 return t.id===1?indices.sort((a,z)=>b[a].y-b[z].y):indices
}
function assignment(w,t,a,j,{repeat=false,clearSample}={}){
 const result=copy(w);
 if(!a.length)return result;
 if(j>=0){if(result.p[j].k!==a[0])result.p[j]=fresh(a[0]);
  if(clearSample)result.p.forEach((p,i)=>{if(i!==j&&clearSample(p.k))result.p[i]=fresh(null)})}
 else orderFor(t).forEach((slot,i)=>{
  if(i<a.length||repeat&&t.stick){const key=a[i%a.length];if(result.p[slot].k!==key)result.p[slot]=fresh(key);}
  else if(clearSample?.(result.p[slot].k))result.p[slot]=fresh(null);
 });
 return result
}

const copy=w=>JSON.parse(JSON.stringify(w))
module.exports={H,Y,B,templates,tabs,groups,boxes,hit,assignment,orderFor,handleSlot,copy,fresh,numbers}

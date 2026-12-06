const V=require('./viewport');const {validate}=require('./scene');
const copy=x=>JSON.parse(JSON.stringify(x));
function layout(scene,{appendIds=null}={}){
 validate(scene);const next=copy(scene),append=appendIds&&new Set(appendIds),fixed=next.layers.filter(l=>l.locked||(append&&!append.has(l.id))),movable=next.layers.filter(l=>!fixed.includes(l));if(!movable.length)return next;
 const pad=24,gap=16,inner=scene.width-2*pad,col=(inner-gap)/2;if(col<=0)throw Error('paper too narrow');let y=Math.max(pad,...fixed.map(l=>V.bounds(l).bottom+gap)),row=[],rowH=0;
 function flush(){if(!row.length)return;y+=rowH+gap;row=[];rowH=0;}
 for(const l of movable){const wide=l.kind==='text'||l.width/l.height>1.45;const available=wide?inner:col;if(wide||row.length===2)flush();
 const scale=Math.min(1,available/l.width);l.angle=0;l.scale=Math.max(.2,scale);if(l.width*l.scale>available){const factor=available/(l.width*l.scale);l.width*=factor;l.height*=factor;}
 const h=l.height*l.scale;l.x=wide?scene.width/2:pad+col/2+row.length*(col+gap);l.y=y+h/2;row.push(l);rowH=Math.max(rowH,h);if(wide)flush();
 }flush();return validate(V.extend(next));
}
module.exports={layout};
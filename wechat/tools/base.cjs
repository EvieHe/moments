const {createCanvas:canvas}=require('@napi-rs/canvas')
const {templates,H,Y}=require('../client/core/geometry')
module.exports=function build(D,img){
let backdrops={},exportingFrame=false;
function backdrop(id){
 if(backdrops[id])return backdrops[id];
 let el=canvas(1080,1920),c=el.getContext('2d');c.scale(1.8,1.8);
 if(id<5||id===5||id===7){
 let p=D.styles[id]?.paper||{bg:'#536C4F',stock:'cotton'};
 c.fillStyle=p.bg;if(p.stops?.length){let g=c.createLinearGradient(0,0,0,H);p.stops.forEach(v=>g.addColorStop(v.at,v.hex));c.fillStyle=g}
 c.fillRect(0,0,600,H);
 if(p.stock){c.globalAlpha=id===0?.21:id===1?.16:id===4?.22:.1;c.drawImage(img(p.stock),0,0,600,H);c.globalAlpha=1}
 if(id===5)c.drawImage(img('face'),0,Y,600,800)
 }else if(id>=8){
 let v=img(templates[id].bg),r=Math.max(600/v.width,H/v.height),z=[1,1,1,1,1,1,1,1,1,1,1.42*600/v.width/r,1.43,1.21][id];r*=Math.max(1,z);
 let x=(600-v.width*r)*(id===10?.19:id===11?0:.5),y=(H-v.height*r)*(id===10?1:id===11?0:id===8?.3:.5);
 c.filter=['sepia(.2) saturate(.76) brightness(.93) contrast(1.11)','grayscale(.7) brightness(1.21) contrast(.46) brightness(1.16) blur(3px)','brightness(.69) saturate(.95)','saturate(.75) brightness(.94)','grayscale(1) brightness(.34) blur(32px)'][id-8];
 if([8,9,12].includes(id)){c.translate(600,0);c.scale(-1,1)}
 c.drawImage(v,x,y,v.width*r,v.height*r);c.filter='none';
 if(id===10||id===11){c.fillStyle=id===10?'#211b1220':'#80b0cb59';c.fillRect(0,0,600,H)}
 }
 return backdrops[id]=el
}
return backdrop}

const {begin,step}=require('../miniprogram/core/gesture');
function verify(begin,step) {
 let checks=0;
 function eq(a,b){checks++;if(Math.abs(a-b)>1e-8||!Number.isFinite(a))throw new Error('expected '+b+' got '+a);}
 const p=(id,x,y)=>({id,x,y});
 for(let i=0;i<100;i++){
 const pose={x:i,y:2*i,scale:1,angle:0};
 const a=p(1,0,0),b=p(2,10,0);
 const one=step(begin(pose,[a]),[p(1,7,-3)]);eq(one.x,i+7);eq(one.y,2*i-3);
 const two=step(begin(pose,[a,b]),[p(2,20,40),p(1,20,20)]);
 eq(two.x,20-4*i);eq(two.y,20+2*i);eq(two.scale,2);eq(two.angle,Math.PI/2);
 const missing=step(begin(pose,[a,b]),[p(9,20,40)]);eq(missing.x,pose.x);eq(missing.scale,1);
 const zero=step(begin(pose,[a,p(2,0,0)]),[a,b]);eq(zero.x,pose.x);
 const max=step(begin(pose,[a,b]),[a,p(2,1000,0)]);eq(max.scale,8);
 const min=step(begin(pose,[a,p(2,1000,0)]),[a,p(2,1,0)]);eq(min.scale,.2);
 const rebased=step(begin(two,[p(2,20,40)]),[p(2,20,40)]);eq(rebased.x,two.x);eq(rebased.y,two.y);
 }return checks;
}
console.log('PASS '+verify(begin,step)+' assertions');

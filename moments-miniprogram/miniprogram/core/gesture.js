function begin(pose, points) {
  if(!points.length) throw new Error('empty gesture');
  const a={...points[0]}, b=points[1]?{...points[1]}:null;
  return {pose:{...pose},a,b};
}
function step(g, points) {
  const a=points.find(p=>p.id===g.a.id), b=g.b&&points.find(p=>p.id===g.b.id);
  if(!a||(g.b&&!b))return {...g.pose};
  if(!b)return {...g.pose,x:g.pose.x+a.x-g.a.x,y:g.pose.y+a.y-g.a.y};
  const dx=g.b.x-g.a.x,dy=g.b.y-g.a.y,ex=b.x-a.x,ey=b.y-a.y;
  const d=Math.hypot(dx,dy),e=Math.hypot(ex,ey);
  if(d<1||e<1)return {...g.pose};
  const delta=Math.atan2(ey,ex)-Math.atan2(dy,dx);
  const scale=Math.max(.2,Math.min(8,g.pose.scale*e/d)),factor=scale/g.pose.scale;
  const cx=(g.a.x+g.b.x)/2,cy=(g.a.y+g.b.y)/2,mx=(a.x+b.x)/2,my=(a.y+b.y)/2;
  const u=(g.pose.x-cx)*factor,v=(g.pose.y-cy)*factor;
  const result={x:mx+u*Math.cos(delta)-v*Math.sin(delta),y:my+u*Math.sin(delta)+v*Math.cos(delta),scale,angle:g.pose.angle+delta};
  return Object.values(result).every(Number.isFinite)?result:{...g.pose};
}
module.exports={begin,step};

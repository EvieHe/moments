const clamp=(n,a,b)=>Math.max(a,Math.min(b,n));
function fit(w,h,scene){const zoom=Math.min(w/scene.width,h/scene.height);return {x:(w-scene.width*zoom)/2,y:(h-scene.height*zoom)/2,zoom};}
function point(v,p){return {x:(p.x-v.x)/v.zoom,y:(p.y-v.y)/v.zoom};}
function begin(v,points){return {v:{...v},a:{...points[0]},b:points[1]?{...points[1]}:null};}
function move(g,points,min=.15,max=5){const a=points.find(p=>p.id===g.a.id),b=g.b&&points.find(p=>p.id===g.b.id);if(!a||(g.b&&!b))return {...g.v};if(!b)return {...g.v,x:g.v.x+a.x-g.a.x,y:g.v.y+a.y-g.a.y};const d=Math.hypot(g.a.x-g.b.x,g.a.y-g.b.y),e=Math.hypot(a.x-b.x,a.y-b.y);if(d<1||e<1)return {...g.v};const z=clamp(g.v.zoom*e/d,min,max),p=point(g.v,{x:(g.a.x+g.b.x)/2,y:(g.a.y+g.b.y)/2});return {zoom:z,x:(a.x+b.x)/2-p.x*z,y:(a.y+b.y)/2-p.y*z};}
function bounds(l){const c=Math.abs(Math.cos(l.angle)),s=Math.abs(Math.sin(l.angle)),x=(l.width*c+l.height*s)*l.scale/2,y=(l.width*s+l.height*c)*l.scale/2;return {left:l.x-x,right:l.x+x,top:l.y-y,bottom:l.y+y};}
function extend(scene){let bottom=480;for(const l of scene.layers)bottom=Math.max(bottom,bounds(l).bottom+24);if(bottom>32768)throw Error('paper limit reached');return {...scene,height:Math.max(scene.height,Math.ceil(bottom/120)*120>32768?32768:Math.ceil(bottom/120)*120)};}
function constrain(l,scene){const b=bounds(l),w=b.right-b.left,h=b.bottom-b.top;return {...l,x:w>=scene.width?scene.width/2:clamp(l.x,w/2,scene.width-w/2),y:h>=32744?16372:clamp(l.y,h/2,32744-h/2)};}
module.exports={fit,point,begin,move,bounds,extend,constrain};
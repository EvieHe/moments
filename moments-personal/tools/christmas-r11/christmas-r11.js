const TAU=Math.PI*2, clamp=(v,a,b)=>Math.max(a,Math.min(b,v)), fract=v=>v-Math.floor(v), smooth=v=>{v=clamp(v,0,1);return v*v*(3-2*v)}, mix=(a,b,t)=>a+(b-a)*t;
const rand=n=>fract(Math.sin(n*127.1+311.7)*43758.5453123);
function colorGain(v,b){return clamp(b<=1?v*b:v+(1-v)*(b-1)*1.6,0,1)}
function rgb(r,g,b,a=1,bri=1){return `rgba(${Math.round(colorGain(r,bri)*255)},${Math.round(colorGain(g,bri)*255)},${Math.round(colorGain(b,bri)*255)},${a})`}
function dot(c,x,y,r,color,a=1){if(a<=0)return;c.globalAlpha=a;c.fillStyle=color;c.beginPath();c.arc(x,y,r,0,TAU);c.fill()}
function line(c,pts,color,a,w){if(a<=0)return;c.globalAlpha=a;c.strokeStyle=color;c.lineWidth=w;c.beginPath();c.moveTo(pts[0][0],pts[0][1]);for(let i=1;i<pts.length;i++)c.lineTo(pts[i][0],pts[i][1]);c.stroke()}
function glow(c,x,y,r,color,a){if(a<=0)return;const g=c.createRadialGradient(x,y,0,x,y,r);g.addColorStop(0,color);g.addColorStop(.35,color);g.addColorStop(1,'rgba(255,255,255,0)');c.globalAlpha=a;c.fillStyle=g;c.beginPath();c.arc(x,y,r,0,TAU);c.fill()}
function star(c,x,y,r,color,a,points=4,rot=0){if(a<=0)return;c.globalAlpha=a;c.fillStyle=color;c.beginPath();for(let i=0;i<points*2;i++){const ang=-Math.PI/2+i*Math.PI/points+rot,rr=i%2?r*(points===4?.2:.42):r,px=x+Math.cos(ang)*rr,py=y+Math.sin(ang)*rr;i?c.lineTo(px,py):c.moveTo(px,py)}c.closePath();c.fill()}
function gleam(c,x,y,r,color,a){glow(c,x,y,r*3.2,color,a*.16);star(c,x,y,r,color,a,4);dot(c,x,y,Math.max(.5,r*.14),rgb(1,1,1,1),a*.9)}
function treePoint(u,turns,phase,tilt,spread=1){const a=u*TAU*turns+phase,rad=(10+112*u)*spread;return [Math.sin(a)*rad,-118+u*232+Math.cos(a)*rad*tilt*.40]}

// Geometry never depends on time. Time only controls the reveal, light and dust.
const CYCLE=5.2;
const palettes={ice:[[.52,.79,1],[.96,.99,1],[.76,.90,1]],silver:[[.72,.83,.97],[.98,.99,1],[.85,.93,1]],gold:[[.95,.68,.29],[1,.96,.81],[1,.84,.55]]};
const dustSeeds=Array.from({length:2000},(_,i)=>({u:rand(i*17+13),a:rand(i*17+14)*TAU,r:Math.sqrt(rand(i*17+15)),j:rand(i*17+16),k:rand(i*17+17),tw:rand(i*17+18),s:rand(i*17+19)}));
const traceSeeds=Array.from({length:850},(_,i)=>({u:rand(i*11+21001),dx:(rand(i*11+21002)-.5),dy:(rand(i*11+21003)-.5),r:rand(i*11+21004),a:rand(i*11+21005),tw:rand(i*11+21006)}));
const anchors=Array.from({length:27},(_,i)=>({u:.09+rand(i+480)*.82,x:(rand(i+805)-.5)*1.5,tw:rand(i+22)}));
function shapeRadius(u){return 99*Math.pow(1-u,.93)+1.1;}
function fixedPoint(u,tilt){const a=TAU*(3.65*u)+.25;const r=shapeRadius(u);return [Math.cos(a)*r,108-217*u+Math.sin(a)*r*tilt*.80];}
function bell(c,x,y,light,core,alpha){c.save();c.translate(x,y);c.globalAlpha=alpha; c.lineCap='round';c.lineJoin='round';c.strokeStyle=light;c.lineWidth=2.8;c.shadowColor=light;c.shadowBlur=5;
 const path=()=>{c.beginPath();c.moveTo(-10,11);c.bezierCurveTo(-6,8,-7,-3,-4,-6);c.quadraticCurveTo(0,-11,4,-6);c.bezierCurveTo(7,-3,6,8,10,11);c.quadraticCurveTo(0,15,-10,11);c.moveTo(-3,14);c.quadraticCurveTo(0,20,3,14);c.moveTo(0,-7);c.bezierCurveTo(-13,-18,-15,-6,0,-7);c.bezierCurveTo(15,-6,13,-18,0,-7);c.moveTo(-1,-7);c.lineTo(-9,0);c.moveTo(1,-7);c.lineTo(9,0);};path();c.stroke();c.shadowBlur=0;c.lineWidth=.85;c.strokeStyle=core;path();c.stroke();c.restore();}
function growingTree(c,t,p,variant){
 const seconds=t*CYCLE, gain=p.bright,tilt=p.tilt,opacity=p.opacity, colors=palettes[variant];
 const [outer,core,dust]=colors.map(v=>rgb(...v,1,gain));
 // The reference finishes growing around 2.4 s. The loop reset is an authored dissolve.
 const progress=clamp((seconds-.18)/2.13,0,1), reveal=progress<1?progress:1;
 const fade=1-smooth((seconds-4.45)/.75), full=smooth((seconds-1.25)/1.55),alpha=opacity*fade;
 const at=u=>fixedPoint(u,tilt);
 // sparse seed stars are visible before the light begins drawing.
 for(const q of anchors){const x=shapeRadius(q.u)*q.x,y=108-217*q.u;dot(c,x,y,.65+q.tw*.30,core,alpha*(.45+.45*(.5+.5*Math.sin(seconds*3+q.tw*TAU))));}
 bell(c,0,-139,outer,core,alpha*.88);
 // Cup rim light. Start at the bottom, never rotate the completed curve.
 if(reveal>.005){const base=smooth(reveal*8);glow(c,0,108,26,outer,alpha*.07*base);}
 // Interior is a three-dimensional cone of dust, not a ribbon-only particle strip.
 for(const q of dustSeeds){const u=q.u; const wake=smooth((reveal-u)*6+.13);if(wake<=0)continue;
   const radius=shapeRadius(u)*q.r, x=Math.cos(q.a)*radius, y=108-217*u+Math.sin(q.a)*radius*tilt*.8;
   const depth=.35+.65*(.5+.5*Math.sin(q.a));const tw=.25+.75*(.5+.5*Math.sin(seconds*(1.5+q.k*3)+q.tw*TAU))**3;
   const fill=(.33+.67*full)*(.66+.52*u);const aa=alpha*wake*fill*depth*(.40+.60*tw)*(.37+.63*q.j);
   dot(c,x,y,.26+q.s*.62,dust,Math.min(1,aa));if(q.s>.982)gleam(c,x,y,1.5+q.j*1.3,core,Math.min(1,aa*1.5));
 }
 // Discrete bright stars remain in place as the wave reaches them.
 for(const q of anchors){const u=q.u,x=shapeRadius(u)*q.x,y=108-217*u,wake=smooth((reveal-u)*12);if(wake>0){const a=alpha*wake*(.52+.48*(.5+.5*Math.sin(seconds*3.1+q.tw*TAU)));glow(c,x,y,3.5,outer,a*.17);dot(c,x,y,.8+q.tw*.55,core,a);if(q.tw>.76)gleam(c,x,y,2.4,core,a*.83);}}
 // A luminous, tapered stationary ribbon. Both heads advance along the same fixed helix.
 const steps=210;
 for(let j=0;j<steps;j++){
   const u=j/steps,end=Math.min(reveal,(j+1)/steps);if(end<=u)break; const m=(u+end)*.5;
   const pts=[at(u),at(m),at(end)],depth=.55+.45*(.5+.5*Math.sin(TAU*3.65*m+.25));
   const age=reveal-m,head=Math.exp(-age*26),travel=.80+.20*Math.sin(seconds*3.7-m*15);const a=alpha*depth*(.66+.34*head)*travel;
   line(c,pts,outer,a*.065,14);line(c,pts,outer,a*.16,7);line(c,pts,outer,a*.42,3.4);line(c,pts,core,a*.99,1.12+head*.75);
 }
 // Fine powder left by the light, concentrated around the fixed curve.
 for(const q of traceSeeds){const u=q.u,wake=smooth((reveal-u)*30);if(wake<=0)continue; const point=at(u),spread=15+13*Math.sin(Math.PI*u),x=point[0]+q.dx*spread,y=point[1]+q.dy*spread;
   const near=Math.exp(-Math.abs(reveal-u)*14),tw=.35+.65*(.5+.5*Math.sin(seconds*(2+q.tw*3)+q.a*TAU))**2;
   const aa=alpha*wake*(.42+.58*tw)*(.24+.72*q.a)*(.65+.35*full+near*.35);dot(c,x,y,.25+q.r*.68,dust,Math.min(1,aa));
 }
 // Bright traveling head with a second softer wake. The stars at fixed coordinates do not orbit.
 if(reveal>.005&&progress<1){for(const [offset,weight] of [[0,1],[.115,.58]]){const u=reveal-offset;if(u<0)continue;const [x,y]=at(u);const a=alpha*weight;glow(c,x,y,9,outer,a*.28);glow(c,x,y,4,core,a*.40);dot(c,x,y,1.5,core,a);}}
 const apex=at(1),tip=smooth((seconds-2.28)/.28);
 if(tip>0){const a=alpha*tip*(.84+.16*Math.sin(seconds*4)**2);glow(c,apex[0],apex[1]-4,14,outer,a*.22*p.spark);gleam(c,apex[0],apex[1]-4,7.0,core,a*p.spark);}
}
function drawIceTree(c,t,p){growingTree(c,t,p,'ice')}
function drawSilverTree(c,t,p){growingTree(c,t,p,'silver')}
function drawGoldTree(c,t,p){growingTree(c,t,p,'gold')}

// Fixed 3-D branch scaffold. Each tier has downward-swept branch tips and
// independent needles, rather than a cone-shaped solid or a rotating sprite.
const tiers=[{u:.10,r:94,n:13},{u:.25,r:82,n:12},{u:.40,r:68,n:11},{u:.55,r:54,n:10},{u:.69,r:39,n:9},{u:.81,r:25,n:7},{u:.91,r:13,n:5}];
const boughs=tiers.flatMap((tier,k)=>Array.from({length:tier.n},(_,i)=>{
 const id=k*97+i, a=TAU*(i/tier.n+k*.382)+(rand(id+11)-.5)*.23;
 return {u:tier.u, r:tier.r*(.88+.21*rand(id+12)),a,seed:id,depth:.5+.5*Math.sin(a),bend:rand(id+15)};
})).sort((a,b)=>a.depth-b.depth);
const ornaments=Array.from({length:43},(_,i)=>{let u=.08+.79*rand(i+4001),a=TAU*rand(i+4002);return {u,a,r:shapeRadius(u)*(.63+.35*rand(i+4003)),size:1+2.3*rand(i+4004),f:rand(i+4005)}});
const treeMaterial={crystal:{base:[.38,.64,.76],tip:[.85,.96,1],core:[.97,.99,1],halo:[.48,.78,1],branch:.76},pine:{base:[.17,.35,.27],tip:[.53,.72,.50],core:[1,.96,.82],halo:[.91,.75,.43],branch:.96},champagne:{base:[.59,.45,.29],tip:[.94,.80,.56],core:[1,.96,.83],halo:[.91,.73,.42],branch:.77}};
function materialTree(c,t,p,kind){
 const sec=t*CYCLE,m=treeMaterial[kind],tilt=p.tilt, reveal=smooth((sec-.12)/2.25), fade=1-smooth((sec-4.55)/.65), A=p.opacity*fade;
 const [base,tip,core,halo]=[m.base,m.tip,m.core,m.halo].map(v=>rgb(...v,1,p.bright));
 const at=u=>fixedPoint(u,tilt), wake=u=>smooth((reveal-u+.015)/.13), light=u=>smooth((reveal-u)/.12);
 const tw=(seed)=>.66+.34*Math.sin(sec*(1.9+rand(seed)*1.4)+seed*.91)**2;
 c.save();c.lineCap='round';c.lineJoin='round';
 // subtle clustered haze, never a solid triangle: darker depth at the center.
 for(let j=0;j<22;j++){let u=.04+j*.043,r=shapeRadius(u),y=108-217*u, a=wake(u)*A;
   glow(c,0,y,Math.max(8,r*.66),base,a*(kind==='pine'?.055:.027));
 }
 // Needles/ice spicules: projected branches, local downward arc, fixed geometry.
 for(const b of boughs){const k=b.seed,u=b.u,w=wake(u);if(w<.001)continue;
   const depth=.43+.57*b.depth, dx=Math.cos(b.a),dy=Math.sin(b.a),Y=108-217*u, r=b.r;
   const a=A*w*depth*m.branch, length=r*(.9+.10*b.bend);
   const pos=f=>[dx*length*f,Y-14*(1-f)+8*f*f+dy*length*f*tilt*.63];
   const P0=pos(.12),P1=pos(.48),P2=pos(.82),P3=pos(1);
   line(c,[P0,P1,P2,P3],base,a*.67,kind==='pine'?1.25:.8);
   const count=kind==='crystal'?11:16;
   for(let i=0;i<count;i++){
     const f=.22+.76*i/count, q=pos(f), n=5+12*(1-f)*(.65+.35*rand(k*59+i)), side=i%2?1:-1;
     const px=dx*n*.58-side*dy*n*.72,py=4+n*(kind==='pine'?.62:.38)+side*dx*n*.39;
     const e=[q[0]+px,q[1]+py], opacity=a*(.30+.66*rand(k*23+i+170));
     line(c,[q,[q[0]+px*.60,q[1]+py*.45],e],i%4===0?tip:base,opacity,kind==='pine'?.66:.52);
     if(kind==='crystal'&&i%2===0){line(c,[[e[0]-px*.38,e[1]-py*.35],e],tip,opacity*.86,.52);if((i+k)%7===0)dot(c,e[0],e[1],.65,core,opacity*.8*tw(k+i));}
     if(kind==='champagne'&&(i+k)%5===0)dot(c,e[0],e[1],.55,tip,opacity*.88);
   }
   // Short lateral sprays create a soft evergreen silhouette, not bare twigs.
   for(let j=0;j<5;j++){
     let f=.32+j*.145,q=pos(f),side=j%2?1:-1,ext=(15-7*f)*(.8+.35*rand(k*31+j));
     let vx=dx*ext*.64-side*dy*ext*.67,vy=5+ext*.29+side*dx*ext*.26;
     let E=[q[0]+vx,q[1]+vy];line(c,[q,E],base,a*.58,.62);
     for(let h=1;h<=4;h++){
       let z=h/5,xx=q[0]+vx*z,yy=q[1]+vy*z,n=(5.8-3*z)*(kind==='pine'?1.3:1),sg=h%2?1:-1;
       let X=xx+dx*n*.7+sg*dy*n*.85,Y=yy+2.6+sg*dx*n*.36;
       line(c,[[xx,yy],[X,Y]],h%3===0?tip:base,a*(.54+.30*rand(k*17+j*5+h)),kind==='pine'?.85:.55);
       if(kind==='crystal'&&h%3===0){dot(c,X,Y,.50,core,a*.72*tw(k+j+h));}
     }
   }
   // each branch has small offshoots at its outer edge, avoiding a ruler-straight tier
   for(let j=0;j<3;j++){let q=pos(.69+j*.1),length=9-j*1.6;line(c,[q,[q[0]+dx*length+(j-1)*3,q[1]+6+dy*length*tilt*.6]],tip,a*.55,.58)}
 }
 // Fixed luminous garland with separate far/near illumination. No rotation.
 for(let j=0;j<185;j++){let u=j/185,end=Math.min(reveal,(j+1)/185);if(end<=u)break;let mid=(u+end)/2,pts=[at(u),at(mid),at(end)];
   let front=.46+.54*(.5+.5*Math.sin(TAU*3.65*mid+.25));let head=Math.exp(-Math.abs(reveal-mid)*28),aa=A*front*(.57+.43*head);
   if(kind==='champagne'){
     const q=pts[0],e=pts[2],width=(1.8+4.0*front)*(1-.48*mid);c.globalAlpha=aa*.66;c.fillStyle=tip;c.beginPath();c.moveTo(q[0],q[1]-width/2);c.lineTo(e[0],e[1]-width/2);c.lineTo(e[0],e[1]+width/2);c.lineTo(q[0],q[1]+width/2);c.closePath();c.fill();line(c,pts,core,aa*.83,.65);
   }else if(kind==='crystal'){line(c,pts,halo,aa*.13,8);line(c,pts,tip,aa*.47,2.2);line(c,pts,core,aa*.88,.8);}
   else {line(c,pts,halo,aa*.12,3);line(c,pts,tip,aa*.27,.65); if(j%7===0){let q=at(mid);glow(c,q[0],q[1],5,halo,aa*.22);dot(c,q[0],q[1],.9,core,aa*.9*tw(j));}}
 }
 // Dust and frosted tips accumulate behind the head. Motion is localized,
 // with no global movement in the hold phase.
 for(let i=0;i<dustSeeds.length;i+=kind==='pine'?5:2){const q=dustSeeds[i],u=q.u,a=light(u)*A;if(a<.001)continue;
  let r=shapeRadius(u)*q.r,x=Math.cos(q.a)*r,y=108-217*u+Math.sin(q.a)*r*tilt*.62;
  let d=.4+.6*(.5+.5*Math.sin(q.a)),v=a*d*(.15+.55*tw(i))*q.j;
  dot(c,x,y,.26+q.s*.48,kind==='pine'?tip:core,v);
 }
 for(let i=0;i<ornaments.length;i++){let q=ornaments[i],u=q.u,a=light(u)*A*(.65+.35*Math.sin(sec*(1.4+q.f)+q.f*TAU)**2);if(a<.001)continue;
   let x=Math.cos(q.a)*q.r,y=108-217*u+Math.sin(q.a)*q.r*tilt*.65,front=.45+.55*(.5+.5*Math.sin(q.a));
   if(kind==='champagne'){const r=q.size*.72;glow(c,x,y,r*3.3,halo,a*.14);dot(c,x,y,r,tip,a*.78*front);dot(c,x-r*.25,y-r*.28,r*.43,core,a*front);}
   else if(kind==='pine'){glow(c,x,y,5+q.size,halo,a*.20*front);dot(c,x,y,.6+q.size*.33,core,a*front);}
   else {if(i%5===0){gleam(c,x,y,1.5+q.size*.45,core,a*front);}else{dot(c,x,y,.45+q.size*.28,tip,a*front);}}
 }
 // Tiny snow drifts independently and fades at both ends of its flight.
 for(let i=0;i<32;i++){let f=fract(t*(i%3===0?2:1)+rand(i+841)),u=.92-f*.95,y=108-217*u,x=(rand(i+843)-.5)*195+Math.sin(f*TAU+i)*6;
   let a=A*Math.sin(Math.PI*f)*(.12+.32*rand(i+844))*smooth((sec-.7)/1.7);dot(c,x,y,.35+rand(i+845)*.65,core,a);}
 if(reveal>0&&reveal<.998){const q=at(reveal);glow(c,q[0],q[1],10,halo,A*.24);dot(c,q[0],q[1],1.6,core,A*.95);}
 const tipLight=smooth((sec-2.24)/.42);if(tipLight>0){const a=A*tipLight*p.spark;glow(c,0,-121,13,halo,a*.17);star(c,0,-121,kind==='pine'?6:7,core,a*.95,kind==='pine'?5:4);dot(c,0,-121,1.25,core,a);}
 c.restore();
}

window.bakeChristmas=(kind,phase)=>{const c=document.createElement('canvas');c.width=c.height=320;const ctx=c.getContext('2d');ctx.translate(160,160);ctx.scale(.95,.95);const p={tilt:.38,bright:1,opacity:1,spark:1};if(kind==='ice')drawIceTree(ctx,phase,p);else materialTree(ctx,phase,p,kind);return c.toDataURL('image/png').split(',')[1]};

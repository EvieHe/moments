const N=require('./notebook');const V=require('./viewport');
function start(touch,source,token){return {phase:'arming',touch:touch.id,origin:{x:touch.x,y:touch.y},p:{x:touch.x,y:touch.y},source,token,target:null,since:0,opened:null,moved:false};}
function moved(s,p){return Math.hypot(p.x-s.origin.x,p.y-s.origin.y)>8;}
function update(s,p,target,now,inside){if(!s||p.id!==s.touch)return s;const next={...s,p:{x:p.x,y:p.y}};if(s.phase==='arming'&&moved(s,p))return null;if(s.phase!=='held')return next;if(target!==s.target){next.target=target;next.since=now;}if(target){next.moved=false;}else if(s.opened&&inside&&Math.hypot(p.x-s.p.x,p.y-s.p.y)>1)next.moved=true;else if(!inside)next.moved=false;return next;}
function ready(s,token,asset){if(!s||s.token!==token||s.phase!=='loading')return null;return {...s,phase:'held',asset};}
function dwell(s,now){return !!(s&&s.phase==='held'&&s.target&&s.target!==s.opened&&now-s.since>=1000);}
function opened(s,key){return {...s,opened:key,moved:false};}
function canDrop(s,p,inside,overTarget){return !!(s&&s.phase==='held'&&s.touch===p.id&&inside&&!overTarget&&(s.opened?s.moved:moved(s,p)));}
function place(value,key,sticker,layer,p){const added=N.addSticker(value,sticker);const page=N.page(added.value,key);const l=V.constrain({...layer,x:p.x,y:p.y},page.scene);const scene=V.extend({...page.scene,layers:[...page.scene.layers,l]});return {value:N.savePage(added.value,key,scene),scene,layer:l};}
module.exports={start,update,ready,dwell,opened,canDrop,place};
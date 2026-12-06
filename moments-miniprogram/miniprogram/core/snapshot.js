function storeModule(validate){
 const clone=x=>JSON.parse(JSON.stringify(x));
 function checksum(s){let a=2166136261;for(let i=0;i<s.length;i++)a=Math.imul(a^s.charCodeAt(i),16777619);return (a>>>0).toString(16);}
 function decode(raw){const e=JSON.parse(raw);if(e.version!==1)throw Error('unsupported manifest version');if(!Number.isSafeInteger(e.revision)||e.revision<1||typeof e.payload!=='string'||checksum(e.revision+':'+e.payload)!==e.checksum)throw Error('corrupt snapshot');return {revision:e.revision,value:validate(JSON.parse(e.payload))};}
 function open(io){
  let active=-1,revision=0,value=null;let faults=0,found=0;
  for(let i=0;i<2;i++){const raw=io.read(i);if(raw===null)continue;found++;try{const parsed=decode(raw);if(parsed.revision>revision){active=i;revision=parsed.revision;value=parsed.value;}}catch(e){if(e.message==='unsupported manifest version'||e.message==='unsupported notebook schema')throw e;faults++;}}
  if(found&&active===-1)throw Error('no valid snapshot; preserve both files');
  let uncertain=false;
  return {get:()=>value===null?null:clone(value),revision:()=>revision,recovered:faults>0,commit(next){
   if(uncertain)throw Error('reopen store after uncertain commit');
   const payload=JSON.stringify(validate(clone(next))),n=revision+1,slot=active===0?1:0,raw=JSON.stringify({version:1,revision:n,payload,checksum:checksum(n+':'+payload)});
   if(raw.length>2e6)throw Error('manifest exceeds spike budget');
   try{io.write(slot,raw);if(io.read(slot)!==raw)throw Error('snapshot verification failed');decode(raw);}catch(e){uncertain=true;throw e;}
   active=slot;revision=n;value=JSON.parse(payload);return n;
  }};
 }
 return {open,checksum};
}
module.exports={...storeModule(require('./scene').validate),forValidator:storeModule};

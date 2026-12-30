// Offline asset build only; not bundled into iOS. Original R11 Canvas source.
import {chromium} from 'playwright';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {fileURLToPath} from 'node:url';
import {dirname,join} from 'node:path';
const here=dirname(fileURLToPath(import.meta.url));
const dest=join(here,'../../App/SystemMotionAssets');
const source=readFileSync(join(here,'christmas-r11.js'),'utf8');
const browser=await chromium.launch({headless:true,args:['--no-sandbox']});
try {
 const page=await browser.newPage();
 await page.setContent('<!doctype html><html><body></body></html>');
 await page.addScriptTag({content:source});
 mkdirSync(dest,{recursive:true});
 for(const [kind,id] of Object.entries({crystal:'frost-crystal-tree-v1',pine:'winter-evergreen-tree-v1',champagne:'champagne-pearl-tree-v1',ice:'full-light-tree-v1'})){
  const encoded=await page.evaluate(k=>Array.from({length:60},(_,i)=>window.bakeChristmas(k,i/60)),kind);
  const frames=encoded.map(s=>Buffer.from(s,'base64'));
  const header=Buffer.alloc(244);header.write('MSP1');
  frames.forEach((f,i)=>{if(f.length<24||f.length>512000||f.readUInt32BE(16)!==320||f.readUInt32BE(20)!==320||f[25]!==6)throw Error('Invalid PNG '+id+' '+i);header.writeUInt32BE(f.length,4+i*4);});
  const blob=Buffer.concat([header,...frames]);if(blob.length>8000000)throw Error('Asset exceeds pack budget');
  writeFileSync(join(dest,'motion-v1-'+id+'.msp'),blob);
  console.log(id,blob.length,createHash('sha256').update(blob).digest('hex'));
 }
} finally {await browser.close();}

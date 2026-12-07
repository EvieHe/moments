// Stage pinned, local-only model chunks for the WeChat upload package.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const root=path.resolve(__dirname,'..'),mp=path.join(root,'miniprogram'),model=fs.readFileSync(path.join(root,'.local-models/u2netp.onnx'));
if(crypto.createHash('sha256').update(model).digest('hex')!=='309c8469258dda742793dce0ebea8e6dd393174f89934733ecc8b14c76f4ddd8')throw Error('model SHA256 mismatch');
const size=1300000,appPath=path.join(mp,'app.json'),app=JSON.parse(fs.readFileSync(appPath,'utf8'));
if(model.length>size*4||model.length<=size*3)throw Error('unexpected model size');
app.subpackages=(app.subpackages||[]).filter(p=>!/^modelpart[0-3]$/.test(p.root));
for(let i=0;i<4;i++){
 const name='modelpart'+i,dir=path.join(mp,name);fs.mkdirSync(dir,{recursive:true});
 const data=model.subarray(i*size,(i+1)*size).toString('base64');
 fs.writeFileSync(path.join(dir,'weights.js'),'module.exports='+JSON.stringify(data)+';\n');
 fs.writeFileSync(path.join(dir,'index.js'),'Page({});\n');fs.writeFileSync(path.join(dir,'index.wxml'),'<view>Moments</view>');fs.writeFileSync(path.join(dir,'index.json'),'{}');
 if(fs.statSync(path.join(dir,'weights.js')).size>1800000)throw Error('subpackage too large');
 app.subpackages.push({root:name,name,pages:['index']});
}
const license=fs.readFileSync(path.join(root,'.local-models/U2NET-LICENSE.txt'),'utf8');if(!license.includes('Apache License')||!license.includes('Version 2.0'))throw Error('model license missing');fs.writeFileSync(path.join(mp,'modelpart0','LICENSE.txt'),license+'\nModel: U-2-Net (Qin et al., 2020), https://github.com/xuebinqin/U-2-Net; ONNX artifact distributed by rembg, https://github.com/danielgatis/rembg. Weights split for packaging only.\n');
fs.writeFileSync(appPath,JSON.stringify(app,null,2)+'\n');
console.log('Staged four verified offline model subpackages, bytes='+model.length);

const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto')
const assert=require('node:assert/strict')
const client=path.resolve(__dirname,'../client')
const app=require('../client/app.json'),ledger=require('../assets-lock.json')
const parts=app.subpackages.map(p=>p.root)
const totals={main:0}
const files=fs.readdirSync(client,{recursive:true,withFileTypes:true}).filter(v=>v.isFile())
for(const f of files){
 const name=path.join(f.parentPath,f.name)
 const k=path.relative(client,name).split(path.sep)[0],target=parts.includes(k)?k:'main'
 totals[target]=(totals[target]||0)+fs.statSync(name).size
 if(name.endsWith('.js'))new(require('node:vm').Script)(fs.readFileSync(name,'utf8'))
 if(name.endsWith('.json'))JSON.parse(fs.readFileSync(name))
 if(name.endsWith('.wxml'))assert.doesNotMatch(fs.readFileSync(name,'utf8'),/<web-view/i)
}
for(const [name,row] of Object.entries(ledger.files)){
 const b=fs.readFileSync(path.join(client,'..',name))
 assert.equal(crypto.createHash('sha256').update(b).digest('hex'),row.sha256,name)
}
for(const name of ['main',...parts])assert(totals[name]>0&&totals[name]<2*1024*1024,name+' raw size limit')
const ix=require('../client/core/asset-index')
for(const v of Object.values(require('../client/core/paths'))){
 assert(!v.endsWith('.webp'),v)
 const a=ix.lookup[v]
 if(!a)assert(fs.existsSync(path.join(client,v)),v)
 else{
  const bytes=Buffer.from(require('../client/partart'+a.part+'/bytes')[v],'base64')
  assert.equal(crypto.createHash('sha256').update(bytes).digest('hex').slice(0,16),a.digest,v)
 }
}
for(const v of Object.values(ix.thumbnails))assert(fs.existsSync(path.join(client,v)),v)
let page
global.Page=p=>page=p
require('../client/pages/studio')
const wxml=fs.readFileSync(path.join(client,'pages/studio.wxml'),'utf8')
for(const m of wxml.matchAll(/(?:bind|catch)\w+="(\w+)"/g))assert.equal(typeof page[m[1]],'function',m[1])
console.log('raw bytes, not DevTools output',totals)
console.log(files.length+' files, '+Object.keys(ledger.files).length+' asset digests checked')

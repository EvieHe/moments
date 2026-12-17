// Ephemeral encrypted handoff. No WeChat credentials in this process.
// The key identifier is public and only lives for the lifetime of the CI job.
const fs=require('node:fs'), path=require('node:path'), crypto=require('node:crypto')
const {gzipSync,gunzipSync}=require('node:zlib')
const root=path.resolve(__dirname,'..')
const ledger=require('../assets-lock.json')
const files=Object.keys(ledger.files).filter(n=>/^client\/(art\/|part(?:model|frost|art)\d\/)/.test(n)||n==='licenses.txt')
const sha=b=>crypto.createHash('sha256').update(b).digest('hex')
function check(n,b){
 if(n.includes('..')||path.isAbsolute(n)||b.length!==ledger.files[n].bytes||sha(b)!==ledger.files[n].sha256)throw Error('Incorrect internal resource: '+n)
}
const aad=Buffer.from('moments-wechat-dev-v1:'+sha(fs.readFileSync(path.join(root,'assets-lock.json'))))
const pub=k=>k.export({format:'der',type:'spki'}).toString('base64url')
function key(privateKey,s){
 const publicKey=crypto.createPublicKey({key:Buffer.from(s,'base64url'),format:'der',type:'spki'})
 return crypto.hkdfSync('sha256',crypto.diffieHellman({privateKey,publicKey}),Buffer.alloc(32),aad,32)
}
function init(dir){
 const pair=crypto.generateKeyPairSync('x25519')
 fs.writeFileSync(path.join(dir,'handoff.pem'),pair.privateKey.export({format:'pem',type:'pkcs8'}),{mode:0o600,flag:'wx'})
 console.log(pub(pair.publicKey))
}
function seal(recipient,dest){
 const pair=crypto.generateKeyPairSync('x25519')
 const nonce=crypto.randomBytes(12)
 const cipher=crypto.createCipheriv('aes-256-gcm',key(pair.privateKey,recipient),nonce)
 cipher.setAAD(aad)
 const raw=gzipSync(Buffer.concat(files.map(n=>{const b=fs.readFileSync(path.join(root,n));check(n,b);return b})))
 const body=Buffer.concat([cipher.update(raw),cipher.final()])
 const bundle=Buffer.concat([pair.publicKey.export({format:'der',type:'spki'}),nonce,cipher.getAuthTag(),body])
 fs.writeFileSync(dest,bundle,{mode:0o600})
 console.log(sha(bundle))
}
function open(dir,src){
 const f=path.join(dir,'handoff.pem')
 const bytes=fs.readFileSync(src)
 const priv=crypto.createPrivateKey(fs.readFileSync(f))
 fs.unlinkSync(f)
 const decipher=crypto.createDecipheriv('aes-256-gcm',key(priv,bytes.subarray(0,44).toString('base64url')),bytes.subarray(44,56))
 decipher.setAAD(aad);decipher.setAuthTag(bytes.subarray(56,72))
 const raw=gunzipSync(Buffer.concat([decipher.update(bytes.subarray(72)),decipher.final()]),{maxOutputLength:32*1024*1024})
 let pos=0
 for(const n of files){
  const b=raw.subarray(pos,pos+ledger.files[n].bytes);check(n,b)
  const dst=path.join(root,n);fs.mkdirSync(path.dirname(dst),{recursive:true});fs.writeFileSync(dst,b)
  pos+=b.length
 }
 if(pos!==raw.length)throw Error('Unexpected archive length')
 console.log('Verified internal files:',files.length)
}
const [mode,a,b]=process.argv.slice(2)
if(mode==='init')init(a)
else if(mode==='seal')seal(a,b)
else if(mode==='open')open(a,b)
else throw Error('Specify init, seal or open')

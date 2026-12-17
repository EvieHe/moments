const fs=require('node:fs/promises'),path=require('node:path')
function store(root,c){
 if(c.bucket){
  const COS=require('cos-nodejs-sdk-v5')
  const sdk=new COS({SecretId:c.secretId,SecretKey:c.secretKey,SecurityToken:c.sessionToken})
  const send=(method,id,opt={})=>new Promise((ok,no)=>{
   sdk[method]({Bucket:c.bucket,Region:c.region,Key:'derivatives/'+id+'.mp4',...opt},(err,res)=>err?no(err):ok(res))
  })
  return {put:(id,Body)=>send('putObject',id,{Body,ContentType:'video/mp4',CacheControl:'private,no-store',ACL:'private'}),
   get:async id=>(await send('getObject',id)).Body,
   remove:id=>send('deleteObject',id)}
 }
 const key=id=>path.join(root,id+'.mp4')
 return {put:(id,b)=>fs.writeFile(key(id),b,{flag:'wx',mode:0o600}),get:id=>fs.readFile(key(id)),remove:id=>fs.rm(key(id),{force:true})}
}
module.exports=store

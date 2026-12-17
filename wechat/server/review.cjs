// Private console only. No moderation override over HTTP. Do not redirect to shared logs.
const {config,create}=require('./main.cjs')
const fs=require('node:fs/promises')
const path=require('node:path')
;(async()=>{
 const [action,id,digest]=process.argv.slice(2),cfg=config(process.env)
 const app=await create(cfg)
 try{
  await app.sweep()
  if(action==='list'){
   const todo=await app.db.all("SELECT id,digest,template,created FROM works WHERE state='pending' ORDER BY created LIMIT 50")
   console.table(todo);return
  }
  const row=await app.db.one("SELECT * FROM works WHERE id=? AND state='pending'",id||'')
  if(!row)throw Error('Pending work not found')
  if(action==='inspect'){
   const file=path.join(cfg.root,'review-'+row.id+'.mp4')
   await fs.writeFile(file,await app.files.get(row.id),{mode:0o600})
   console.log('Private copy',file,'note',JSON.stringify(row.note),'template',row.template,'digest',row.digest)
   return
  }
  if(!['approve','reject'].includes(action)||row.digest!==digest)throw Error('Expected approve or reject with exact reviewed digest')
  const file=path.join(cfg.root,'review-'+row.id+'.mp4')
  const verified=require('node:crypto').createHash('sha256').update(await fs.readFile(file)).update(JSON.stringify([row.template,row.note])).digest('hex')
  if(verified!==digest)throw Error('Review digest changed')
  if(!await app.review(id,digest,action==='approve'))throw Error('Work changed')
  await fs.rm(file,{force:true})
  console.log(action,'recorded')
 }finally{await app.close()}
})().catch(e=>{console.error(e.message);process.exitCode=1})

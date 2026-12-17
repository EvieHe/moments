// One SQL dialect. SQLite for isolated local runs; PostgreSQL for managed deployments.
async function database(file,url){
 let db
 if(url){
  const {Pool}=require('pg'),pool=new Pool({connectionString:url,max:6,statement_timeout:10000})
  db={exec:q=>pool.query(q),all:async(q,...args)=>{
   let n=0;return (await pool.query(q.replace(/\?/g,()=>'$'+(++n)),args)).rows
  },close:()=>pool.end()}
 }else{
  const {DatabaseSync}=require('node:sqlite'),local=new DatabaseSync(file)
  local.exec('PRAGMA journal_mode=WAL;PRAGMA busy_timeout=5000')
  db={exec:q=>local.exec(q),all:(q,...args)=>local.prepare(q).all(...args),close:()=>local.close()}
 }
 db.one=async(...args)=>(await db.all(...args))[0]
 await db.exec(`CREATE TABLE IF NOT EXISTS works(
 id TEXT PRIMARY KEY, owner TEXT NOT NULL, idem TEXT NOT NULL, template INTEGER NOT NULL,
 note TEXT NOT NULL, state TEXT NOT NULL, source_hash TEXT NOT NULL, digest TEXT NOT NULL,
 created BIGINT NOT NULL, expires BIGINT NOT NULL, cleaned INTEGER DEFAULT 0,
 UNIQUE(owner,idem));
 CREATE INDEX IF NOT EXISTS owner_time ON works(owner,created);
 CREATE INDEX IF NOT EXISTS expiry ON works(cleaned,expires);`)
 return db
}
module.exports=database

// Run: node test-v4.mjs
import assert from 'node:assert/strict';
function v4Engine(seed=[]){
 const s={route:"home",stack:[],session:null,pages:[],library:[...seed],next:0,error:false};
 const clone=x=>JSON.parse(JSON.stringify(x));
 function start(origin,route,opts={}){s.stack=[];s.route=route;s.session={origin,month:12,day:16,book:"日记本",target:null,media:[],marks:{},template:null,tab:"template",source:"photo",kind:"layout",category:"all",purpose:"style",...clone(opts)};return s.session}
 function push(route){s.stack.push(s.route);s.route=route}
 function back(){if(s.stack.length)s.route=s.stack.pop();else cancel()}
 function cancel(){s.route="home";s.stack=[];s.session=null}
 function toggle(id){let a=s.session.media,i=a.indexOf(id);if(i<0)a.push(id);else a.splice(i,1)}
 function commit(kind,capacity=Infinity){
  const q=s.session;if(!q||q.committed||s.error)return null;
  const all=[...q.media],item={kind,book:q.book,month:q.month,day:q.day,marks:clone(q.marks),media:all.slice(0,capacity),overflow:all.slice(capacity)};
  let page=q.target&&s.pages.find(p=>p.id===q.target&&p.book===q.book);
  if(q.target&&!page)return null;
  q.committed=true;
  if(page){page.additions.push(item)}else{page={...item,id:++s.next,additions:[]};s.pages.push(page)}
  s.active=page;s.route="result";s.stack=[];return page
 }
 function collect(ids){for(const id of ids)if(!s.library.includes(id))s.library.push(id)}
 return {s,start,push,back,cancel,toggle,commit,collect}
}
const e=v4Engine(['a']);e.start('global','picker');e.toggle('p');e.toggle('a');e.push('style');e.back();assert.deepEqual(e.s.session.media,['p','a']);e.cancel();assert.equal(e.s.pages.length,0);e.start('global','style',{media:['p','a']});e.s.error=true;assert.equal(e.commit('typed',1),null);e.s.error=false;const p=e.commit('typed',1);assert.deepEqual(p.media,['p']);assert.deepEqual(p.overflow,['a']);assert.equal(e.commit('typed',1),null);e.start('book','style',{book:p.book,target:p.id,media:['b']});assert.equal(e.commit('free').id,p.id);assert.equal(e.s.pages.length,1);assert.equal(p.additions.length,1);e.start('month','calstyle',{marks:{2:'a',16:'b'}});assert.deepEqual(e.commit('quiet').marks,{2:'a',16:'b'});console.log('V4 engine checks passed');

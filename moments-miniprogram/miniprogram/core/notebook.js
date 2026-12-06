const {validate:validateScene}=require('./scene');
const clone=x=>JSON.parse(JSON.stringify(x));
const own=(o,k)=>Object.prototype.hasOwnProperty.call(o,k);
const id=()=>Date.now().toString(36)+'_'+Math.random().toString(36).slice(2,12);
function dateKey(d=new Date()){return [d.getFullYear(),String(d.getMonth()+1).padStart(2,'0'),String(d.getDate()).padStart(2,'0')].join('-');}
function validDate(k){if(!/^\d{4}-\d{2}-\d{2}$/.test(k))return false;const [y,m,d]=k.split('-').map(Number);return dateKey(new Date(y,m-1,d,12))===k;}
function empty(){return {schema:1,books:[],pages:{},stickers:[]};}
function emptyScene(){return {width:360,height:480,layers:[]};}
function validate(v){
 if(!v||v.schema!==1)throw Error('unsupported notebook schema');
 if(!Array.isArray(v.books)||!v.pages||Array.isArray(v.pages)||typeof v.pages!=='object'||!Array.isArray(v.stickers))throw Error('invalid notebook');
 const seen=new Set();
 for(const book of v.books){if(!book||!/^b_[a-z0-9_]+$/.test(book.id)||seen.has(book.id)||typeof book.name!=='string'||!book.name.trim()||book.name.length>60||!Array.isArray(book.pages))throw Error('invalid book');seen.add(book.id);for(const key of book.pages){if(!/^p_[a-z0-9_]+$/.test(key)||seen.has(key)||!own(v.pages,key)||v.pages[key].bookId!==book.id)throw Error('invalid book page');seen.add(key);}}
 for(const [key,p] of Object.entries(v.pages)){if(!p||p.id!==key||!validDate(p.date)||!(p.bookId===null?key===p.date:/^p_[a-z0-9_]+$/.test(key)&&v.books.some(b=>b.id===p.bookId&&b.pages.includes(key)))||typeof p.updatedAt!=='number'||!Number.isFinite(p.updatedAt))throw Error('invalid page');validateScene(p.scene);}
 const stickers=new Set();
 for(const s of v.stickers){if(!s||!/^s_[a-z0-9_]+$/.test(s.id)||stickers.has(s.id)||!/^m_[a-z0-9_-]{1,100}$/.test(s.asset)||!/^m_[a-z0-9_-]{1,100}$/.test(s.sourceAsset)||!Number.isFinite(s.width)||!Number.isFinite(s.height)||s.width<=0||s.height<=0||typeof s.name!=='string')throw Error('invalid sticker');stickers.add(s.id);}
 return v;
}
function references(v){return Object.values(v.pages).flatMap(p=>p.scene.layers).concat(v.stickers.map(s=>({kind:'sticker',asset:s.asset,sourceAsset:s.sourceAsset})));}
function page(v,key){if(own(v.pages,key))return clone(v.pages[key]);if(!validDate(key))throw Error('page not found');return {id:key,bookId:null,date:key,scene:emptyScene(),updatedAt:0};}
function savePage(v,key,scene,now=Date.now()){validateScene(scene);const next=clone(v),p=page(next,key);if(!p.bookId&&!scene.layers.length&&!own(next.pages,key))return next;p.scene=clone(scene);p.updatedAt=now;next.pages[key]=p;return validate(next);}
function createBook(v,name,makeId=id){const next=clone(v),book={id:'b_'+makeId(),name:name.trim(),pages:[]};next.books.push(book);return {value:validate(next),book};}
function createPage(v,bookId,makeId=id,date=dateKey()){const next=clone(v),book=next.books.find(b=>b.id===bookId);if(!book)throw Error('book not found');const key='p_'+makeId();if(own(next.pages,key))throw Error('duplicate page id');next.pages[key]={id:key,bookId,date,scene:emptyScene(),updatedAt:Date.now()};book.pages.push(key);return {value:validate(next),key};}
function addSticker(v,sticker,makeId=id){const next=clone(v),existing=next.stickers.find(s=>s.asset===sticker.asset&&s.sourceAsset===sticker.sourceAsset);if(existing)return {value:next,sticker:existing};const s={...sticker,id:'s_'+makeId(),name:sticker.name||''};next.stickers.unshift(s);return {value:validate(next),sticker:s};}
function monthGrid(y,m,v,today=dateKey()){const start=new Date(y,m-1,1,12),first=new Date(y,m-1,1-(start.getDay()+6)%7,12);return Array.from({length:42},(_,i)=>{const d=new Date(first.getFullYear(),first.getMonth(),first.getDate()+i,12),key=dateKey(d),p=v.pages[key],layer=p&&p.scene.layers.find(l=>l.kind==='sticker')||p&&p.scene.layers.find(l=>l.kind==='photo');return {key,day:d.getDate(),current:d.getMonth()===m-1,today:key===today,record:!!(p&&p.scene.layers.length),asset:layer?layer.asset:''};});}
module.exports={clone,id,dateKey,validDate,empty,emptyScene,validate,references,page,savePage,createBook,createPage,addSticker,monthGrid};
const N=require('../../core/notebook');
const {openRepository}=require('../../core/repository');
Page({
 data:{weekdays:['一','二','三','四','五','六','日'],tab:'journal',year:0,month:0,days:[],books:[],stickers:[],diaryCount:0,bookInput:false,name:'',error:''},
 onLoad(){const d=new Date();this.setData({year:d.getFullYear(),month:d.getMonth()+1});},
 onShow(){this.reload();},
 reload(){try{this.repo=openRepository(wx);this.value=this.repo.get();this.refresh();this.setData({error:this.repo.recovered?'已恢复上一代本地记录':''});}catch(e){this.repo=null;this.setData({error:'本地记录暂时无法读取，原数据未清除。'});}},
 refresh(){const v=this.value;const url=id=>id?this.repo.assetPath(id):'';const days=N.monthGrid(this.data.year,this.data.month,v).map(d=>({...d,src:url(d.asset)}));const books=v.books.map(b=>{const media=b.pages.flatMap(k=>v.pages[k].scene.layers).filter(l=>l.kind==='sticker'||l.kind==='photo').slice(0,3).map(l=>({id:l.id,src:url(l.asset)}));return {...b,count:b.pages.length,media};});const stickers=v.stickers.map(s=>({...s,src:url(s.asset)}));this.setData({days,books,stickers,diaryCount:Object.values(v.pages).filter(p=>p.bookId===null&&p.scene.layers.length).length});},
 changeMonth(e){const d=new Date(this.data.year,this.data.month-1+Number(e.currentTarget.dataset.step),1);this.setData({year:d.getFullYear(),month:d.getMonth()+1});if(this.repo)this.refresh();},
 tab(e){this.setData({tab:e.currentTarget.dataset.tab});},
 openDay(e){this.open(e.currentTarget.dataset.key);},
 today(){this.open(N.dateKey());},
 open(key){if(this.repo)wx.navigateTo({url:'/pages/editor/index?key='+encodeURIComponent(key)});},
 openBook(e){if(this.repo)wx.navigateTo({url:'/pages/book/index?id='+encodeURIComponent(e.currentTarget.dataset.id)});},
 diary(){if(this.repo)wx.navigateTo({url:'/pages/book/index?id=diary'});},
 showCreate(){if(this.repo)this.setData({bookInput:true,name:''});},
 cancelCreate(){this.setData({bookInput:false,name:''});},
 inputName(e){this.setData({name:e.detail.value});},
 create(){if(!this.repo||!this.data.name.trim())return;try{const result=N.createBook(this.repo.get(),this.data.name);const p=N.createPage(result.value,result.book.id);this.repo.commit(p.value);this.setData({bookInput:false,name:''});this.open(p.key);}catch(e){this.setData({error:'手帐本未确认保存，请重新进入。'});this.repo=null;}},
 sticker(e){const s=this.value.stickers.find(x=>x.id===e.currentTarget.dataset.id);if(!s)return;wx.previewImage({urls:[this.repo.assetPath(s.asset)]});},
 onShareAppMessage(){return {title:'Moments',path:'/pages/home/index'};}
});
"""Create standalone wx probe from lab-out. No app ID, server, analytics or media uploads."""
from pathlib import Path
import shutil,json
from PIL import Image,ImageOps
p=Path('device-lab')
p.mkdir(exist_ok=True)
shutil.copyfile(Path(__file__).with_name('picker.js'),p/'picker.js')
(p/'app.json').write_text(json.dumps(dict(pages=['lab'],window={'navigationBarTitleText':'Moments Lab'})))
(p/'app.js').write_text('App({})')
(p/'project.config.json').write_text(json.dumps(dict(projectname='moments-lab',compileType='miniprogram',setting=dict(es6=True))))
d=Image.open('lab-out/control.gif')
sheet=Image.new('RGBA',(1280,768))
assert d.n_frames==60
for i in range(60):
 d.seek(i)
 sheet.paste(d.convert('RGBA').resize((128,128)),(128*(i%10),128*(i//10)))
sheet.save(p/'sheet.png')
ImageOps.fit(Image.open('lab-out/cat.png').convert('RGB'),(144,144)).save(p/'tile.jpg',quality=90)
(p/'lab.wxml').write_text('''<view>共享图集 · 30 格 · 720×960</view>
<canvas type="2d" id="view" style="width:300px;height:400px"/>
<view><button size="mini" wx:for="{{levels}}" wx:key="*this" data-count="{{item}}" bindtap="bench">动 {{item}}</button></view>
<view>仅限测试素材 · 不上传 · 单次选一个</view>
<button wx:for="{{modes}}" wx:key="*this" size="mini" data-mode="{{item}}" bindtap="pick">{{item}}</button>
<text selectable="true">{{report}}</text>''')
(p/'lab.js').write_text("""const probe=require('./picker')
Page({
 data:{levels:[1,3,12,30],modes:['image','mix','video'],report:'加载中'},
 onReady(){
  this.epoch=0
  wx.createSelectorQuery().in(this).select('#view').fields({node:true}).exec(r=>{
   if(!r[0]||!r[0].node)return this.setData({report:'无 Canvas 节点'})
   const c=r[0].node
   c.width=720;c.height=960
   const image=src=>new Promise((resolve,reject)=>{
    const i=c.createImage();i.onload=()=>resolve(i);i.onerror=reject;i.src=src
   })
   Promise.all([image('/tile.jpg'),image('/sheet.png')]).then(([tile,sheet])=>{
    if(this.dead)return
    this.c=c;this.ctx=c.getContext('2d');this.tile=tile;this.sheet=sheet
    this.paint(0,0);this.setData({report:'选并发数运行两个周期。切后台会中止。'})
   }).catch(()=>this.setData({report:'图集或 Canvas 初始化失败'}))
  })
 },
 onHide(){this.epoch++;if(this.c)this.setData({report:'已中断，请重新运行'})},
 onUnload(){this.dead=true;this.epoch++},
 pick(e){if(!this.c)return;this.epoch++;const id=this.request=(this.request||0)+1
   probe(e.currentTarget.dataset.mode,r=>{if(!this.dead&&id===this.request)this.setData({report:JSON.stringify(r)})})},
 paint(active,t){
  const x=this.ctx
  x.fillStyle='#1c1d22';x.fillRect(0,0,720,960)
  for(let j=0;j<30;j++){
   const a=(j%5)*144,b=Math.floor(j/5)*160+8
   x.drawImage(this.tile,a,b,144,144)
   if(j<active){
    const f=(Math.floor(t%5200*60/5200)+j*7)%60
    x.drawImage(this.sheet,(f%10)*128,Math.floor(f/10)*128,128,128,a,b,144,144)
   }
  }
 },
 bench(e){
  if(!this.c)return
  this.request=(this.request||0)+1
  const token=++this.epoch,n=Number(e.currentTarget.dataset.count),start=Date.now(),gaps=[]
  let last=null
  this.setData({report:'采样中'})
  const tick=()=>{
   if(this.dead||token!==this.epoch)return
   const now=Date.now(),t=now-start
   if(last!==null)gaps.push(now-last)
   this.paint(n,t);last=now
   if(t<10400)return this.c.requestAnimationFrame(tick)
   gaps.sort((a,b)=>a-b)
   const q=p=>gaps[Math.ceil(gaps.length*p)-1]
   this.setData({report:JSON.stringify({active:n,intervals:gaps.length,p50ms:q(.5),p95ms:q(.95),over50:gaps.filter(x=>x>50).length,elapsed:t})})
  }
  this.c.requestAnimationFrame(tick)
 }
})""")
print(sum(f.stat().st_size for f in p.iterdir() if f.is_file()))

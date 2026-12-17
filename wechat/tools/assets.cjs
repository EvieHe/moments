// Private build inputs: approved V3.3 file and iOS MSP. Never execute the HTML.
const fs=require('node:fs'),crypto=require('node:crypto'),sharp=require('sharp')
const {GlobalFonts,createCanvas,loadImage,Path2D}=require('@napi-rs/canvas')
const source=fs.readFileSync(process.argv[2],'utf8')
const start=source.indexOf('const D=')+8
const D=JSON.parse(source.slice(start,source.indexOf(';\nconst pristineMain',start)))
const raw=s=>Buffer.from(s.split(',')[1],'base64')
const sha=b=>crypto.createHash('sha256').update(b).digest('hex')
const ledger={design:'123c2de',source:sha(source),rights:'Internal review only. Not cleared for redistribution.',files:{}}
function write(file,b){
 fs.mkdirSync(require('path').dirname(file),{recursive:true});fs.writeFileSync(file,b)
 ledger.files[file]={sha256:sha(b),bytes:Buffer.byteLength(b)}
}
const emit=(file,obj)=>write('client/'+file+'.js','module.exports='+JSON.stringify(obj)+'\n')
emit('core/styles',D.styles)
const {templates,fresh}=require('../client/core/geometry')
const draw=require('../client/render/draw')
const images={},metrics={},labels={},paths={}
const image=k=>images[k]
function art(k,b,ext='webp'){
 paths[k]='/art/'+k+'.'+ext
 write('client'+paths[k],b)
}
const packs=[]
function pack(name,items) {
 const root='part'+name
 packs.push({root,pages:['entry']})
 write('client/'+root+'/entry.js','Page({})')
 write('client/'+root+'/entry.wxml','<view/>')
 emit(root+'/bytes',items)
}
async function main(){
 for(const [k,u] of Object.entries(D.fonts))GlobalFonts.register(raw(u),k)
 for(const [k,s] of Object.entries(D.media))images[k]=await loadImage(await sharp(raw(s)).png().toBuffer()).catch(e=>{throw Error(k+e.message)})
 const backdrop=require('./base.cjs')(D,image)
 for(const t of templates){
  if(t.id!==6){
   images['base'+t.id]=backdrop(t.id)
   await photo('base'+t.id,images['base'+t.id].toBuffer('image/png'),t.id>=8?960:640,76)
  }
  await photo('wall'+t.id,await sharp(raw(D.media[t.bg])).resize(128,228).blur(4).jpeg().toBuffer(),128,78)
  draw(createCanvas(360,640),{id:t.id,p:t.keys.map(fresh)},{glyphs:{},image,sticker:()=>false,sample:k=>({image:image(k)})},0,true,-1,false,labels)
 }
 async function photo(k,b,w,q){
  const pipeline=sharp(b).resize({width:w,withoutEnlargement:true})
  // Native Canvas and image components share portable JPEG / PNG inputs.
  if((await pipeline.metadata()).hasAlpha&&!(await pipeline.stats()).isOpaque)
   return art(k,await pipeline.png({palette:true,effort:6}).toBuffer(),'png')
  art(k,await pipeline.jpeg({quality:90}).toBuffer(),'jpg')
 }
 const keys=new Set(templates.flatMap(t=>t.keys).concat('hand',D.styles.flatMap(t=>t.nodes.map(n=>n.asset).filter(Boolean)),Array.from({length:11},(_,i)=>'c'+(i+1))))
 for(const k of keys){
   const b=raw(D.media[k])
   const w=k.startsWith('art-')||k.includes('-')&&/^(mat|elem)/.test(k)?700:['c2','x48','x35','x2'].includes(k)?520:/^m\d/.test(k)?180:230
   await photo(k,b,w,74)
 }
 const page=createCanvas(2048,2048),c=page.getContext('2d')
 let u=0,v=0,line=0
 for(const [key,{t,font,col,space}] of Object.entries(labels)){
  const f=font.replace(/^[\d.]+/,m=>String(+m*2)).replace(/"Bradley Hand",|"Chalkboard SE", |Noteworthy,|"Avenir Next",/g,'').replace(/"Hiragino Sans","Noto Sans CJK JP"/,'"Noto Sans CJK SC"').replace(/"Hiragino Mincho ProN","Noto Serif CJK JP"/,'"Noto Serif CJK SC"')
  c.font=f;c.fillStyle=col;c.textAlign='center';c.textBaseline='middle';c.letterSpacing=space*2+'px'
  const w=Math.ceil(c.measureText(t).width+parseFloat(f)*.7)+10,h=Math.ceil(parseFloat(f)*1.65)+10
  if(u+w>2048){v+=line;u=0;line=0}
  if(v+h>2048)throw Error('font atlas overflow')
  metrics[key]=[u,v,w,h]
  c.fillText(t,u+w/2,v+h/2);line=Math.max(line,h);u+=w
 }
 emit('core/glyphs',metrics)
 art('glyphs',await sharp(page.toBuffer('image/png')).extract({left:0,top:0,width:2048,height:v+line}).png({palette:true,effort:7}).toBuffer(),'png')
 const logo=createCanvas(415,150),l=logo.getContext('2d');l.fillStyle='#fffdf7';l.font='118px Italic';l.letterSpacing='-5px';l.fillText('Moments',8,112,399)
 art('brand',logo.toBuffer('image/png'),'png')
 for(const [k,path] of Object.entries(require('./icons.json'))){
  let a=createCanvas(72,72),x=a.getContext('2d');x.scale(3,3);x.lineWidth=1.55;x.lineCap='round';x.lineJoin='round';x.strokeStyle=['sticker','photo'].includes(k)?'#302b26':'#fffdf7';x.stroke(new Path2D(path));art('i'+k,a.toBuffer('image/png'),'png')
 }
 emit('core/paths',paths)
 const model=Buffer.from(D.seg[2],'base64')
 ledger.model={name:'U2NetP',digest:sha(model),bytes:model.length}
 for(let i=0;i<4;i++)pack('model'+i,D.seg[2].slice(i*1550000,(i+1)*1550000))
 const m=fs.readFileSync(process.argv[3])
 if(crypto.createHash('sha1').update('blob '+m.length+'\0').update(m).digest('hex')!=='44746ced93d55248cd525a36b96b2878e36b847d')throw Error('Unexpected MSP')
 ledger.frost={digest:sha(m),frames:60,cycle:5200}
 let p=244
 for(let g=0;g<4;g++){
   const frames=[]
   for(let i=0;i<15;i++){
     const end=p+m.readUInt32BE(4+4*(g*15+i))
     frames.push({input:m.subarray(p,end),left:i%5*320,top:Math.floor(i/5)*320});p=end
   }
   const out=await sharp({create:{width:1600,height:960,channels:4,background:'#0000'}}).composite(frames).png().toBuffer()
   pack('frost'+g,out.toString('base64'))
 }
 if(p!==m.length)throw Error('MSP length')
 const frost=await sharp(m.subarray(244+Array.from({length:36},(_,i)=>m.readUInt32BE(4+4*i)).reduce((a,b)=>a+b,0))).resize(256).png().toBuffer()
 art('frost',frost,'png')
 art('sampleGif',raw(D.media.cat),'gif')
 emit('core/paths',paths)
 // Keep the initial cover, wallpapers, thumbnails and chrome in the main package.
 const initial=new Set(['base0','glyphs','frost','cat','sampleGif','brand',...templates[0].keys,...D.styles[0].nodes.map(n=>n.asset)])
 const samples=new Set(templates.flatMap(t=>t.keys).concat(Array.from({length:11},(_,i)=>'c'+(i+1))))
 const lookup={},thumbnails={}
 let part=0,items={},size=0
 for(const [k,src] of Object.entries(paths)){
   if(initial.has(k)||k.startsWith('wall')||/^i[a-z]+$/.test(k))continue
   const name='client'+src,b=fs.readFileSync(name)
   if(b.length<4000)continue
   const encoded=b.toString('base64')
   if(size+encoded.length>1450000&&size){pack('art'+part,items);part++;items={};size=0}
   if(encoded.length>1450000)throw Error('One artwork exceeds package budget: '+k)
   items[src]=encoded;size+=encoded.length
   lookup[src]={part,digest:sha(b).slice(0,16)}
   if(samples.has(k)){
    const img=sharp(b).resize(128,128,{fit:'inside',withoutEnlargement:true})
    const png=src.endsWith('.png')
    const thumb=await (png?img.png({palette:true,effort:3}):img.jpeg({quality:83})).toBuffer()
    thumbnails[k]='/art/thumb-'+k+(png?'.png':'.jpg')
    write('client'+thumbnails[k],thumb)
   }
   fs.unlinkSync(name);delete ledger.files[name]
 }
 if(size){pack('art'+part,items);part++}
 emit('core/asset-index',{lookup,thumbnails})
 write('client/core/asset-parts.js','module.exports=['+Array.from({length:part},(_,i)=>"(ok,fail)=>require('../partart"+i+"/bytes.js',ok,fail)").join(',')+']\n')
 const routes=require('../client/core/routes')
 const data={pages:[routes.main,...routes.legacy],window:{navigationStyle:'custom',navigationBarTextStyle:'white',backgroundColor:'#28231d'},subpackages:packs,style:'v2',lazyCodeLoading:'requiredComponents',__usePrivacyCheck__:true}
 write('client/app.json',JSON.stringify(data,null,2))
 write('licenses.txt',D.licenses)
 fs.writeFileSync('assets-lock.json',JSON.stringify(ledger,null,2))
}
main().catch(e=>{console.error(e.message.slice(0,250));process.exitCode=1})

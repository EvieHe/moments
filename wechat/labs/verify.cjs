// Node @napi-rs/canvas 0.1.100. Execute only the generated lab's drawing function.
const {createCanvas,loadImage,GlobalFonts}=require('@napi-rs/canvas')
const fs=require('node:fs'),assert=require('node:assert/strict'),crypto=require('node:crypto')
const html=fs.readFileSync('lab-out/Moments-Lab.html','utf8')
const script=html.split('<script>')[1].split('</script>')[0]
new Function(script)
const [designs,src,font,sequence]=JSON.parse(script.split('sequence]=')[1].split(';\nconst view')[0])
const body=script.slice(script.indexOf('function paint'),script.indexOf('function update'))
GlobalFonts.register(Buffer.from(font.split(',')[1],'base64'),'Demo')
async function run(){
 const images={},view=createCanvas(1200,1600),ctx=view.getContext('2d')
 for(const [k,s] of Object.entries({...src,...sequence}))images[k]=await loadImage(Buffer.from(s.split(',')[1],'base64'))
 const draw=new Function('ctx','images','designs','which','t',body+';paint(t)')
 const hashes=[]
 for(let i=0;i<3;i++){
   for(const t of [0,3120,5200]){
    draw(ctx,images,designs,i,t)
    const png=view.toBuffer('image/png')
    if(t===3120)fs.writeFileSync('lab-out/canvas'+i+'.png',png)
    hashes.push(crypto.createHash('sha256').update(png).digest('hex'))
   }
   assert.notEqual(hashes.at(-3),hashes.at(-2))
 }
 assert.equal(hashes.at(-3),hashes.at(-1))
 console.log(hashes)
 return hashes
}
;(async()=>assert.deepEqual(await run(),await run()))()

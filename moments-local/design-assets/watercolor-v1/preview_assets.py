from PIL import Image,ImageDraw,ImageFont
from pathlib import Path
p=Path(__file__).resolve().parent; files=sorted((p/'illustrations').glob('*.png')); w,h=250,215
for bg, name in [('#FAF7F2','preview-ivory.png'),('#DFE7F0','preview-mist-blue.png'),('#363A40','preview-dark-check.png')]:
 sheet=Image.new('RGB',(w*6,h*4),bg); d=ImageDraw.Draw(sheet);font=ImageFont.load_default()
 for i,f in enumerate(files):
  im=Image.open(f);im.thumbnail((w-25,h-35));x=(i%6)*w+(w-im.width)//2;y=(i//6)*h+(h-25-im.height)//2;sheet.paste(im,(x,y),im);d.text(((i%6)*w+8,(i//6)*h+h-21),f.stem,fill='#333333' if name!='preview-dark-check.png' else '#EEEEEE',font=font)
 sheet.save(p/name)

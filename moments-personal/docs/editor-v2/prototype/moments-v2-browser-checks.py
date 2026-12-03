from playwright.sync_api import sync_playwright, expect
from PIL import Image
from pathlib import Path
import os, tempfile
PROTOTYPE = Path(os.environ.get("MOMENTS_PROTOTYPE", str(Path(__file__).with_name("index.html"))))
temp = tempfile.TemporaryDirectory()
photo_paths = [str(Path(temp.name)/f'photo-{i}.jpg') for i in range(2)]
for i, path in enumerate(photo_paths):
 Image.new('RGB',(320+i*20,240),(140+i*30,170,120)).save(path)
with sync_playwright() as p:
 b=p.chromium.launch(executable_path=os.environ.get('MOMENTS_CHROMIUM') or None,args=['--no-sandbox'])
 pg=b.new_page(viewport={'width':390,'height':844}); errors=[]; pg.on('pageerror',lambda e:errors.append(str(e)))
 html=PROTOTYPE.read_text()
 pg.evaluate("""()=>{let data={};Object.defineProperty(window,'localStorage',{configurable:true,value:{getItem:k=>data[k]??null,setItem:(k,v)=>data[k]=v,clear:()=>data={}}})}""")
 pg.set_content(html)
 expect(pg.get_by_role('button',name='Write today')).to_be_visible();pg.get_by_role('button',name='Write today').click()
 expect(pg.get_by_role('button',name='Photos',exact=True)).to_be_visible();pg.get_by_role('button',name='Text',exact=True).click();pg.get_by_role('textbox',name='Text content').fill('Test memory');pg.get_by_role('button',name='Save text').click();expect(pg.locator('.object.text')).to_have_text('Test memory');print('PASS quick note')
 pg.keyboard.press('Escape');pg.get_by_role('button',name='Stickers',exact=True).click();expect(pg.locator('#sheet .asset')).to_have_count(3);pg.get_by_role('button',name='Sticker Coffee').click();expect(pg.locator('.object.sticker')).to_have_count(1);expect(pg.get_by_role('button',name='Style',exact=True)).to_be_visible();print('PASS collection tap and select')
 pg.get_by_role('button',name='Style',exact=True).click();pg.get_by_role('button',name='Cream',exact=True).click();pg.get_by_role('slider',name='Size',exact=True).fill('190');pg.get_by_role('button',name='Apply').click();assert pg.evaluate('obj().edge')=='cream';assert pg.evaluate('obj().w')==190;print('PASS sticker style and size')
 pg.get_by_role('button',name='Style',exact=True).click();pg.get_by_role('button',name='Ink',exact=True).click();pg.get_by_role('button',name='Cancel').click();assert pg.evaluate('obj().edge')=='cream';print('PASS cancel style')
 pg.get_by_role('button',name='Duplicate').click();expect(pg.locator('.object.sticker')).to_have_count(2);pg.get_by_role('button',name='Arrange').click();pg.get_by_role('button',name='Send to back').click();assert pg.evaluate('page().objects[0].kind')=='sticker';pg.get_by_role('button',name='Delete',exact=True).click();expect(pg.locator('.object.sticker')).to_have_count(1);pg.get_by_role('button',name='Undo').click();expect(pg.locator('.object.sticker')).to_have_count(2);pg.get_by_role('button',name='Redo').click();expect(pg.locator('.object.sticker')).to_have_count(1);print('PASS duplicate arrange delete undo redo')
 pg.keyboard.press('Escape');pg.locator('#file').set_input_files(photo_paths[0]);expect(pg.get_by_role('button',name='Keep photo')).to_be_visible();pg.get_by_role('button',name='Keep photo').click();expect(pg.locator('.object.photo')).to_have_count(1);pg.get_by_role('button',name='Style',exact=True).click();pg.get_by_role('button',name='Rounded',exact=True).click();pg.get_by_role('button',name='Apply').click();assert pg.evaluate('obj().frame')=='rounded';print('PASS photo import preview keep style')
 pg.keyboard.press('Escape');pg.locator('#file').set_input_files([photo_paths[0],photo_paths[1]]);expect(pg.locator('.object.photo')).to_have_count(3);print('PASS multi photo import')
 pg.get_by_role('button',name='Paper',exact=True).click();pg.get_by_role('button',name='Rough',exact=True).click();expect(pg.locator('#paper')).to_have_class('paper rough');pg.get_by_role('button',name='Done',exact=True).click();expect(pg.get_by_role('button',name='Edit',exact=True)).to_be_visible();assert pg.locator('#footer').is_hidden();print('PASS paper and read mode')
 saved=pg.evaluate("localStorage.getItem('moments-v2')"); pg.close();pg=b.new_page(viewport={'width':390,'height':844});pg.on('pageerror',lambda e:errors.append(str(e)));pg.evaluate("data=>{let store={'moments-v2':data};Object.defineProperty(window,'localStorage',{value:{getItem:k=>store[k]??null,setItem:(k,v)=>store[k]=v}})}",saved);pg.set_content(html);pg.get_by_role('button',name='Journals',exact=True).click();pg.get_by_role('button',name='Open '+pg.evaluate('today')).click();expect(pg.locator('.object.photo')).to_have_count(3);expect(pg.locator('.object.sticker')).to_have_count(1);expect(pg.locator('.object.text')).to_have_text('Test memory');print('PASS serialized-state rehydration through journal cover')
 pg.get_by_role('button',name='Back').click();pg.get_by_role('button',name='Time',exact=True).click();pg.get_by_role('button',name='Timeline').click();pg.get_by_role('button',name='Open '+pg.evaluate('today')).click();expect(pg.locator('.object.text')).to_have_text('Test memory');print('PASS timeline same record')
 pg.get_by_role('button',name='Back').click();pg.get_by_role('button',name='Stickers',exact=True).click();pg.get_by_role('button',name='Sticker Coffee').click();pg.on('dialog',lambda d:d.accept());pg.get_by_role('button',name='Remove from collection').click();expect(pg.locator('.asset')).to_have_count(2);pg.get_by_role('button',name='Write today').click();expect(pg.locator('.object.sticker')).to_have_count(1);print('PASS remove library preserves placement')
 assert not errors,errors
 for w in (320,375,390,430):
  pg.set_viewport_size({'width':w,'height':844});assert pg.evaluate('document.documentElement.scrollWidth<=innerWidth'),w
 print('PASS no horizontal document overflow at 4 widths')
 b.close()

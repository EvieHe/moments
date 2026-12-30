#!/usr/bin/env python3
"""Offline winter asset prep. No App/CI network access or implicit approval."""
import argparse, base64, hashlib, json, re, shutil, urllib.request
from pathlib import Path
from PIL import Image, ImageEnhance, ImageOps

# The approved V4 A composition, actual slot ratio, saturation, contrast, brightness.
PHOTOS = {
    4544732:(.75,.72,1,1),4544733:(.75,.72,1,1),35412876:(.75/.547,.78,1,1),
    34918973:(.75/.3333,.35,.97,1),37311125:(.75/.3334,.30,.96,1),
    32850353:(.75*.46/.26,0,1.02,1),30925512:(.75*.46/.265,.25,1.02,1),
    30536462:(.75*.47/.27,0,.98,1),34110996:(.75,0,1,.82),
    31180711:(.75/.574,.72,.94,1),
}
STICKERS = {'full-moon':'ds2-ins-winter-full-moon','crescent':'ds2-ins-winter-crescent','silver-heart':'ds2-ins-winter-silver-heart'}
MOON_SOURCES = {'full-moon':27567356,'crescent':20376392}

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def dump(path, value):
    path.write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')

def photo_path(folder, id, download):
    matches=[p for p in folder.iterdir() if p.is_file() and re.search(r'(?<!\d)'+str(id)+r'(?!\d)',p.stem) and p.suffix.lower() in ('.jpg','.jpeg','.png','.webp')]
    if len(matches)==1: return matches[0]
    if len(matches)>1: raise ValueError(f'ambiguous original {id}')
    if not download: raise FileNotFoundError(f'Pexels {id}')
    target=folder/f'pexels-{id}.jpg'
    url=f'https://images.pexels.com/photos/{id}/pexels-photo-{id}.jpeg?auto=compress&cs=tinysrgb&w=1800'
    with urllib.request.urlopen(urllib.request.Request(url,headers={'User-Agent':'Moments asset preparation'}),timeout=30) as response:
        data=response.read(25_000_001)
    if len(data)>25_000_000: raise ValueError(f'oversized image {id}')
    target.write_bytes(data);return target

def prepare(args):
    ledger=json.loads(args.ledger.read_text()); sources=ledger['sources']; args.stage.mkdir(parents=True,exist_ok=True)
    rows=[]; errors=[]
    for id,(ratio,sat,contrast,brightness) in PHOTOS.items():
        try:
            original=photo_path(args.input,id,args.download); meta=sources[str(id)]
            with Image.open(original) as img: image=ImageOps.exif_transpose(img).convert('RGB')
            if min(image.size)<480: raise ValueError('source too small')
            source_ratio=image.width/image.height; expected=meta['width']/meta['height']
            if abs(source_ratio/expected-1)>.03: raise ValueError('source ratio differs from ledger')
            size=(900,round(900/ratio)) if ratio>=1 else (round(1200*ratio),1200)
            image=ImageOps.fit(image,size,method=Image.Resampling.LANCZOS,centering=(.5,.5))
            image=ImageEnhance.Color(image).enhance(sat); image=ImageEnhance.Contrast(image).enhance(contrast);image=ImageEnhance.Brightness(image).enhance(brightness)
            name=f'moments-winter-photo-{id}'; out=args.stage/(name+'.jpg');image.save(out,quality=90,optimize=True)
            rows.append({'name':name,'file':out.name,'sha256':sha(out),'sourceSha256':sha(original),'source':meta,'purpose':'background' if id==34110996 else 'sample-only','ratio':ratio,'retained':min(ratio/source_ratio,source_ratio/ratio),'crop':[.5,.5],'size':list(size)})
        except Exception as e: errors.append(f'{id}: {e}')
    for short,id in STICKERS.items():
        try:
            out=args.stage/(id+'.png')
            if short=='silver-heart':
                import cairosvg
                match=re.search(r'"silver-thread-heart\.svg"\s*:\s*"data:image/svg\+xml;base64,([A-Za-z0-9+/=]+)"',args.html.read_text())
                if not match: raise ValueError('approved heart SVG missing')
                svg=base64.b64decode(match[1]);cairosvg.svg2png(bytestring=svg,write_to=str(out),output_width=488,output_height=404)
                meta={'source':'original V4 HTML SVG','sha256':hashlib.sha256(svg).hexdigest()}
            else:
                original=args.input/(short+'.png');shutil.copyfile(original,out)
                meta={'candidate':sources[str(MOON_SOURCES[short])],'sourceSha256':sha(original),'note':'review must identify actual source and reusable sticker distribution rights'}
            with Image.open(out) as img:
                if img.mode!='RGBA' or min(img.size)<200 or max(img.size)>2048: raise ValueError('expected 200–2048px RGBA sticker')
                lo,hi=img.getchannel('A').getextrema()
                if lo!=0 or hi<128: raise ValueError('missing transparent or visible pixels')
                size=list(img.size)
            rows.append({'name':id,'file':out.name,'sha256':sha(out),'source':meta,'purpose':'reusable-sticker','size':size})
        except Exception as e: errors.append(f'{short}: {e}')
    dump(args.stage/'review-needed.json',{'status':'review-pending','assets':rows,'errors':errors})
    if errors: raise SystemExit('\n'.join(errors))

def install(args):
    staged=json.loads((args.stage/'review-needed.json').read_text());review=json.loads(args.review.read_text())
    rows=staged['assets'];expected={f'moments-winter-photo-{id}' for id in PHOTOS}|set(STICKERS.values())
    if staged['errors'] or len(rows)!=len(expected) or {r['name'] for r in rows}!=expected: raise ValueError('incomplete pack')
    if not review.get('fontVisualApproved'): raise ValueError('review editable typewriter font/fallback')
    for row in rows:
        proof=review.get('assets',{}).get(row['name'],{});src=args.stage/row['file']
        if (sha(src)!=row['sha256'] or proof.get('sha256')!=row['sha256'] or proof.get('visualApproved') is not True or proof.get('licenseApproved') is not True or not proof.get('licenseEvidence')):
            raise ValueError('missing hash-bound visual/license evidence: '+row['name'])
    app=args.repo/'moments-personal'/'App';resources=app/'VectorKitResources';receipt=resources/'winter-v4-approved.json'
    if receipt.exists(): raise ValueError('existing approved pack: review changes explicitly')
    manifest_path=resources/'decoration-supplement.json';manifest=json.loads(manifest_path.read_text());existing={x['id'] for x in manifest['assets']}
    if existing & set(STICKERS.values()): raise ValueError('existing sticker identity: review update explicitly')
    for row in rows:
        sticker=row['purpose']=='reusable-sticker';name=('moments-decoration-' if sticker else '')+row['name']
        catalog=app/('MomentsVectorKit.xcassets' if sticker else 'CompositionPaper.xcassets')
        target=catalog/(name+'.imageset');target.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(args.stage/row['file'],target/row['file'])
        dump(target/'Contents.json',{'images':[{'filename':row['file'],'idiom':'universal'}],'info':{'author':'xcode','version':1}})
        if sticker:
            manifest['assets'].append({'id':row['name'],'name':row['name'].replace('ds2-ins-winter-','').replace('-',' ').title(),'category':'ins','width':row['size'][0],'height':row['size'][1],'sha256':row['sha256'],'source':review['assets'][row['name']]['licenseEvidence']})
    dump(manifest_path,manifest)
    # Commit only this complete local pack. Receipt is deliberately written last.
    dump(receipt,{'status':'approved','assets':rows,'review':review})

def main():
    parser=argparse.ArgumentParser(description=__doc__);commands=parser.add_subparsers(dest='command',required=True)
    p=commands.add_parser('prepare');p.add_argument('--input',type=Path,required=True);p.add_argument('--stage',type=Path,required=True);p.add_argument('--ledger',type=Path,required=True);p.add_argument('--html',type=Path,required=True);p.add_argument('--download',action='store_true')
    p=commands.add_parser('install');p.add_argument('--repo',type=Path,required=True);p.add_argument('--stage',type=Path,required=True);p.add_argument('--review',type=Path,required=True)
    args=parser.parse_args();(prepare if args.command=='prepare' else install)(args)
if __name__=='__main__':main()

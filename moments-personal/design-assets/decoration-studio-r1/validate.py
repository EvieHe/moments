import json, pathlib, xml.etree.ElementTree as ET, hashlib
r=pathlib.Path(__file__).parent
m=json.loads((r/'manifest.json').read_text())
seen=set(); hashes=set()
for a in m['assets']:
 assert a['id'] not in seen; seen.add(a['id'])
 assert a['source']['type']=='first-party-original' and a['capabilities'] and a['tags']
 for k in ['resource','thumbnail']:
  p=r/a[k]; assert p.is_file(); el=ET.parse(p).getroot(); assert el.tag.endswith('svg'); assert len(el)>0
  assert not any(t in p.read_text().lower() for t in ['<script','<image','href=','<!entity','<foreignobject'])
 h=hashlib.sha256((r/a['resource']).read_bytes()).digest(); assert h not in hashes; hashes.add(h)
for p in [r/'catalog.svg',r/'edit-comparison.svg',*sorted((r/'scenes').glob('*.svg'))]: ET.parse(p)
assert len(list((r/'scenes').glob('*.svg')))>=6
print(f'{len(seen)} unique assets, thumbnails and scenes parsed; visual/runtime acceptance separate')

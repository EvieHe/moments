#!/usr/bin/env python3
"""Portable guard for the supplemental decoration manifest and PNG bytes."""
import hashlib, json, re, struct, sys, zlib
from pathlib import Path

def verify(root):
    manifest = root / 'App/VectorKitResources/decoration-supplement.json'
    catalog = root / 'App/MomentsVectorKit.xcassets'
    if not manifest.exists():
        raise AssertionError('missing supplemental manifest')
    doc = json.loads(manifest.read_text())
    assert doc['schemaVersion'] == 1
    rows = doc['assets']
    assert 0 < len(rows) <= 300
    seen, digests = set(), set()
    categories = {'ins','jelly','ink','paper','tape','watercolor','lettering','color-doodle'}
    for row in rows:
        asset_id, category = row['id'], row['category']
        assert category in categories and re.fullmatch(r'ds2-' + re.escape(category) + r'-[a-z0-9]+(?:-[a-z0-9]+)*', asset_id), asset_id
        assert asset_id not in seen and len(asset_id) <= 80, asset_id
        seen.add(asset_id)
        assert 0 < len(row['name']) <= 100 and row['source'], asset_id
        folder = catalog / ('moments-decoration-' + asset_id + '.imageset')
        entry = json.loads((folder / 'Contents.json').read_text())
        imgs = entry['images']
        assert len(imgs) == 1 and imgs[0]['idiom'] == 'universal', asset_id
        # Xcode identifies an image by its imageset, not the PNG basename.
        # Use the declared local file; keep strict inventory and byte checks.
        filename = imgs[0]['filename']
        assert isinstance(filename, str) and re.fullmatch(r'[a-zA-Z0-9][a-zA-Z0-9_-]*\.png', filename), asset_id
        image = folder / filename
        assert image.is_file() and not image.is_symlink(), asset_id
        assert {p.name for p in folder.iterdir() if p.suffix.lower() == '.png'} == {filename}, asset_id
        data = image.read_bytes()
        digest = hashlib.sha256(data).hexdigest()
        assert digest == row['sha256'] and digest not in digests, asset_id
        digests.add(digest)
        assert data[:8] == b'\x89PNG\r\n\x1a\n', asset_id
        offset, header, end = 8, None, False
        palette_entries, transparency, image_data = None, None, False
        while offset < len(data):
            length, typ = struct.unpack_from('>I4s', data, offset)
            payload = data[offset+8:offset+8+length]
            assert len(payload) == length and offset+12+length <= len(data), asset_id
            crc = struct.unpack_from('>I',data,offset+8+length)[0]
            assert zlib.crc32(typ+payload) == crc, asset_id
            if typ == b'IHDR':
                assert header is None and length==13, asset_id
                header = struct.unpack('>IIBBBBB',payload)
            if typ == b'PLTE':
                assert not image_data and palette_entries is None and 0 < length <= 768 and length % 3 == 0, asset_id
                palette_entries = length // 3
            if typ == b'tRNS':
                assert not image_data and transparency is None, asset_id
                transparency = payload
            if typ == b'IDAT':
                image_data = True
            offset += length+12
            if typ == b'IEND':
                end = True
                break
        assert end and offset == len(data) and header is not None, asset_id
        width,height,depth,ctype,_,_,_=header
        assert (width,height)==(row['width'],row['height']) and 12<=width<=2048 and 12<=height<=2048, asset_id
        assert image_data and depth == 8, asset_id
        # An indexed PNG can encode 8-bit alpha per palette entry (tRNS).
        # Reject opaque palettes and missing/invalid transparency tables.
        if ctype == 3:
            assert palette_entries is not None and transparency is not None, asset_id
            assert 0 < len(transparency) <= palette_entries and min(transparency) < 255, asset_id
        else:
            assert ctype in (4,6) and transparency is None, asset_id
    actual = {p.name.removeprefix('moments-decoration-').removesuffix('.imageset') for p in catalog.glob('moments-decoration-ds2-*.imageset')}
    assert seen == actual, f'manifest/catalog mismatch {seen ^ actual}'
    print(f'Supplemental decoration PNG checks PASS: {len(seen)} IDs, digests, dimensions, CRCs and image-set entries')

if __name__ == '__main__':
    verify(Path(sys.argv[1]))

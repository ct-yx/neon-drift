"""Optional post-export step: python3 tools/cache_upgrade.py Build/Web previous-web.zip"""
import base64
import hashlib
import json
from pathlib import Path
import struct
import sys
from zipfile import ZipFile

BLOCK = 4 * 1024 * 1024

def entries(data):
    base, index = struct.unpack_from('<QQ', data, 24)
    count, = struct.unpack_from('<I', data, index)
    index += 4
    for _ in range(count):
        length, = struct.unpack_from('<I', data, index)
        index += 4
        name = data[index:index + length]
        index += length
        offset, size, digest, _ = struct.unpack_from('<QQ16sI', data, index)
        index += 36
        yield (name, size, digest), base + offset, (size + 15) // 16 * 16

def recipe(data, step, original, offsets, textures=None):
    # Coalesce adjacent unchanged records, including their alignment padding.
    spans = []
    for key, pos, size in entries(data):
        old = offsets.get(key)
        if old is None and textures and key[0] in textures:
            src,n = textures[key[0]]
            # Both textures end with the same lower levels. Skip their distinct headers.
            if n>key[1]>52:
                spans.append([pos+52,pos+key[1],src+n-key[1]-pos])
                continue
        if old is None or not size:
            continue
        if spans and spans[-1][1] == pos and spans[-1][2] == old - pos:
            spans[-1][1] += size
        else:
            spans.append([pos, pos + size, old - pos])
    return from_ranges(data,step,original,spans)

def from_ranges(data,step,original,spans):
    result = {}
    for start in range(0, len(data), step):
        end = min(start + step, len(data))
        pieces = []
        cursor = start
        for a,b,shift in spans:
            if a>=end or b<=start: continue
            left,right = max(start,a),min(end,b)
            if left-cursor>256: break
            if left>cursor:
                # Small changed headers and alignment between otherwise identical mip levels.
                pieces.append([base64.b64encode(data[cursor:left]).decode(),left-cursor])
            if data[left:right]!=original[left+shift:right+shift]: break
            pieces.append([left+shift,right-left])
            cursor=right
        if cursor==end:
            result[hashlib.sha256(data[start:end]).hexdigest()] = pieces
    return result

def main(site, previous):
    with ZipFile(previous) as archive:
        original = archive.read('index.pck')
        hd_only = 'detail.pck' not in archive.namelist()
    offsets = {key: pos for key, pos, _ in entries(original)}
    hashes = [hashlib.sha256(original[i:i+BLOCK]).hexdigest() for i in range(0, len(original), BLOCK)]
    textures = {name:(pos,size) for (name,size,_),pos in offsets.items() if name.rstrip(b'\0').endswith(b'.ctex')}
    pieces = recipe((site/'index.pck').read_bytes(), BLOCK, original, offsets, textures)
    detail = site/'detail.pck'
    if detail.exists():
        data = detail.read_bytes()
        spans = []
        for pos,size in textures.values():
            if size < 4*1024*1024: continue
            length, = struct.unpack_from('<I',original,pos+52)
            if not 0 < length < size: continue
            start = data.find(original[pos:pos+128])
            if start>=0: spans.append((start,start+56+length,pos-start))
        pieces.update(from_ranges(data,BLOCK,original,sorted(spans)))
    for path in site.glob('voices-*.pck'):
        pieces.update(recipe(path.read_bytes(), BLOCK // 2, original, offsets))
    html = site/'index.html'
    page = html.read_text()
    marker = 'const upgrade = null;'
    assert page.count(marker) == 1
    mapping = json.dumps(dict(hashes=hashes, pieces=pieces, hdOnly=hd_only), separators=(',', ':'))
    html.write_text(page.replace(marker, 'const upgrade = '+mapping+';'))
    print('Reusable blocks:', len(pieces), 'mapping bytes:', len(mapping))

if __name__ == '__main__':
    main(Path(sys.argv[1]), sys.argv[2])

"""Optional post-export step: python3 tools/cache_upgrade.py Build/Web previous-web.zip"""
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

def recipe(data, step, original, offsets):
    # Coalesce adjacent unchanged records, including their alignment padding.
    spans = []
    for key, pos, size in entries(data):
        old = offsets.get(key)
        if old is None or not size:
            continue
        if spans and spans[-1][1] == pos and spans[-1][2] == old - pos:
            spans[-1][1] += size
        else:
            spans.append([pos, pos + size, old - pos])
    result = {}
    for start in range(0, len(data), step):
        end = min(start + step, len(data))
        pieces = [[max(start, a) + shift, min(end, b) - max(start, a)]
                  for a, b, shift in spans if a < end and b > start]
        if sum(n for _, n in pieces) != end - start:
            continue
        if b''.join(original[o:o+n] for o, n in pieces) == data[start:end]:
            result[hashlib.sha256(data[start:end]).hexdigest()] = pieces
    return result

def main(site, previous):
    with ZipFile(previous) as archive:
        original = archive.read('index.pck')
    offsets = {key: pos for key, pos, _ in entries(original)}
    hashes = [hashlib.sha256(original[i:i+BLOCK]).hexdigest() for i in range(0, len(original), BLOCK)]
    pieces = recipe((site/'index.pck').read_bytes(), BLOCK, original, offsets)
    for path in site.glob('voices-*.pck'):
        pieces.update(recipe(path.read_bytes(), BLOCK // 2, original, offsets))
    html = site/'index.html'
    page = html.read_text()
    marker = 'const upgrade = null;'
    assert page.count(marker) == 1
    mapping = json.dumps(dict(hashes=hashes, pieces=pieces), separators=(',', ':'))
    html.write_text(page.replace(marker, 'const upgrade = '+mapping+';'))
    print('Reusable blocks:', len(pieces), 'mapping bytes:', len(mapping))

if __name__ == '__main__':
    main(Path(sys.argv[1]), sys.argv[2])

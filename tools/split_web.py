"""Split a fresh Godot 4.7 Web export into a base pack and per-race packs."""
import gzip
import hashlib
import json
import re
import shutil
import struct
import sys
from pathlib import Path

site = Path(sys.argv[1])
source = site / 'index.pck'
html = site / 'index.html'
page = html.read_text()
assert 'const chapterFiles = {};' in page, 'Run after a fresh export'
songs = ['drive','coast','midnight','cloudline','violet','mirror_error','rain','before_sun','boss','ending']
packs = {'base': [], 'voices': [], **{song: [] for song in songs}}
# The ending plays without a break after the final encounter.
def group(name):
    filename = name.split('/')[-1]
    song = filename.split('.ogg-')[0] if filename.endswith('.oggvorbisstr') else filename.removesuffix('.halo')
    if song == 'ending':
        return 'boss'
    return song if song in songs else 'base'

def write_pack(target, header, entries, original):
    index = []
    with target.open('wb') as out:
        out.write(header)
        for key, offset, size, digest, flags in entries:
            out.write(bytes(-out.tell() % 16))
            index.append(key + struct.pack('<QQ16sI',out.tell()-len(header),size,digest,flags))
            original.seek(len(header) + offset)
            data = original.read(size)
            assert len(data) == size
            out.write(data)
        out.write(bytes(-out.tell() % 16))
        table = out.tell()
        out.write(struct.pack('<I',len(index)))
        out.writelines(index)
        out.seek(32)
        out.write(struct.pack('<Q',table))

# Keep all home/settings dialogue in the boot pack. Import metadata travels
# with its sample so Godot can detect deferred lines without a second manifest.
def race_voice(name):
    if not name.startswith('assets/audio/tower/') or not name.endswith('.wav.import'):
        return False
    line = name.split('/')[-1].removesuffix('.wav.import')
    return not line.startswith(('dial_', 'unmute_', 'freeze_', 'encore_', 'radio_')) and line not in ('seat_dawn', 'mad_back')

manifest = {}
with source.open('rb') as f:
    magic,version,major,minor,patch,flags,base,index = struct.unpack('<4s5I2Q',f.read(40))
    assert (magic,version,flags)==(b'GDPC',4,2)
    f.seek(0)
    header = f.read(base)
    f.seek(index)
    for _ in range(struct.unpack('<I',f.read(4))[0]):
        length = f.read(4)
        name = f.read(struct.unpack('<I',length)[0])
        entry = struct.unpack('<QQ16sI',f.read(36))
        packs[group(name.rstrip(b'\0').decode())].append((length+name,*entry))
    deferred = set()
    for key, offset, size, *_ in packs['base']:
        name = key[4:].rstrip(b'\0').decode()
        if race_voice(name):
            f.seek(base + offset)
            sample = re.search(rb'path="res://([^"]+\.sample)"', f.read(size))[1].decode()
            deferred.update((name, sample))
    original = packs['base']
    packs['base'] = []
    for entry in original:
        name = entry[0][4:].rstrip(b'\0').decode()
        packs['voices' if name in deferred else 'base'].append(entry)
    assert deferred and len(packs['voices']) == len(deferred)
    for song, entries in packs.items():
        if song == 'ending': continue
        target = site / (song + '.pck')
        write_pack(target,header,entries,f)
        if song == 'base': continue
        if song != 'voices': assert len(entries) == (4 if song=='boss' else 2), song
        digest = hashlib.sha256(target.read_bytes()).hexdigest()
        filename = f'{song}-{digest[:12]}.pck'
        target.replace(site / filename)
        manifest[song] = [filename,(site / filename).stat().st_size,digest]
(site/'base.pck').replace(source)
page = re.sub(r'"index.pck":\d+',f'"index.pck":{source.stat().st_size}',page)
boot = {}
parts = site/'blocks'
parts.mkdir(exist_ok=True)
keep = set()
# Keep the whole-file key so existing chapter caches remain valid.
chapter_by_file = {row[0]: row for row in manifest.values()}
for filename in ('index.pck', 'index.wasm', *chapter_by_file):
    part_size = (2 if filename in chapter_by_file else 4) * 1024 * 1024
    target = site / filename
    digest = hashlib.sha256()
    blocks = []
    with target.open('rb') as f:
        while chunk := f.read(part_size):
            digest.update(chunk)
            key = hashlib.sha256(chunk).hexdigest()
            blocks.append(key)
            keep.add(key)
            # Use a binary extension to prevent transparent HTTP decompression.
            (parts/(key+'.bin')).write_bytes(gzip.compress(chunk, compresslevel=5, mtime=0))
    if filename in chapter_by_file:
        chapter_by_file[filename].extend([blocks, part_size])
    else:
        boot[filename] = [filename, target.stat().st_size, digest.hexdigest(), blocks]

for path in parts.glob('*.bin'):
    if path.stem not in keep: path.unlink()

# Intercept the engine preloader only, leaving other fetches and browser APIs alone.
loader = site / 'index.js'
js = loader.read_text()
hook = 'return fetch(file).then(function (response) {'
assert js.count(hook) == 1, 'Review the Godot Web preloader after upgrading'
js = js.replace(hook, 'if (window.neonBoot && (file === "index.pck" || file === "index.wasm")) return window.neonBoot(file, tracker[file], raw);\n\t\t' + hook)
audio_hook = "GodotAudio.ctx=ctx;"
assert js.count(audio_hook) == 1, 'Review Godot audio initialization after upgrading'
js = js.replace(audio_hook, audio_hook + "window.neonAudio?.(ctx);")
# The loader hands off immutable PCK bytes. MEMFS can retain the view
# instead of slicing a second 230 MiB copy just before callMain.
write = 'FS.writeFile(path,new Uint8Array(buffer))'
assert js.count(write) == 1 and 'opts.canOwn' in js and 'if(canOwn){node.contents=buffer.subarray' in js
js = js.replace(write, 'FS.writeFile(path,buffer instanceof Uint8Array ? buffer : new Uint8Array(buffer),{canOwn:path.endsWith(".pck")})')
loader.write_text(js)
version = hashlib.sha256(loader.read_bytes()).hexdigest()[:12]
page = page.replace('src="index.js"', f'src="index.js?v={version}"')
page = page.replace('const chapterFiles = {};','const chapterFiles = '+json.dumps(manifest)+';')
html.write_text(page.replace('const bootFiles = {};','const bootFiles = '+json.dumps(boot)+';'))
credits = site / 'credits'
credits.mkdir(exist_ok=True)
root = Path(__file__).resolve().parents[1]
shutil.copy(root/'NeonDrift/web/credits/index.html',credits)
for path in (root/'许可').iterdir():
    if path.suffix=='.txt':
        shutil.copy(path, credits / ('Sound-Credits.txt' if path.name=='音效署名.txt' else path.name))
shutil.copy(root/'NeonDrift/assets/fonts/NotoSansSC-OFL.txt',credits)
print('Base:',source.stat().st_size, 'Races:', len(manifest))

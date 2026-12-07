"""After the first Godot import, set WebP texture compression for Web builds.
Re-import the project before exporting. Lossless sources stay untouched."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
assets = root / 'assets'
for p in assets.glob('*.import'):
    if not p.name.endswith(('.jpg.import', 'ORM.png.import')):
        if not p.name.startswith(("Deniz_", "Emir_", "Selin_", "Aras_")) or not p.name.endswith(".png.import"):
            continue
    text = p.read_text()
    if 'importer="texture"' not in text:
        continue
    normal = 'Normal' in p.name or '_nor_gl' in p.name
    orm = p.name.endswith('ORM.png.import')
    quality = '0.94' if normal or orm else '0.88'
    rules = {'compress/mode':'1', 'compress/lossy_quality':quality,
             'mipmaps/generate':'true', 'detect_3d/compress_to':'0'}
    for k,v in rules.items():
        text = re.sub(r'^'+re.escape(k)+r'=.*$',lambda _: k+'='+v,text,flags=re.M)
    if text != p.read_text():
        p.write_text(text)
        for res in re.findall(r'res://(.godot/imported/[^"]+\.ctex)',text):
            (root / res).unlink(missing_ok=True)

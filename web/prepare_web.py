import gzip
import html
import re
import shutil
import sys
from pathlib import Path

src, dst = map(Path,sys.argv[1:3])
version=sys.argv[3]
assert re.fullmatch(r"\d+\.\d+\.\d+", version)
stem="v"+version.replace(".","-")
dst.mkdir(exist_ok=False,parents=True)
(dst/".nojekyll").touch()
web=Path(__file__).parent
menu_available = (web/"menu.html").exists()
index=(src/"index.html").read_text()
if menu_available:
 index=index.replace("</head>", '<link rel="stylesheet" href="cursor.css"><script src="game-bridge.js"></script></head>',1)
old_engine = Path(sys.argv[4]) if len(sys.argv)>4 else None
reuse_engine = False
if old_engine and old_engine.is_file():
 with gzip.open(old_engine, "rb") as original:
  reuse_engine = original.read() == (src/"index.wasm").read_bytes()
 if reuse_engine: shutil.copyfile(old_engine,dst/"v0-2-0.wasm.gz")
index=index.replace("\x22en\x22", "\x22tr\x22", 1).replace("index.",stem+".").replace('"executable":"index"', '"executable":"'+stem+'"')
# GitHub's browser upload size cap: serve the compressed engine file as raw
# bytes; restore the WebAssembly response type locally without server settings.
loader=f"""<script>
const fetchAsset = window.fetch.bind(window);
async function getVersioned(url, options) {{
 let cache = null;
 let response = null;
 try {{
   cache = await globalThis.caches?.open('garaj-hikayesi-godot-builds-v1');
   if (cache) response = await cache.match(url.href);
 }} catch (_) {{ cache = null; }}
 if (response) return response;
 response = await fetchAsset(url.href, options);
 if (!response.ok || !response.body) throw new Error('Godot dosyası alınamadı (' + response.status + ').');
 if (cache) {{
   const raw = await response.blob();
   response = new Response(raw);
   cache.put(url.href, new Response(raw)).then(async () => {{
     const names = (await cache.keys()).map(k => k.url).filter(k => k.includes('.pck.gz'));
     const versionPath = k => k.replace(/\.part[0-9]+$/, '');
     const old = [...new Set(names.map(versionPath))].filter(k => k !== versionPath(url.href));
     const keep = url.pathname.includes('.pck.gz') ? 2 : 3;
     if (old.length > keep) {{
       const remove = old.slice(0,old.length-keep);
       await Promise.all(names.filter(k => remove.includes(versionPath(k))).map(k => cache.delete(k)));
     }}
   }}).catch(() => {{}});
 }}
 return response;
}}
window.fetch = async (request, options) => {{
 const url = new URL(typeof request === 'string' || request instanceof URL ? request : request.url, location.href);
 const wasm = url.pathname.endsWith('/{stem}.wasm');
 if (url.origin !== location.origin || (!wasm && !url.pathname.endsWith('/{stem}.pck'))) return fetchAsset(request, options);
 url.pathname = wasm && {str(reuse_engine).lower()} ? url.pathname.replace('/{stem}.wasm', '/v0-2-0.wasm.gz') : url.pathname + '.gz';
 url.search = '';
 if (!globalThis.DecompressionStream) throw new Error('Güncel Chrome, Firefox veya Safari kullanın.');
 let body;
 if (wasm) {{
   body = (await getVersioned(url, options)).body;
 }} else {{
   const parts = await Promise.all([0,1].map(async part => {{
     const target = new URL(url.href);
     target.pathname += '.part' + part;
     return (await getVersioned(target, options)).blob();
   }}));
   body = new Blob(parts).stream();
 }}
 return new Response(body.pipeThrough(new DecompressionStream('gzip')), {{headers:{{'Content-Type':wasm ? 'application/wasm' : 'application/octet-stream'}}}});
}};
</script>"""
assert f'src="{stem}.js"' in index and f'"executable":"{stem}"' in index
index=index.replace(f'<script src="{stem}.js"></script>',loader+f'<script src="{stem}.js"></script>')
index= index.replace('<progress id="status-progress"></progress>', '<p id="load-text" style="position:absolute;bottom:14%;font:600 15px system-ui;color:#fff0d7">Galeri yükleniyor…</p><progress id="status-progress"></progress>')
index= index.replace("statusProgress.max = total;", "statusProgress.max = total; document.getElementById('load-text').textContent = 'Galeri yükleniyor · %' + Math.min(100, Math.round(current * 100 / total));")
(dst/(stem+".html")).write_text(index)
for f in src.glob("index.*"):
 suffix=f.name[5:]
 if suffix in (".html", ".png.import"): continue
 if suffix==".wasm" and reuse_engine: continue
 if suffix in (".wasm",".pck"):
  with f.open("rb") as r, (dst/(stem+suffix+".gz")).open("wb") as out:
   with gzip.GzipFile(filename="",mode="wb",fileobj=out,mtime=0,compresslevel=6) as w: shutil.copyfileobj(r,w)
 else: shutil.copyfile(f,dst/(stem+suffix))
packed = dst/(stem+".pck.gz")
with packed.open("rb") as source:
 length = (packed.stat().st_size+1)//2
 for part in range(2):
  (dst/(stem+".pck.gz.part"+str(part))).write_bytes(source.read(length))
packed.unlink()
if menu_available:
 menu=(web/"menu.html").read_text().replace("{{GAME_ENTRY}}",stem+".html").replace("<html ",'<html data-version="'+html.escape(version)+'" ',1)
 (dst/"index.html").write_text(menu)
 (dst/(stem+"-menu.html")).write_text(menu)
 for f in ("menu.css","cursor.css","menu.js","game-bridge.js","settings.js","saves.js","rooms.js","audio.js","online-config.js","office.js","office.css","office-showroom.webp"):
  if (web/f).exists(): shutil.copyfile(web/f,dst/f)
 for asset in web.iterdir():
  if asset.is_file() and (not asset.name.endswith(".import") and (asset.name.startswith("avatar-") or (asset.name.startswith("turn-") and asset.suffix==".glb") or asset.name.startswith("ui-") or asset.name in ("menu-showroom.webp","UI-FONT-LICENSE.txt","THREE-LICENSE.txt","TURN-AVATAR-SOURCES.md"))): shutil.copyfile(asset,dst/asset.name)
 if (web/"audio").exists():
  shutil.copytree(web/"audio",dst/"audio", ignore=shutil.ignore_patterns("*.import"))
else:
 (dst/"index.html").write_text(index)
(dst/"surumler.html").write_text((web/"versions.html").read_text().replace("{{CURRENT}}",html.escape(version)).replace("{{ENTRY}}",stem+("-menu.html" if menu_available else ".html")))

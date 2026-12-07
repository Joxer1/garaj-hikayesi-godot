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
index=(src/"index.html").read_text()
old_engine = Path(sys.argv[4]) if len(sys.argv)>4 else None
reuse_engine = False
if old_engine and old_engine.is_file():
 with gzip.open(old_engine, "rb") as original:
  reuse_engine = original.read() == (src/"index.wasm").read_bytes()
index=index.replace("\x22en\x22", "\x22tr\x22", 1).replace("index.",stem+".").replace('"executable":"index"', '"executable":"'+stem+'"')
# GitHub's browser upload size cap: serve the compressed engine file as raw
# bytes; restore the WebAssembly response type locally without server settings.
loader=f"""<script>
const fetchAsset = window.fetch.bind(window);
window.fetch = async (request, options) => {{
 const url = new URL(typeof request === 'string' || request instanceof URL ? request : request.url, location.href);
 const wasm = url.pathname.endsWith('/{stem}.wasm');
 if (url.origin !== location.origin || (!wasm && !url.pathname.endsWith('/{stem}.pck'))) return fetchAsset(request, options);
 // Reuse the exact same engine build across releases when its bytes match.
 url.pathname = wasm && {str(reuse_engine).lower()} ? url.pathname.replace('/{stem}.wasm', '/v0-2-0.wasm.gz') : url.pathname + '.gz';
 const response = await fetchAsset(url, options);
 if (!response.ok || !response.body) throw new Error('Godot motor dosyası alınamadı (' + response.status + ').');
 if (!globalThis.DecompressionStream) throw new Error('Güncel Chrome, Firefox veya Safari kullanın.');
 return new Response(response.body.pipeThrough(new DecompressionStream('gzip')), {{headers:{{'Content-Type':wasm ? 'application/wasm' : 'application/octet-stream'}}}});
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
(dst/"index.html").write_text(index)
(dst/"surumler.html").write_text((Path(__file__).parent/"versions.html").read_text().replace("{{CURRENT}}",html.escape(version)).replace("{{ENTRY}}",stem+".html"))

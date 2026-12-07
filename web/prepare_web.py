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
index=index.replace("index.",stem+".").replace('"executable":"index"', '"executable":"'+stem+'"')
# GitHub's browser upload size cap: serve the compressed engine file as raw
# bytes; restore the WebAssembly response type locally without server settings.
loader=f"""<script>
const fetchAsset = window.fetch.bind(window);
window.fetch = async (request, options) => {{
 const url = new URL(typeof request === 'string' || request instanceof URL ? request : request.url, location.href);
 if (url.origin !== location.origin || !url.pathname.endsWith('/{stem}.wasm')) return fetchAsset(request, options);
 url.pathname += '.gz';
 const response = await fetchAsset(url, options);
 if (!response.ok || !response.body) throw new Error('Godot motor dosyası alınamadı (' + response.status + ').');
 if (!globalThis.DecompressionStream) throw new Error('Güncel Chrome, Firefox veya Safari kullanın.');
 return new Response(response.body.pipeThrough(new DecompressionStream('gzip')), {{headers:{{'Content-Type':'application/wasm'}}}});
}};
</script>"""
assert f'src="{stem}.js"' in index and f'"executable":"{stem}"' in index
index=index.replace(f'<script src="{stem}.js"></script>',loader+f'<script src="{stem}.js"></script>')
(dst/(stem+".html")).write_text(index)
for f in src.glob("index.*"):
 suffix=f.name[5:]
 if suffix==".html": continue
 if suffix==".wasm":
  with f.open("rb") as r, (dst/(stem+".wasm.gz")).open("wb") as out:
   with gzip.GzipFile(filename="",mode="wb",fileobj=out,mtime=0,compresslevel=6) as w: shutil.copyfileobj(r,w)
 else: shutil.copyfile(f,dst/(stem+suffix))
(dst/"index.html").write_text((Path(__file__).parent/"versions.html").read_text().replace("{{CURRENT}}",html.escape(version)).replace("{{ENTRY}}",stem+".html"))

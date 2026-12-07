# Garaj Hikâyesi · Godot

İlk aşama: WebGL 2 üzerinde çalışan küçük bir galeri. Araç, karakter ve oyun mekaniği henüz yok. Güneş ve yansımayı açıp kapatarak yüzeylerin farkını karşılaştırabilir, iki kamera açısından bakabilirsiniz. Fare ya da parmakla sürükleyerek serbestçe bakılır.

## Sürüm ve geri dönüş

- Godot kaynak kodu yalnızca bu deponun `main` dalında. [Önceki Unity oyunu](https://joxer1.github.io/garaj-hikayesi/) ve onun deposu ayrı.
- Her doğrulanan web paketi `gh-pages` üzerinde benzersiz bir sürüm adıyla yer alır: örneğin `v0-1-0.html`. Eski HTML, WASM ve PCK setlerine dokunulmaz. Ana sayfadaki sürüm listesiyle geri dönülebilir.
- Sıradaki görsel denerken eski paket korunur. Canlı varsayılanı geri almak için yalnızca ana sayfadaki “güncel” bağlantısı önceki kalıcı sürüme çevrilir; başka bir şeyi yeniden derlemek gerekmez.
- Sahne yerel olarak Godot **4.7.2** ve GDScript ile geliştirilir. Aynı sürümün export templates paketini kurduktan sonra:
  ```sh
  godot --headless --editor --import
  mkdir -p dist
  godot --headless --export-release Web dist/index.html
  python3 web/prepare_web.py dist web-dist 0.1.0
  ```
  Tarayıcı testi için `python3 -m http.server --directory web-dist`. Ana menüden ilgili görüntüyü açın. `file://` ile açmak desteklenmez.

### Hazır kaynaklar (CC0)
- Beton, normal ve pürüzlülük: [Smooth Concrete Floor](https://polyhaven.com/a/smooth_concrete_floor).
- Yeşil duvar ve dökülen boya: [Painted Plaster Wall](https://polyhaven.com/a/painted_plaster_wall) ve [Worn Plaster Wall](https://polyhaven.com/a/worn_plaster_wall).
- Banko ve tavan: [Oak Wood Planks](https://polyhaven.com/a/oak_wood_planks). Metal: [Rusty Iron](https://polyhaven.com/a/rusty_iron).
- Ortam haritası: [Grasslands Sunset](https://polyhaven.com/a/grasslands_sunset).
- Quaternius [sandalye](https://poly.pizza/m/UfKvrZBK6C) ve [bitki](https://poly.pizza/m/VwXvoIpCHP).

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


## 0.2.0 · Üst kalite örneği
Godot Compatibility / WebGL 2: masaüstünde varsayılan Üst kalite, dokunmatik tarayıcıda Hafif kalite. Üst kalite lamba parlaması ve ek dolgu ışığı ekler; WebGL temas gölgeleri hafif yüzey izleriyle uygulanır; her iki modda küp yansıma ve PBR çalışır. Bu bir görsel karşılaştırma sahnesidir, araç ve NPC içermez.
- [Mid Century Lounge Chair](https://polyhaven.com/a/mid_century_lounge_chair), [Calathea Orbifolia 01](https://polyhaven.com/a/calathea_orbifolia_01), [Metal Tool Chest](https://polyhaven.com/a/metal_tool_chest), [Wall Clock](https://polyhaven.com/a/wall_clock): Poly Haven, CC0; 512–1024 piksel ile paketlenen GLB.
- [Cobblestone Floor 02](https://polyhaven.com/a/cobblestone_floor_02): Poly Haven, CC0; avlu taşının renk, normal ve ORM haritası.
- Godot Shaders Library mağaza aracı olarak incelendi. Tarayıcı derlemesine editör eklentisi veya yeniden dağıtma hakkı belirsiz paket eklenmedi.

## 0.3.0 · Gezilebilir galeri
WASD veya oklar: gezinme. Fareyi sürükle: bakış. Telefonda sol tarafı sürükle: yürü, sağ tarafı sürükle: bak. Üst kalite, galerideki sarkıtların yerel ışıklarını açar. Yalnız güneş gölge haritası kullanır.
- [Coffee Table Round 01](https://polyhaven.com/a/coffee_table_round_01), [Concrete Floor Worn 02](https://polyhaven.com/a/concrete_floor_worn_02), [Concrete Wall 005](https://polyhaven.com/a/concrete_wall_005): Poly Haven, CC0. Zeminin pürüzlülüğü iç mekâna göre yeniden ayarlandı; orijinal renk ve normal detayları korunur.
- Yayın paketi gzip ile küçültülür. Web motoru birebir aynı ise önceki sürümün motor dosyası kullanılır.

## 0.3.1 · Fare ve gölgeler
Masaüstünde sahneye bir kez tıkla, basılı tutmadan fareyle etrafa bak. Escape imleci serbest bırakır. Dokunmatik giriş aynı kaldı. Güneş tek gölge haritası kullanır; pencere gölgelerinde iki haritanın sınırı artık yoktur.

## 0.3.2 · İç mekân
Motorun 60 FPS tavanı kaldırıldı; tarayıcı ve ekran yenilemesi sınır olabilir. Bakış aşağı 87°, yukarı 72°. Duvar tabelası kaldırıldı.
- [Television 02](https://polyhaven.com/a/television_02), [Metal Office Desk](https://polyhaven.com/a/metal_office_desk), [Drawer Cabinet](https://polyhaven.com/a/drawer_cabinet), [Fabric Pattern 07](https://polyhaven.com/a/fabric_pattern_07): Poly Haven CC0. Web için küçültülmüş PBR kaynaklar. Halı tek PBR yüzey, iki özgün teknik baskı 640×896.

## 0.4.0 · Dört seçilebilir karakter
Deniz, Emir, Selin ve Aras. İlk ekranda sürükleyerek modeli döndür; karakteri onaylayınca galeriye girersin. **Karakter** ile sonradan değiştir ve **Görüş / V** ile üçüncü şahsa geç. Seçim cihazda hatırlanır. İskelet, bekleme ve yürüme animasyonları yereldir; bu görsel demoda çok oyunculu sistem yoktur.
- [MakeHuman / MPFB CC0 çekirdek varlıklar](https://www.makehumancommunity.org/about/license.html) ve [MakeHuman system assets](https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html) (CC0) kullanıldı. Blender kaynak eklentisinin kodu veya Renderpeople varlıkları bu depoya dahil değildir.
- Ekranda bir anda yalnızca seçili model bulunur; renk dokuları en fazla 1024 px, saydam detaylar 768 px veya altında.

## 0.4.1 · Cilalı galeri zemini
[Poly Haven Marble 01](https://polyhaven.com/a/marble_01) (CC0) kullanıldı. 1536 piksel renk, 1024 piksel normal ve 512 piksel birleşik AO/pürüzlülük dokusu tek yüzeyde çalışır. Metal olmayan mermer ile daha mat derzler ayrı yansıma davranışına sahip. **Üst kalite**: kutu düzeltmeli, tek seferlik mekân yansıması; **Hafif kalite**: sahneyi yeniden çizmeden çatı/pencere ışıkları ve mevcut gökyüzü yansıması. Hareketli karakterler statik yansımaya dahil değildir. Gezinirken **4** zemine bakan sabit açıyı açar.

Tarayıcı, ilk başarılı indirmeden sonra sıkıştırılmış Godot motorunu ve en fazla üç sahne sürümünü kendi önbelleğinde tutar. Bir sonraki açılışta dosya tekrardan gerekmez; yeni sürümde yalnız değişen paket indirilir. Tarayıcı depolamayı kapatmış veya temizlemişse normal indirme kullanılır. HTML/PWA çevrimdışı desteği vaat edilmez.

## 0.4.2 · Kıyafetler, ızgara ve seçim akıcılığı
Dört yeni [MakeHuman CC0](https://www.makehumancommunity.org/about/license.html) kıyafet: kıyafet renkleri en fazla 1536 piksel, normal haritaları 768 piksel. Her kıyafet aynı oyuncu rigine ağırlıklandırılır; ayrı kumaş fiziği, ek iskelet veya animasyon yoktur. Örtülen beden bölgeleri kırpıldı, kumaşa az boşluk verildi ve dar eteğin ayak adımı sınırlandı. Dört model bir kez hazırlanır; seçimde yalnız etkin gövde görünür ve animasyon oynatır.
Eski sarı çizgiler yerine 12 gözlü gömülü döküm drenaj eklendi; geometri tek ağda birleştirildi. [Poly Haven Metal Plate 02](https://polyhaven.com/a/metal_plate_02) CC0 doku kullanıldı.

Duvarlar [Plastered Wall 04](https://polyhaven.com/a/plastered_wall_04) ile dünya ölçüsünde kaplandı. Kirişler ve cam profilleri aşınmış metal dokusuna sahip; cam fitilleri ayrı tek ağda. [Mounted Fluorescent Lights](https://polyhaven.com/a/mounted_fluorescent_lights) CC0 modellerinden tek varyant kullanılır; ek gerçek zamanlı gölge açılmadı.


## 0.5.0 önizleme: yeni menü ve Galeri OS

`DENEME.md` yerel tarayıcı, gerçek iki oyunculu oda ve test adımlarını açıklar. Üretimdeki 0.4.2 ayrıdır; bu kaynak dalı Pages’i değiştirmez. Yeni menü Godot Web çıktısını tek iframe'de gösterir. Ofis bilgisayarını açınca 3B çizim durur ve HTML arayüz kullanılır; çıkınca oyun görünümü yeniden çizilir. Monitör, kasa ve giriş cihazı lisansları `assets/office_sources.md` içinde. Oda sunucusu için `server/README.md` dosyasına bakın.

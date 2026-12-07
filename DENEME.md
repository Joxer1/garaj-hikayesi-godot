# Garaj Hikâyesi 0.5.0 — menü ve çok oyunculu önizleme

- **Windows:** ZIP'i çıkar, `BASLAT-WINDOWS.cmd` dosyasını çalıştır. Python 3.10+ gerekir; yalnızca ilk çalıştırmada sunucu bağımlılıkları indirilir. Terminal açıkken http://localhost:8000 adresine gir.
- **Linux/macOS:** Python 3.10+ ile sanal ortamda `pip install -r server/requirements.txt` ardından `bash run-local.sh`. Alternatif yayın yapılandırması `server/README.md` içinde.
- **Tek oyunculu:** Yeni Oyun → oyuncu adı → karakter → Galeriye gir. I envanter, E inceleme, F araca binme, F5 kayıt; WASD hareket, C eğilme, Space zıplama. Kayıtlar tarayıcıda tutulur.
- **Aynı makinede iki oyuncu:** Farklı tarayıcı profilleri kullan. İlk profilde Çok Oyunculu → Oda Oluştur. İkinci profilde farklı bir adla Katıl. Oda sahibi Başlat dediğinde iki oturum aynı galeriye geçer.
- Gerçek internet oyunu için `server/` ve `public/` aynı HTTPS/WSS sunucusunda servis edilebilir. Alan adını `GARAGE_ORIGINS` içine ekle; SQLite dosyasını kalıcı diskte tut. GitHub Pages tek başına oda sunucusunu çalıştırmaz.
- ZIP içinde kimlik bilgisi veya kayıt veritabanı yok. Ses ve araç kaynaklarının lisansları `public/audio/LICENSES.md` ve kaynak paketindeki `assets/car_sources.md` içinde.
- Bu ilk önizlemede NPC trafiği/müşteri ekonomisi, motor/ortam ses paketi ve tarayıcılar arası kayıt eşitleme tamamlanmış değildir.

## Galeri OS

Ofis masasına yaklaş, monitöre bak ve E tuşuna bas (dokunmatikte İncele). ESC veya Bilgisayardan çık ile oyuna dön. Uygulamalar: stok ve çalışma bakiyesi, ilanlar, finans hareketleri, duvar/zemin/aydınlatma. Yerel değişiklikler kayıt dosyasına; oda ilanları ortak oda durumuna yazılır. Aynı oda içinde bilgisayarı bir kişi kullanır. Kredi, NPC teklifleri ve oda kapanışından sonra ortak ilerleme bu sürümde yok.

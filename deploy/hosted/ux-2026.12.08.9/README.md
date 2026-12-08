# Teklif Pro 2026.12.08.9

Bu paket, yayımdaki 2026.12.08.8 sürümünden web kataloğunu, teklif formunu ve aylık gider ekranını günceller. Flutter kaynak değişiklikleri de bu commit’in `lib/` ve `test/` dizinlerindedir.

## Yayın dosyalarını üretme

Python 3.10+ ile aşağıdaki komutu uygulayın. İlk girdi .8 web dağıtımındaki özgün `main.dart.js`, son argüman boş bir çıktı dizinidir. Komut taban özetini, her iki ekranın yamalarının çakışmadığını ve üretilen dosyaların `candidate.sha256` ile eşleştiğini doğrular. Çıktıdaki `web/` ve `api/` dosyaları önceki yayın ağacı üzerine uygulanır.

```sh
python -B build_release.py /path/to/v8/web/main.dart.js /tmp/teklif-ux9-output
```

## Kapsam

- Katalog araması, filtrelerin açılıp kapatılması ve tekil seçimlerin kaldırılması telefon ve masaüstünde aynı filtre durumunu kullanır. Pasif görünümünün kapsamı katalog yönetimidir.
- Teklif formunda kayıtlı firmayı seçme veya değiştirme, satırdaki sayısal alanları okuma ve klavyeyle ürün seçip miktara geçme akışı birlikte çalışır. Kaydedilmiş kur ve fiyatlar ile satır bazında KDV kuralları uygulanır.
- Aylık giderlerin toplamı, avanslar ve mahsuplar her para birimi için ayrı gösterilir. Seçiciler, mevcut muhasebe yetkisiyle çalışan `GET /api/v1/accounting/settlement-options?on=YYYY-MM-DD` ucundan işlem tarihi için kullanılabilir kayıtları alır. Ay sonu raporu ve mevcut kayıt uçları aynı sözleşmeyi kullanır. Sunucu mahsup anında bakiyeyi ve para birimini yeniden kontrol eder.
- Üretim bağımlılıklarıyla sentetik API testi sırasında ortaya çıkan içe aktarma döngüsü, teklif hazırlayanını okuyan modülde kimlik doğrulama bağımlılığının rota kaydında yüklenmesiyle giderilmiştir.

## Doğrulama

Flutter ekran testleri proje kökünden çalışır:

```sh
flutter test test/widgets/product_catalog_screen_test.dart test/widgets/quote_form_daily_flow_test.dart test/services/quote_vat_mode_test.dart
```

Mahsup ve ay raporu entegrasyon testleri geçici SQLite veritabanı oluşturur. Ortamda üretim sürümünün FastAPI ve SQLAlchemy bağımlılıkları bulunmalıdır. `TEKLIF_BACKEND` .8 uygulamasının `backend/` dizinidir.

```sh
PYTHONPATH=expenses:../monthly-expenses:"$TEKLIF_BACKEND" python -B -m unittest discover -s expense-tests
node expense-tests/test-settlement-web.cjs "$CHROMIUM" "$PLAYWRIGHT_MODULE"
```

## Saha kontrolü

- [ ] Telefonda ürün arayın, kategoriyi seçip çipten kaldırın. Aramayı temizlediğinizde diğer filtreler korunmalı. Pasif ürünü katalogda açın, teklif seçicisinde yalnız satışa açık ürünler bulunmalı.
- [ ] Kayıtlı firmayı seçip değiştirin. Klavyeyle ürün seçin, miktara geçin ve metre cinsinden katalog dışı hizmet girin. Satırların para birimi, KDV oranı ve kaydedilmiş revizyon toplamı doğru kalmalı.
- [ ] Test şirketinde önceki aydan açık avans ve aynı para biriminden ödenmemiş belge seçin. Üst sınır iki kullanılabilir bakiyenin küçüğü olmalı. Kısmi mahsuptan sonra seçenekler ve ay toplamları yenilenmeli. Ayrı bir satış oturumu muhasebe işlemine erişememeli.

Derlenmiş Flutter uygulamasının kullanıcı davranışı, gerçek web varlıkları ve sentetik API yanıtlarıyla Edge veya Chromium üzerinde ayrıca sınanabilir. `FLUTTER_WEB_ROOT` JavaScript başlangıç dosyalarını, fontları ve CanvasKit dosyalarını içeren web dizinidir. `CANDIDATE_MAIN` bu paketten üretilen `web/main.dart.js` dosyasıdır.

```sh
EDGE_PATH="$CHROMIUM" PLAYWRIGHT_MODULE="$PLAYWRIGHT_MODULE" CATALOG_WEB_ROOT="$FLUTTER_WEB_ROOT" node catalog/catalog_edge.cjs "$CANDIDATE_MAIN"
EDGE_PATH="$CHROMIUM" PW_MODULE="$PLAYWRIGHT_MODULE" node quote/test_quote_form.cjs "$FLUTTER_WEB_ROOT" "$CANDIDATE_MAIN"
```

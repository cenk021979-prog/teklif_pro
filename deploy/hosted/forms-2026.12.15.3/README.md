# Teklif Pro 2026.12.15.3

API 2026.12.15.1 ve web 2026.12.15.2 üzerine kurulur. Web için ürün görseli seçimi [PRODUCTS.md](PRODUCTS.md) içinde anlatılır. Servis fotoğrafları ilgili servis kimliğiyle alınır. Görseller yalnız açık çıktı için seçilir. Yeni önizleme tümü seçili başlar. Önizleme, İndir ve Yazdır aynı PDF'yi kullanır. Ayrı sunucu e-posta akışı değişmez.

Farklı Kaydet işlemi iki servis formu türünde de yeni kayıt oluşturur. Kaynağın fotoğrafları, imzası ve takip bağlantıları taşınmaz. Kaynak üzerindeki bekleyen fotoğraf değişiklikleri için kullanıcıya uyarı verilir.

Sık düzenlenenler listeleri firma içinde ortaktır. Her başarılı düzenleme açılışı, formu kaydetmeden çıkıldığında da sayılır. Açılışın tespiti istemciye dayanır. Sayaç kullanım kolaylığı içindir ve denetim kaydı olarak kullanılamaz. Eski açılışlar tahmin edilmez. Mevcut AppSetting tablosunda edit-open anahtarları kullanılır. Sıra önce sayaç sonra en son açılış tarihine göre belirlenir. Satış revizyonları kök kayıt altında toplanır. En güncel aktif sürüm açılır. Her iki API çağrısı da ilgili bölümün düzenleme yetkisini ister.

## Üretim paketini doğrulama

Önce PRODUCTS.md içindeki Dart derleme adımını çalıştırın. Girdi dizininde temel sürümlerin main.dart.js, index.html ve backend/production_app.py dosyasının production_app.py adlı kopyası bulunmalıdır. Derleme bu üç dosyanın SHA-256 özetlerini kontrol eder. Yalnız üretilen yedi dosya sürüm dizinine aktarılır. Canlıya özgü işlevler korunur.

```sh
python -B build.py INPUT quote-print-render-v9.js OUT
(cd OUT && sha256sum -c ../candidate.sha256)
node test_copy.cjs OUT/web/main.dart.js
node test_photos.cjs SHELL OUT/web/main.dart.js
node test_activity.cjs SHELL OUT/web/main.dart.js
node ../quote-history-2026.12.15.2/test_history.cjs SHELL OUT/web/main.dart.js
```

Tarayıcı testleri çevrimdışı Flutter web kabuğu ve Playwright kullanır. EDGE_PATH tarayıcıyı, PW_MODULE Playwright modülünü belirtir. API testini backend dizinini PYTHONPATH olarak ayarlayarak backend/tests/test_form_activity.py üzerinden çalıştırın. Test yalnız bellek içindeki iki SQLite veritabanını kullanır.

[Saha kontrol listesi](../../../SAHA_KONTROL_LISTESI.md)

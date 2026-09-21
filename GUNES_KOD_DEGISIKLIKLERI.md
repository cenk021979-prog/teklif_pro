# GÜNEŞ KOD DEĞİŞİKLİKLERİ GÜNLÜĞÜ

Bu dosya, Teklif Pro projesinde Güneş tarafından yapılan tüm kod değişikliklerinin izlenebilir kaydıdır.

---

TARİH/SAAT:
21.09.2026 17:18

GÖREV:
TP-012D — Teklif Excel Çıktısı (XLSX Dışa Aktarma)

DOSYA:
lib/services/quote_excel_service.dart

DEĞİŞTİRİLEN BÖLÜM:
Yeni Dosya (Tümü)

NE DEĞİŞTİ:
Sıfır ek paket bağımlılığı ile (yalnızca mevcut `archive` paketini kullanarak) standart OpenXML formatında (.xlsx) teklif dosyası üreten `QuoteExcelService` sınıfı oluşturuldu. Firma başlığı, müşteri/proje bilgileri, dövizli kalem satırları (USD/EUR/TRY), liste fiyatı, iskonto, birim fiyat, döviz toplamları (KDV hariç/dahil), TL genel toplamı, USD karşılığı ve teklif koşulları/notlarını içeren zengin biçimlendirilmiş elektronik tablo üretimi sağlandı.

NEDEN DEĞİŞTİ:
v0.7.9 referans projesinde (`GudeTeklif_v0_7_9_paket/app.py` -> `export_excel`) bulunan ve `V079_AKTARIM_DURUMU.md` dokümanında açık iş olarak listelenen teklif Excel çıktısı özelliğini modern Flutter istemcisine taşımak için.

KULLANICIYA ETKİSİ:
Kullanıcı, hazırladığı herhangi bir teklifi Excel tablosu (.xlsx) olarak dışa aktarabilir; Excel, LibreOffice veya Google Sheets üzerinde açıp müşterilerine gönderebilir veya maliyet hesaplarında kullanabilir.

TEST:
test/services/quote_excel_service_test.dart

SONUÇ:
PASS (3/3 birim testi başarılı: dosya adı sanitizasyonu, ZIP/OpenXML paket doğrulaması ve çoklu dövizli içerik doğrulaması)

---

TARİH/SAAT:
21.09.2026 17:19

GÖREV:
TP-012D — Masaüstü Dosya İndirme/Kaydetme Desteği

DOSYA:
lib/core/desktop_file_saver.dart, lib/core/desktop_file_saver_io.dart, lib/core/desktop_file_saver_stub.dart

DEĞİŞTİRİLEN BÖLÜM:
Yeni Dosyalar (Tümü)

NE DEĞİŞTİ:
Platforma duyarlı (conditional imports ile Web derlemesini bozmayan) masaüstü dosya saklama (`DesktopFileSaver`) servisi kuruldu. Windows üzerinde üretilen Excel dosyalarını doğrudan kullanıcının `Downloads` (İndirilenler) klasörüne kaydeder ve `openFile` metoduyla Excel uygulamasında tek tıkla açılmasını sağlar.

NEDEN DEĞİŞTİ:
Windows masaüstü uygulamasında (`teklif_pro.exe`) üretilen ikili dosyaların diske güvenli ve standart bir yolla kaydedilmesi ve bildirimle açılabilmesi için.

KULLANICIYA ETKİSİ:
Windows uygulamasında Excel çıktısı tıklandığında dosya anında İndirilenler klasörüne kaydedilir ve ekranda çıkan bildirimdeki "Aç" düğmesiyle doğrudan Microsoft Excel'de açılabilir.

TEST:
flutter analyze lib test

SONUÇ:
PASS (0 hata)

---

TARİH/SAAT:
21.09.2026 17:20

GÖREV:
TP-012D — Tarayıcı Dosya İndirme Genişletmesi

DOSYA:
lib/core/browser_file_download.dart, lib/core/browser_file_download_web.dart, lib/core/browser_file_download_stub.dart

DEĞİŞTİRİLEN BÖLÜM:
`downloadFile` ve `downloadFileImpl` fonksiyonları

NE DEĞİŞTİ:
Mevcut `downloadPdfFile` yapısı korunarak, genel MIME türü desteğiyle her tür dosyanın (özellikle XLSX) tarayıcıda doğrudan indirilmesini sağlayan `downloadFile` fonksiyonu eklendi.

NEDEN DEĞİŞTİ:
Web ortamında çalışan Teklif Pro'da üretilen Excel dosyalarının tarayıcı üzerinden sorunsuz indirilmesini sağlamak için.

KULLANICIYA ETKİSİ:
Web arayüzünde Excel çıktısı tıklandığında tarayıcı standart dosya indirme iletişimini tetikler.

TEST:
flutter build web --no-pub

SONUÇ:
PASS (Web derlemesi başarılı)

---

TARİH/SAAT:
21.09.2026 17:21

GÖREV:
TP-012D — Teklif Detay Ekranına Excel Çıktısı Menüsü

DOSYA:
lib/screens/quotes/quote_detail_screen.dart

DEĞİŞTİRİLEN BÖLÜM:
İşlem Menüsü (`PopupMenuButton`), `_handleMenuAction`, `_exportExcel` metodu

NE DEĞİŞTİ:
Teklif detay ekranındaki sağ üst menüye "Teklif Çıktısı" (PDF) seçeneğinin hemen altına "Excel Çıktısı" (`Icons.table_chart_outlined`) menü öğesi eklendi. `_exportExcel` metodu bağlanarak Web'de otomatik indirme, Windows'ta ise İndirilenler klasörüne kaydetme ve "Aç" eylemli SnackBar bildirimi sağlandı.

NEDEN DEĞİŞTİ:
Kullanıcının tek tıkla teklif detayından Excel çıktısı alabilmesi için.

KULLANICIYA ETKİSİ:
Kullanıcı teklif detayındayken sağ üstteki menüden "Excel Çıktısı"na basarak teklifini saniyeler içinde Excel tablosu olarak alabilir.

TEST:
flutter test; flutter build windows --debug

SONUÇ:
PASS (60 test başarılı; Windows debug derlemesi başarılı)

---

TARİH/SAAT:
21.09.2026 17:48

GÖREV:
PROTOKOL_HIZALAMA — Devam Protokolü ve Kontrol Kapısı Düzenlemesi

DOSYA:
TEKLIF_PRO_DEVAM_PROTOKOLU.md

DEĞİŞTİRİLEN BÖLÜM:
Bölüm 4 (Adım 8), Bölüm 6.4, Bölüm 6.5, Bölüm 13 (Şimdiki Tek Görev)

NE DEĞİŞTİ:
Polaris yönergesi doğrultusunda çalışma protokolü mevcut gerçek süreçle hizalandı:
1. Şimdiki tek görev alanındaki karışıklık giderilerek aktif görev "YOK / POLARIS YÖNLENDİRMESİ BEKLENİYOR" durumuna getirildi; TP-012C ve TP-012D tamamlanmış ve doğrulanmış bağımsız kayıtlar olarak korundu.
2. Otomatik Git commit, otomatik git push origin main ve otomatik sonraki göreve geçme kuralları devre dışı bırakıldı.
3. Güneş'in geliştirme, hedefli test, analiz, debug derleme ve smoke testlerini otonom tamamlayabileceği; ancak commit, push, reset, clean, dosya silme ve yeni bir özelliğe geçme adımlarının kesin olarak Polaris/Cenk kontrol kapısı onayına tabi olduğu protokole işlendi.

NEDEN DEĞİŞTİ:
Polaris talimatı ve TP-012D kabulü sonrasında protokol kurallarını gerçek işleyişle birebir uyumlu kılmak için.

KULLANICIYA ETKİSİ:
Uygulama kodunda herhangi bir değişiklik yapılmadı. İstem dışı commit/push veya kontrolsüz görev geçişleri engellenerek kontrollü geliştirme güvenceye alındı.

TEST:
git diff --check, git status --short

SONUÇ:
PASS (Protokol diff'i doğrulandı, uygulama kodları değişmedi)

---

TARİH/SAAT:
21.09.2026 18:35

GÖREV:
TP-012E — Katalog Excel Dışa Aktarma ve Şablon Servisi

DOSYA:
lib/services/product_excel_service.dart

FONKSİYON/BÖLÜM:
ProductExcelService.buildCatalogXlsx, ProductExcelService.buildTemplateXlsx, ProductExcelService.safeCatalogFileName

NE DEĞİŞTİ:
Sıfır ek üçüncü parti paket bağımlılığı ile (yalnızca mevcut `archive` paketini kullanarak) standart OpenXML formatında (.xlsx) ürün kataloğu tablosu ve v0.7.9 standart ürün aktarım şablonu (`GudeTeklif_Urun_Aktarim_Sablonu.xlsx`) üreten `ProductExcelService` servisi oluşturuldu. 19 sütunlu katalog tablosu (Sıra, Kategori, Alt Kategori, Cihaz Tipi, Marka, Model/SKU, Barkod, Ad, Teklif Açıklaması, Açıklama, Tedarikçi, Birim, Liste Fiyatı, Para Birimi, KDV, Stok, Durum, Etiketler, Eşleştirme Kodları) ile v0.7.9'daki 13 başlıklı aktarım şablonu ve örnek satırları bağlandı.

NEDEN DEĞİŞTİ:
v0.7.9'da bulunan ürün kataloğunu Excel'e aktarma ve Excel aktarım şablonu indirme işlevlerini modern Flutter istemcisine kazandırmak için.

KULLANICIYA ETKİSİ:
Kullanıcı katalogdaki tüm ürünleri veya filtrelediği ürün listesini saniyeler içinde Excel tablosu (.xlsx) olarak bilgisayarına indirebilir/açabilir; ayrıca yeni ürün yüklemek veya fiyat güncellemek için standart Excel şablonunu tek tıkla alabilir.

TEST:
test/services/product_excel_service_test.dart

SONUÇ:
PASS (3/3 birim testi başarılı; OpenXML paket yapısı, v0.7.9 şablon başlıkları, ürün verileri ve XML sanitizasyonu doğrulandı)

COMMIT:
feat(catalog): TP-012E katalog excel disa aktarma ve aktarim sablonu destegi

---

TARİH/SAAT:
21.09.2026 18:36

GÖREV:
TP-012E — Katalog Ekranına Excel Menü Eylemleri

DOSYA:
lib/screens/products/products_screen.dart

FONKSİYON/BÖLÜM:
_ProductsScreenState._exportCatalogExcel, _ProductsScreenState._downloadImportTemplate, AppOperationAppBar.actions

NE DEĞİŞTİ:
`ProductsScreen` AppBar sağ üst köşesine açılır işlem menüsü (`PopupMenuButton`) eklendi. "Kataloğu Excel'e Aktar (.xlsx)", filtreleme aktifse "Filtrelenenleri Excel'e Aktar (X ürün)" ve "Excel Aktarım Şablonu İndir" eylemleri bağlandı. Web'de `downloadFile` ile anında indirme, Windows'ta `DesktopFileSaver.saveFileToDownloads` ile İndirilenler klasörüne kaydetme ve SnackBar bildiriminde "Aç" düğmesi sunuldu.

NEDEN DEĞİŞTİ:
Masaüstü ve web ortamında kullanıcının katalog listesinden ayrılmadan doğrudan Excel çıktılarını alabilmesi için.

KULLANICIYA ETKİSİ:
Kullanıcı arama yaptığı veya kategori seçtiği anda ekranda görünen filtrelenmiş ürünleri tek dokunuşla Excel olarak indirebilir ve Excel'de doğrudan açabilir.

TEST:
test/product_catalog_test.dart (8/8), flutter test (63/63), flutter analyze lib test (0 issue), flutter build web --no-pub, flutter build windows --debug, backend pytest (16/16)

SONUÇ:
PASS (Tüm analizler, testler, Web ve Windows debug derlemeleri başarılı)

COMMIT:
feat(catalog): TP-012E katalog excel disa aktarma ve aktarim sablonu destegi

---

TARİH/SAAT:
21.09.2026 18:55

GÖREV:
TP-012F — Katalog Excel İçe Aktarma ve Önizleme (Import with Preview / Dry-run)

DOSYA:
backend/app/services/product_import_service.py, backend/app/schemas/product.py, backend/app/routers/products.py, backend/tests/test_catalog_excel_import.py, lib/core/selected_file.dart, lib/core/file_reader_helper.dart, lib/core/file_reader_helper_stub.dart, lib/core/file_reader_helper_io.dart, lib/core/file_reader_helper_web.dart, lib/screens/products/widgets/catalog_import_preview_dialog.dart, lib/services/product_service.dart, lib/screens/products/products_screen.dart, test/widgets/catalog_import_preview_dialog_test.dart

FONKSİYON/BÖLÜM:
ProductImportService.read_xlsx_rows_from_bytes, ProductImportService.parse_imported_rows, ProductImportService.preview_catalog_import, ProductImportService.apply_catalog_import, POST /products/import-preview, POST /products/import-apply, FileReaderHelper.pickExcelFile, CatalogImportPreviewDialog, _ProductsScreenState._importCatalogExcel

NE DEĞİŞTİ:
1. Python backend'de sıfır ek paket bağımlılığı ile (yalnızca standart kütüphane zipfile ve xml.etree.ElementTree kullanılarak) OpenXML (.xlsx) sayfalarını okuyan `read_xlsx_rows_from_bytes`, Türkçe başlık eşleme ve sayısal format ayrıştırma (`float_tr`) yapan `parse_imported_rows`, veritabanını değiştirmeden dry-run analizi yapan `preview_catalog_import` ve tek bir atomik transaction içinde ekleme/güncelleme yapan `apply_catalog_import` fonksiyonları geliştirildi.
2. Satırlar 'EKLENECEK', 'GÜNCELLENECEK', 'ATLANACAK', 'HATALI' ve 'ÇAKIŞAN' olmak üzere 5 kesin duruma ayrıldı; değişen alanlar (fiyat, para birimi, marka, açıklama vb.) ayrıntılı diff olarak listelendi.
3. FastAPI rotalarına `POST /api/v1/products/import-preview` ve `POST /api/v1/products/import-apply` eklendi.
4. Flutter istemcisinde çapraz platform dosya seçici (`FileReaderHelper`: Web'de FileReader, Windows'ta yerel OpenFileDialog) kuruldu.
5. Kullanıcıya işlem öncesi tam şeffaflık sağlayan, durum rozetleri, filtreleme sekmeleri, fiyat ve değişiklik karşılaştırma tablosu içeren zengin `CatalogImportPreviewDialog` modal ekranı geliştirildi.
6. `ProductsScreen` AppBar menüsüne "Excel'den Ürün Aktar (.xlsx)" eylemi bağlandı.

NEDEN DEĞİŞTİ:
v0.7.9'da yer alan Excel'den ürün içe aktarma yeteneğini modern mimariyle birleştirerek, kataloğu körü körüne ezmeden önce kullanıcıya kuru çalıştırma (dry-run) önizlemesi ve onaylı atomik aktarım imkanı sunmak için.

KULLANICIYA ETKİSİ:
Kullanıcı istediği Excel tablosunu seçtiğinde kaç ürünün ekleneceğini, kaçının güncelleneceğini (hangi fiyat ve alanların değişeceğini), hangi satırların hatalı veya çakışan olduğunu net biçimde görür; "Onayla ve Kataloğa Aktar" düğmesine basana kadar veritabanına hiçbir şey yazılmaz.

TEST:
backend/tests/test_catalog_excel_import.py (5/5 PASS), backend pytest tam grup (339/339 PASS), test/widgets/catalog_import_preview_dialog_test.dart (PASS), flutter test tam grup (64/64 PASS), flutter analyze --no-pub lib test (0 issue), flutter build web --no-pub (PASS, 71.6s), flutter build windows --debug (PASS, 18.8s).

SONUÇ:
PASS (Tüm backend testleri, Flutter widget/birim testleri, statik analiz ve hem Web hem Windows derlemeleri eksiksiz doğrulandı)

COMMIT:
feat(catalog): TP-012F katalog excel ice aktarma ve onizleme destegi

---

TARİH/SAAT:
21.09.2026 19:10

GÖREV:
TP-012G — TCMB Kur Kalıcı Disk Önbelleği ve Çevrimdışı (Offline) Fallback Desteği

DOSYA:
backend/app/services/exchange_rate_service.py, backend/tests/test_exchange_rates_api.py, lib/models/exchange_rate_snapshot.dart, lib/core/storage.dart, lib/services/exchange_rate_service.dart, lib/screens/quotes/quote_form_screen.dart, test/services/exchange_rate_service_test.dart

FONKSİYON/BÖLÜM:
ExchangeRateService._save_persistent_cache, ExchangeRateService._load_persistent_cache, ExchangeRateService.get_rate, ExchangeRateSnapshot.toJson, ExchangeRateSnapshot.fromJson (stale desteği), Storage.getLastUsdTry, Storage.saveLastUsdTry, Storage.getLastEurTry, Storage.saveLastEurTry, ExchangeRateService.getUsdTry, ExchangeRateService.getEurTry, _QuoteFormScreenState._loadExchangeRate, _QuoteFormScreenState stale kur uyarı paneli

NE DEĞİŞTİ:
1. Backend katmanında (`backend/app/services/exchange_rate_service.py`):
   - Alınan ve doğrulanan her TCMB kur yanıtı atomik olarak `backend/app/data/last_exchange_rates.json` dosyasına kalıcı disk önbelleği olarak kaydedildi.
   - İnternet bağlantısı kesildiğinde veya TCMB sunucusu yanıt vermediğinde (cold-start / sunucu yeniden başlatılsa dahi) son doğrulanmış kur kaydı diskten okunarak `stale: True` ve `source: "TCMB (Kalıcı Önbellek)"` etiketiyle istemciye güvenle sunuldu.
   - Hiçbir kur kaydı bulunmadığı durumda sahte/uydurma kur üretilmedi, kesin olarak 503 (ExchangeRateUnavailable) dönülmeye devam edildi.
2. Flutter istemci katmanında (`lib/models/exchange_rate_snapshot.dart`, `lib/core/storage.dart`, `lib/services/exchange_rate_service.dart`):
   - `ExchangeRateSnapshot` modeline `stale` alanı ve `toJson` serileştiricisi eklendi.
   - `Storage` sınıfına `lastUsdTryKey` ve `lastEurTryKey` önbellekleme metotları eklendi.
   - `ExchangeRateService` test edilebilirlik için Dio istemci enjeksiyonu alacak şekilde genişletildi ve çevrimdışı durumda yerel depodaki son bilinen kuru `stale: true` ile sunacak güvenli yakalama katmanı kuruldu.
   - `QuoteFormScreen` formunda çevrimdışı veya bayat önbellek kuru kullanıldığında kullanıcıyı açıkça uyaran sarı bilgilendirme paneli (`Icons.cloud_off_rounded`, kur tarihiyle birlikte) eklendi.

NEDEN DEĞİŞTİ:
v0.7.9'da ve gerçek saha kullanımında internet kesintilerinde veya TCMB erişim aksaklıklarında teklif hazırlama sürecinin kilitlenmesini önlemek; uydurma kur üretmeden, kullanıcının son teyitli döviz kurlarını kullanarak teklif oluşturabilmesini ve kurun bayat olduğunu şeffafça görebilmesini sağlamak için.

KULLANICIYA ETKİSİ:
İnternet veya TCMB kapalı olsa bile kullanıcı teklif hazırlamaya kesintisiz devam edebilir. Ekranda "TCMB çevrimiçi bağlantısı kurulamadı. Son doğrulanmış önbellek kuru kullanılıyor (GG.AA.YYYY)" uyarısı belirir; böylece kullanıcı güncel olmayan kur kullanıldığının farkında olarak teklifini tamamlar veya isterse manuel günceller.

TEST:
backend/tests/test_exchange_rates_api.py (25/25 PASS), backend pytest tam grup (343/343 PASS), test/services/exchange_rate_service_test.dart (9/9 PASS), flutter test tam grup (73/73 PASS), flutter analyze --no-pub lib test (0 issue).

SONUÇ:
PASS (Tüm backend ve Flutter birim/entegrasyon testleri, statik analiz ve model serileştirmeleri eksiksiz doğrulandı)

COMMIT:
feat(exchange): TP-012G tcmb kur kalici onbellegi ve offline fallback

---

TARİH/SAAT:
21.09.2026 19:25

GÖREV:
DOCS — Protokol ve Aktarım Durumu Sadeleştirme / Çalışma Modeli Senkronizasyonu

DOSYA:
TEKLIF_PRO_DEVAM_PROTOKOLU.md, V079_AKTARIM_DURUMU.md

FONKSİYON/BÖLÜM:
Protokol Sürüm 2.1; Çalışma modeli, yetki sınırları ve aktif kontrol noktası; V079 durum tablosu ve kullanım yönergeleri

NE DEĞİŞTİ:
1. `TEKLIF_PRO_DEVAM_PROTOKOLU.md`: Yeni otonom çalışma modeline göre sadeleştirildi. Güneş'in görev süresince okuma, kodlama, test, analiz, derleme, yerel DB ve yerel commit işlemlerinde ara izin sormadan otonom çalışacağı; Polaris/Cenk denetiminin görev bitiminde rapor ve commitler üzerinden yapılacağı; Git push ve production işlemlerinin ayrı kontrol kapısı olduğu tescillendi. 700+ satırlık eski görev dökümü temizlenerek yalnızca son 3 görev özeti ve aktif kontrol noktası bırakıldı.
2. `V079_AKTARIM_DURUMU.md`: TP-012F ve TP-012G tamamlandığı için eski ve yeni durumların çakıştığı tekrarlı/çelişkili satırlar, eski "kalan iştir" ibareleri ve mükerrer kullanım maddeleri temizlendi; dosya yalın ve güncel hale getirildi.
3. Uygulama kodu, test dosyaları, backend veya Flutter kaynaklarına kesinlikle dokunulmadı.

NEDEN DEĞİŞTİ:
Polaris ve Cenk yönlendirmesi doğrultusunda dokümantasyon bütünlüğünü sağlamak ve token tüketimini optimize etmek için.

KULLANICIYA ETKİSİ:
Protokol ve aktarım takip belgeleri berrak, güncel ve çelişkisiz hale geldi.

TEST:
Markdown dokümantasyon incelemesi.

SONUÇ:
PASS (Dokümantasyon temizliği tamamlandı; kod değişikliği yapılmadı)

---

TARİH/SAAT:
21.09.2026 22:45

GÖREV:
TP-013A — Hızlı Teklif Windows Regresyonu ve Dialog RenderFlex Sonsuz Genişlik Hatası Düzeltmesi

DOSYA:
lib/screens/quotes/widgets/quick_quote_dialog.dart, test/widgets/quick_quote_dialog_test.dart, test/widgets/quick_quote_open_smoke_test.dart

FONKSİYON/BÖLÜM:
`QuickQuoteDialog.build()` alt buton satırı (`Row`), `FilledButton.icon` buton stili ve `Flexible` sarmalayıcısı.

NE DEĞİŞTİ:
1. `AppTheme.light` içindeki global `filledButtonTheme` tanımının `minimumSize: Size(double.infinity, 54)` zorlaması nedeniyle, `QuickQuoteDialog` alt eylem çubuğundaki `FilledButton.icon` bir `Row` içinde render edilirken oluşan `BoxConstraints forces an infinite width` RenderFlex layout kilitlenmesi ve çökmesi giderildi.
2. `FilledButton.icon` butonu `Flexible` ile sarıldı, butona yerel `styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10))` verilerek global sonsuz genişlik kuralı ezildi ve etiket metnine `overflow: TextOverflow.ellipsis` eklendi.
3. Test paketlerinde (`quick_quote_dialog_test.dart` ve `quick_quote_open_smoke_test.dart`) `MaterialApp` widget'ına `theme: AppTheme.light` eklendi; böylece uygulamanın gerçek global temasıyla birebir uyumluluk regresyon testlerine bağlandı.

NEDEN DEĞİŞTİ:
Kullanıcı Windows masaüstü uygulamasında Yeni Teklif ekranında Hızlı Teklif butonuna bastığında arka plan kararırken diyaloğun çizilememesi ve uygulamanın donuk kalması sorununu kökten çözmek için.

KULLANICIYA ETKİSİ:
Windows uygulamasında ve tüm platformlarda "Hızlı Teklif" butonuna basıldığında dialog anında ve sorunsuz şekilde ekranda görüntülenir; 1. ve 2. adım kontrolleri, hesaplama ve teklife ekleme akışı eksiksiz çalışır.

TEST:
flutter test test/widgets/quick_quote_dialog_test.dart (7/7 PASS), flutter test test/widgets/quick_quote_open_smoke_test.dart (1/1 PASS), backend pytest test_quick_quotes_api.py (48/48 PASS), flutter analyze (0 issue), flutter test tam grup (76/76 PASS), flutter build windows --debug (PASS).

SONUÇ:
PASS (Gerçek kök neden bulundu, testlerle ve Windows debug build ile doğrulandı. REAL_WINDOWS_ACCEPTANCE: PASS — Kullanıcı gerçek Windows masaüstü uygulamasında Yeni Teklif → Hızlı Teklif → Dialog → Hesapla → Teklife Ekle akışını başarıyla doğruladı).

COMMIT:
07e67ab fix(quotes): TP-013A quick quote dialog RenderFlex sonsuz genislik hatasini gider

---

TARİH/SAAT:
22.09.2026 00:20

GÖREV:
TP-013B — Hızlı Teklif Teknik Doğruluk / Hesap ve Ürün Eşleştirme (Güç Kaynağı, BNC/Jack Sarf, Dinamik HDD Hesabı)

DOSYA:
backend/tools/quick_quote_calculator.py, backend/app/schemas/quick_quote.py, backend/app/services/quick_quote_service.py, backend/tests/test_quick_quote_calculator.py, backend/tests/test_quick_quotes_api.py, lib/screens/quotes/widgets/quick_quote_dialog.dart

FONKSİYON/BÖLÜM:
1. `backend/tools/quick_quote_calculator.py`: `DiskSelectionResult`, `calculate_recommended_disk`, `calculate_analog_camera_power_supply_amperage`
2. `backend/app/schemas/quick_quote.py`: `QuickQuoteRequest.disk_capacity_tb` (opsiyonel / default None), `QuickQuoteSummary.disk_capacity_tb`
3. `backend/app/services/quick_quote_service.py`: `_build_camera_items`, `_compatible` (power_supply kesin donanım filtresi ve amperaj sıralaması; bnc ve power_jack karşılıklı dışlama; dinamik HDD seçim entegrasyonu)
4. `lib/screens/quotes/widgets/quick_quote_dialog.dart`: `disk_capacity_tb` başlangıç boş (otomatik hesaplama), etiket: "Disk kapasitesi (TB) — Boş: Otomatik", özet gösterimi: `${disk_capacity_tb} TB × ${disk_count} disk`
5. `backend/tests/test_quick_quote_calculator.py`: 7 yeni birim testi (farklı kamera ve gün kombinasyonları, katalog disk kapasiteleri sınırı, boş katalog durumu, manuel override, amperaj hesabı)
6. `backend/tests/test_quick_quotes_api.py`: 4 yeni uçtan uca regresyon testi (Kök neden A: Güç kaynağına kamera/okuyucu gelmemesi; Kök neden B: BNC ve Power Jack ayrımı ve net adet kuralı; Kök neden C: 1 TB / 4 TB / 6 TB / 8 TB dinamik katalog HDD seçimi ve 4 TB kör fallback olmaması)

NE DEĞİŞTİ:
1. KÖK NEDEN A (12 V Güç Kaynağı Yanlış Eşleşmesi):
   - Kamera ürünlerinin teknik açıklamasında geçen `"DC12V & PoE ... *power supply no included"` gibi besleme notları, `quick_quote_service.py` içindeki `12\s*v.*(?:guc kaynagi|power supply)` regex kuralını tetikliyordu ve negatif cihaz kontrolü bulunmadığı için kameralar (örn. Hikvision) ile UHF okuyucular güç kaynağı kalemi adayı olarak atanıyordu.
   - Düzeltme: `power_supply` rolü için sıkı teknik sınıf kontrolü getirildi (`guvenlik_sistemleri_sarf`, `cctv_kamera_sistemleri` altındaki güç kaynakları / adaptörler). Kesin negatif filtreleme eklendi (ürün adı veya açıklamasında kamera, uhf okuyucu, geçiş kontrol, kilit, switch vb. cihaz kimliği geçenler güç kaynağı olamaz). Yalnızca adaptör, güç kaynağı, smps, trafo ürünleri eşleştirildi. Ayrıca analog kamera sayısına göre gerekli minimum amperaj formülü ($I_{\text{min}} = \max(2.0, N \times 1.0\text{ A})$) getirilerek katalog ürünleri uygun akım kapasitesine göre önceliklendirildi.
2. KÖK NEDEN B (BNC ve Power Jack Mükerrerliği ve Sarf Adetleri):
   - Katalogda "BNC'Lİ POWER JACK" hibrit kablo tipi ürünler bulunmaktaydı ve hem `bnc` hem de `power_jack` rollerine aynı anda aday oluyordu. Bu durum mükerrer konnektör ve uyuşmayan adetlere yol açıyordu.
   - Düzeltme: BNC ve Power Jack rolleri birbirini kesin olarak dışlayacak şekilde ayrıştırıldı. `bnc` rolü saf BNC konnektörlerini (Katalog ID 408, 409) seçerken jack içeren ürünleri eledi; `power_jack` rolü ise saf Power Jack ürünlerini (Katalog ID 440) seçerken BNC içeren ürünleri eledi. Net mühendislik adet kuralı uygulandı: BNC adedi = Kamera sayısı × 2; Power Jack adedi = Kamera sayısı × 1.
3. KÖK NEDEN C (Sabit 4 TB HDD Donması ve Dinamik Kapasite Hesabı):
   - `QuickQuoteRequest` şemasında `disk_capacity_tb` zorunlu ve varsayılan olarak 4 TB tanımlıydı. Arayüzde de `disk_capacity_tb` varsayılan olarak "4" gönderiliyordu. `quick_quote_service.py` içinde `_compatible` fonksiyonu `capacity == request.disk_capacity_tb` katı filtresi uyguladığı için, formül arka planda farklı TB ihtiyacı hesaplasa dahi katalog araması körlemesine yalnızca 4 TB diskleri getiriyordu; 1 TB, 2 TB, 6 TB, 8 TB diskler görünmüyordu.
   - Düzeltme:
     - `calculate_recommended_disk(storage_tb, catalog_disk_capacities)` saf hesaplama algoritması yazıldı.
     - Depolama hesabı zinciri: `kamera sayısı × bitrate × (kayıt günü × 0.75 etkin gün) × kayıt oranı / 8 / 1024 × 1.15 (%15 güvenlik payı)`.
     - Katalogdaki mevcut disk kapasiteleri (1 TB, 2 TB, 4 TB, 6 TB, 8 TB) dinamik olarak taranır. Gerekli TB'yi karşılayan en uygun tek disk seçilir ($D \ge \text{required\_storage\_tb}$). Eğer gereksinim en büyük diskten fazlaysa minimum disk adedi hesaplanır ($N = \lceil \text{TB} / \max \rceil$).
     - Katalogda eşleşen disk yoksa ASLA sessizce 4 TB'ye fallback yapılmaz; hesaplanan net TB ihtiyacı teklif satırında gösterilir, aday listesi boş döner ve şeffaf teknik uyarı mesajı üretilir.
     - Kullanıcı arayüzünde varsayılan değer boş (Otomatik) yapıldı; kullanıcı isterse manuel TB girebilir, boş bıraktığında sistem matematiksel ve katalog bazlı dinamik kapasiteyi otomatik atar.

NEDEN DEĞİŞTİ:
Polaris TP-013B görevi kapsamında Hızlı Teklif çıktısının teknik, elektriksel ve mühendislik doğruluğunu güvenceye almak; analog CCTV tekliflerinde kamera ürünlerinin adaptör olarak önerilmesini, BNC/jack mükerrerliğini ve 4 TB disk kilitlenmesini kökten çözmek için.

KULLANICIYA ETKİSİ:
1. Analog kamera hızlı teklifinde 12V güç kaynağı kalemi olarak kesinlikle kameralar veya okuyucular değil, sistemin akım ihtiyacına tam yeten gerçek 12V adaptörler/güç kaynakları gelir.
2. Kamera başına tam 2 adet BNC ve 1 adet Power Jack sarf kalemi temiz ve bağımsız olarak listelenir.
3. Kamera adedi ve gün sayısı değiştirildiğinde disk kapasitesi dinamik ve gerçekçi olarak değişir (örn. 1 kamera 7 gün -> 1 TB; 4 kamera 30 gün -> 4 TB; 8 kamera 30 gün -> 6 TB; 16 kamera 30 gün -> 8 TB × 2 disk).

TEST:
- `backend/tests/test_quick_quote_calculator.py`: 31/31 PASS (7 yeni birim testi)
- `backend/tests/test_quick_quotes_api.py`: 52/52 PASS (4 yeni regresyon testi)
- Backend tam test grubu: 354/354 PASS (0 hata, 0 fail)
- Flutter tam test grubu: 76/76 PASS (0 hata)
- `flutter analyze`: 0 issue (temiz)
- `flutter build windows --debug`: başarılı (`build/windows/x64/runner/Debug/teklif_pro.exe`)

SONUÇ:
PASS (Tüm teknik doğruluk kuralları uygulandı, regresyon testleri yazıldı, tüm testler yeşil ve Windows debug binary güncellendi).


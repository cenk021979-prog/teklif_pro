# Güde Teklif v0.7.9 → Flutter aktarım durumu

Güncelleme: 21.09.2026. Çalışma kökü: `E:\teklif_pro`.
Kullanıcının kapsamı tüm modüllerdir. Aşağıdaki işlevler taşınmıştır;
referans uygulamayla birebir özellik eşitliği henüz tamamlanmamıştır.
`GudeTeklif_v0_7_9_paket` salt-okuma referans olarak korunmuştur.

## Tamamlanan ve doğrulanan bölüm

| Bölüm | Kullanılabilir davranış |
| --- | --- |
| Katalog | Türkçe harflerden bağımsız çok sözcüklü arama; tedarikçi/eşleştirme kodu araması; görsel, temsili etiketi, liste fiyatı ve kısa açıklama. |
| Hızlı teklif | Analog/IP kamera, 2 kablolu/IP/SIP interkom, kablolu/kablosuz alarm, adresli/konvansiyonel yangın için dokuz sistem akışı. Aktif katalogdan aday seçimi ve normal teklife satır ekleme. |
| Kamera hesabı | Kayıt günü × 0,75; %15 disk payı; %25 ağ payı; kanal, SATA, bilinen disk başına TB ve bant genişliği kontrolü; PoE uç portu hesabı; kablo ve sarf miktarları. |
| Dövizli teklif | Aynı teklifte USD/EUR/TRY; özgün liste/net fiyatı, iskonto ve döviz toplamları; kayıtlı USD/TRY ve EUR/TRY tarih/kaynak bilgisi. USD genel toplamı tüm kalemlerin USD karşılığıdır. |
| Teklif düzenleme | Satır sırası, satır bazında ve toplu iskonto. Liste fiyatı/iskonto/net fiyat teklif ve revizyon kaydında korunur. |
| Kaydedilmiş şablonlar | Teklif kalemlerini şablon kaydetme; yeniden açarken güncel katalog fiyatını alma; önizleme, ad değiştirme, silme. |
| Fiyat karşılaştırma | En fazla altı eski teklifin aynı SKU/birim satırlarında miktar, iskonto ve net fiyat karşılaştırması. Proje teklifleri varsayılan olarak hariç. |
| Projeler | Müşteri projesi oluşturma/düzenleme/arşivleme; mevcut alt teklifleri bağlama/ayırma/sıralama; kayıtlı USD/TL toplamlarını birleştirme. |
| Servis ve ziyaret | Mevcut Flutter ekranlarının eksik CRUD API'leri; müşteri ilişkisi, malzeme/işçilik/KDV hesapları ve müşteri bilgisi kaydı. |
| Fatura | CRUD ve tekliften fatura; aynı teklif için tekrarlanan istekte aynı fatura döner. |
| Muhasebe | Ücretli/ücretsiz/garanti/bakım/sözleşme servis ayrımı; tamamlanan servisin tek seferlik muhasebe onayı; ücretsiz türlerde borç oluşturulmaz. Onaylanan servis değiştirilemez. |
| Cari takip | TRY/USD/EUR ayrı bakiye, cari hareketler, tekrarlanan isteğe karşı korumalı tahsilat; tedarikçi faturası ve ödendi takibi. |
| Kurlar | TCMB BanknoteSelling/Unit ile USD/TRY ve EUR/TRY; yayın tarihi, zaman aşımı, son başarılı kur ve yenileme hatası bilgisi. |
| Proje belgesi / proforma | Aktif alt tekliflerin sıralı, kayıtlı müşteri/fiyat/kur bilgileriyle birleşik proje PDF; Teklif/Proforma seçimi, üç stil, indirme ve yazdırma. Proforma ayrı bir veritabanı kaydı oluşturmaz. |
| PDF | Sade/Kurumsal/Teknik stillerde özgün satır para birimi, ayrı döviz toplamları ve EUR kuru; toplam alanındaki taşma düzeltildi. |
| Excel Çıktısı | Standart OpenXML (.xlsx); çoklu döviz satırları (USD/EUR/TRY), liste fiyatı, iskonto, KDV ve teklif koşulları; Web'de indirme, Windows'ta İndirilenler klasörüne kaydetme ve açma. |
| Katalog Excel / Şablon | Tüm kataloğu veya filtrelenmiş ürünleri OpenXML (.xlsx) tablosu olarak dışa aktarma; 19 sütunlu zengin biçimlendirme; v0.7.9 standart ürün aktarım şablonunu (örnek satır ve talimat notuyla) indirme; Web'de doğrudan indirme, Windows'ta İndirilenler klasörüne kaydetme ve açma. |
| Katalog Excel İçe Aktarma / Önizleme | Standart OpenXML (.xlsx) sayfalarından ürün aktarımı; satırları dry-run ile EKLENECEK, GÜNCELLENECEK, ATLANACAK, HATALI ve ÇAKIŞAN olarak sınıflandırma; değişen fiyat ve alanları listeleme; onaylı tek atomik transaction ile veritabanına aktarma; zengin Flutter modal diyaloğu. |
| Kur Kalıcı Önbelleği / Offline Fallback | TCMB kurunun JSON disk önbelleğine (`backend/app/data/last_exchange_rates.json`) atomik kaydı; ağ/TCMB kesintisinde (cold-start dahil) son doğrulanmış kurun `stale: true` ve `TCMB (Kalıcı Önbellek)` ile sunulması; Flutter yerel çevrimdışı fallback önbelleği; teklif formunda tarihli çevrimdışı uyarı paneli; sahte kur üretilmemesi. |

Dokuz sistem türü, referans paketteki dokuz kaydedilmiş JSON şablonuyla aynı şey değildir.
Kaydedilmiş eski JSON şablonları bu çalışmada topluca içe aktarılmadı.

## Kullanım

- Teklif kalemi → **Para Birimi** (USD/EUR/TRY). EUR kalemleri için EUR/TRY kuru, tarihi ve kaynağı saklanır. Para birimini elle değiştirmek girilen tutarı dönüştürmez.
- Yeni teklif → **Hızlı Teklif**, **Şablondan Ekle**, **Şablon Kaydet**, **Toplu İskonto**. Çevrimdışı kur kullanıldığında formun üstünde sarı uyarı paneli belirir.
- Menü → **Projeler**, **Muhasebe**, **Fiyat Karşılaştırma**.
- Proje ayrıntısı → **Proje PDF / Proforma**; önizlemede **Teklif/Proforma**, stil, **İndir**, **Yazdır**. Tek teklif önizlemesinde de belge türü seçilebilir.
- Teklif ayrıntısı → **Excel Çıktısı**; Web'de indirme, Windows'ta İndirilenler klasörüne kaydetme ve açma.
- Ürün kataloğu → Sağ üst menüden **Kataloğu Excel'e Aktar**, **Excel'den Ürün Aktar (.xlsx)**, **Filtrelenenleri Excel'e Aktar** veya **Excel Aktarım Şablonu İndir**.
- Servis formu → **Ücret durumu**. Tamamlanan servisler Muhasebe → Servisten Gelenler'de görünür.
- Web çıktısı `build/web` altında üretildi. Backend uygulamasını yeniden başlatmak gerekir.

## Doğrulama ve yerel veri

TP-012G kapanışı: 73 Flutter testi (katalog arama, Excel servisleri, içe aktarma önizlemesi, kur kalıcı önbelleği, PDF ve modeller), flutter analyze lib test (0 hata), Flutter web derlemesi (build/web), Windows debug derlemesi (teklif_pro.exe) ve backend pytest tam grubu (343/343) başarılı.

- Backend test grubu: **343 test başarılı** (test_exchange_rates_api, test_catalog_excel_import, test_quotes_api, test_quick_quotes_api, test_accounting_api, test_projects_api vb.); yalnız mevcut Starlette/anyio kullanımdan kaldırma uyarısı.
- Flutter test grubu: **73 test başarılı**; katalog arama, ürün ve teklif Excel dışa/içe aktarımı, döviz kurları ve çevrimdışı fallback, proje belgeleri dahil.
- `dart analyze lib test`: temiz (0 issue).
- `flutter build web --no-pub`: başarılı.
- `flutter build windows --debug`: başarılı.
- Veritabanı bütünlüğü korundu; bu adımda şema değişikliği veya migration gerekmedi.
- Ürün sayısı **648** olarak korundu.

## Bilinen sınırlar ve kalan sıra

1. **Döviz desteği tamamlandı (TP-012B & TP-012G):** USD/EUR/TRY satırları, kur kayıtları, kalıcı disk önbelleği, çevrimdışı (offline) fallback, revizyon, şablon, hızlı teklif, karşılaştırma ve PDF bağlantıları çalışır. Fatura TRY düzenlenir; teklifin saklanan TL tutarını kullanır. Proje toplamları kayıtlı TL ve USD karşılıklarını toplar. USD/EUR/TRY dışındaki dövizler bu kapsamda desteklenmez.
2. **Belge kapsamının kalanı:** Birleşik proje PDF ve proforma PDF türü tamamlandı (TP-012C). Teklif Excel çıktısı tamamlandı (TP-012D). Bağımsız numaralı/kalıcı proforma kaydı, PDF ürün görselleri, ekler ve satıcıya özel belge tercihleri kalan işlerdir.
3. **Katalog aktarımı araçları:** Katalog Excel dışa aktarımı ve v0.7.9 aktarım şablonu indirme tamamlandı (TP-012E). Excel'den önizlemeli içe aktarım tamamlandı (TP-012F). PDF'den kontrollü Excel taslağı ve ürün fiyat geçmişi ekranları kalan işlerdir. Mevcut katalog içe aktarma araçları korunur.
4. **Servis mobil ayrıntıları:** Fotoğraf/imza ekleme, görevden servis dönüşümü ve aylık takvim ekranı kalan işlerdir.
5. **Yetkiler ve ticari kontroller:** Referans uygulamanın tam rol matrisi, kategori iskonto uyarı/azami sınırları, stok hareketi ve maliyet/marj akışları henüz taşınmadı. Mevcut kimlik doğrulama korunmuştur; yeni modüller ayrıca rol kapsamı doğrulaması gerektirir.
6. **Teknik seçim ayrıntıları:** HDD kapasitesi kullanıcı tarafından seçilir; adayların bilinen özellikleri filtrelenir. Bütün katalog için otomatik en ucuz disk kombinasyonu ve teknik özellik doğrulaması tamamlanmış sayılmaz.
7. **Kur önbelleği tamamlandı (TP-012G):** Hem backend (`last_exchange_rates.json`) hem Flutter (`Storage`) seviyesinde kalıcı önbellek ve çevrimdışı fallback mekanizması devreye alındı.
8. **Platform doğrulaması:** Web derlendi ve küçük ekran widget testleri geçti. Windows native debug derlemesi ve yerel backend smoke testi doğrulandı. Android paketleme ve gerçek cihaz saha testi yapılmadı.

## Devam noktası

**TP-012E, TP-012F ve TP-012G tamamlandı ve doğrulandı.** Katalog Excel dışa/içe aktarımı, önizleme ve TCMB kur kalıcı disk önbelleği / offline fallback özellikleri tamamlandı.
Git push yapılmadı. GitHub'a gönderim Polaris/Cenk kontrol kapısında kalacak.


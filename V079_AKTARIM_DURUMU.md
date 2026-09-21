# Güde Teklif v0.7.9 → Flutter Aktarım Durumu

Güncelleme: 21.09.2026. Çalışma kökü: `E:\teklif_pro`.
Kullanıcının kapsamı tüm modüllerdir. Aşağıdaki işlevler taşınmıştır;
referans uygulamayla birebir özellik eşitliği henüz tamamlanmamıştır.
`GudeTeklif_v0_7_9_paket` salt-okuma referans olarak korunmuştur.

## Tamamlanan ve Doğrulanan Bölümler

| Bölüm | Kullanılabilir Davranış |
| :--- | :--- |
| Katalog | Türkçe harflerden bağımsız çok sözcüklü arama; tedarikçi/eşleştirme kodu araması; görsel, temsili etiketi, liste fiyatı ve kısa açıklama. |
| Hızlı teklif (TP-013A & TP-013B) | Analog/IP kamera, 2 kablolu/IP/SIP interkom, kablolu/kablosuz alarm, adresli/konvansiyonel yangın için dokuz sistem akışı. Aktif katalogdan aday seçimi ve normal teklife satır ekleme. Windows ve küçük ekranlarda theme RenderFlex sonsuz genişlik çökmesi giderildi (TP-013A). 12V güç kaynağı kalemi için katı negatif cihaz filtresi ve amperaj sıralaması getirildi; BNC ve Power Jack sarf kalemleri net adet kuralıyla ayrıştırıldı; kamera ve gün bazlı dinamik katalog HDD kapasitesi seçimi uygulandı (TP-013B). Gerçek Windows kabul testi: PASS. |
| Kamera hesabı | Kayıt günü × 0,75; %15 disk payı; %25 ağ payı; kanal, SATA, katalogdaki gerçek disk kapasiteleri (1 TB, 2 TB, 4 TB, 6 TB, 8 TB) arasından dinamik optimum disk seçimi; PoE uç portu hesabı; kamera başına 2× BNC ve 1× Power Jack sarf miktarları. |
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
| Excel Çıktısı (TP-012D) | Standart OpenXML (.xlsx); çoklu döviz satırları (USD/EUR/TRY), liste fiyatı, iskonto, KDV ve teklif koşulları; Web'de indirme, Windows'ta İndirilenler klasörüne kaydetme ve açma. |
| Katalog Excel / Şablon (TP-012E) | Tüm kataloğu veya filtrelenmiş ürünleri OpenXML (.xlsx) tablosu olarak dışa aktarma; 19 sütunlu zengin biçimlendirme; v0.7.9 standart ürün aktarım şablonunu (örnek satır ve talimat notuyla) indirme; Web'de doğrudan indirme, Windows'ta İndirilenler klasörüne kaydetme ve açma. |
| Katalog Excel İçe Aktarma / Önizleme (TP-012F) | Standart OpenXML (.xlsx) sayfalarından ürün aktarımı; satırları dry-run ile EKLENECEK, GÜNCELLENECEK, ATLANACAK, HATALI ve ÇAKIŞAN olarak sınıflandırma; değişen fiyat ve alanları listeleme; onaylı tek atomik transaction ile veritabanına aktarma; zengin Flutter modal diyaloğu. |
| Kur Kalıcı Önbelleği / Offline Fallback (TP-012G) | TCMB kurunun JSON disk önbelleğine (`backend/app/data/last_exchange_rates.json`) atomik kaydı; ağ/TCMB kesintisinde (cold-start dahil) son doğrulanmış kurun `stale: true` ve `TCMB (Kalıcı Önbellek)` ile sunulması; Flutter yerel çevrimdışı fallback önbelleği; teklif formunda tarihli çevrimdışı uyarı paneli; sahte kur üretilmemesi. |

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

## Doğrulama ve Yerel Veri

- Backend test grubu: **354 test başarılı** (0 hata, %100 yeşil).
- Flutter test grubu: **76 test başarılı** (0 hata).
- `flutter analyze`: temiz (0 issue).
- `flutter build web --no-pub`: başarılı (`build/web`).
- `flutter build windows --debug`: başarılı (`build/windows/x64/runner/Debug/teklif_pro.exe`).
- Gerçek HTTP Health: `127.0.0.1:8055/api/v1/health` status=ok doğrulandı.
- REAL_WINDOWS_ACCEPTANCE: **PASS** (Kullanıcı tarafından gerçek Windows uygulamasında doğrulandı).
- Veritabanı bütünlüğü korundu; şema değişikliği veya migration gerekmedi.
- Ürün sayısı **648** olarak korundu.

## Bilinen Sınırlar ve Kalan Sıra

1. **Döviz desteği ve kur önbelleği tamamlandı (TP-012B ve TP-012G):** USD/EUR/TRY satırları, kur kayıtları, kalıcı disk önbelleği, çevrimdışı (offline) fallback, revizyon, şablon, hızlı teklif, karşılaştırma ve PDF bağlantıları çalışır. Fatura TRY düzenlenir; teklifin saklanan TL tutarını kullanır. Proje toplamları kayıtlı TL ve USD karşılıklarını toplar. USD/EUR/TRY dışındaki dövizler bu kapsamda desteklenmez.
2. **Belge kapsamının kalanı:** Birleşik proje PDF ve proforma PDF türü tamamlandı (TP-012C). Teklif Excel çıktısı tamamlandı (TP-012D). Bağımsız numaralı/kalıcı proforma kaydı, PDF ürün görselleri, ekler ve satıcıya özel belge tercihleri kalan işlerdir.
3. **Katalog aktarımı araçları:** Katalog Excel dışa aktarımı ve v0.7.9 aktarım şablonu indirme tamamlandı (TP-012E). Excel'den önizlemeli içe aktarım tamamlandı (TP-012F). PDF'den kontrollü Excel taslağı ve ürün fiyat geçmişi ekranları kalan işlerdir. Mevcut katalog içe aktarma araçları korunur.
4. **Servis mobil ayrıntıları:** Fotoğraf/imza ekleme, görevden servis dönüşümü ve aylık takvim ekranı kalan işlerdir.
5. **Yetkiler ve ticari kontroller:** Referans uygulamanın tam rol matrisi, kategori iskonto uyarı/azami sınırları, stok hareketi ve maliyet/marj akışları henüz taşınmadı. Mevcut kimlik doğrulama korunmuştur; yeni modüller ayrıca rol kapsamı doğrulaması gerektirir.
6. **Teknik seçim ayrıntıları:** TP-013B ile HDD kapasitesi kamera, bitrate, gün ve kayıt oranına göre dinamik hesaplanır ve katalogdaki mevcut disklerle (1 TB, 2 TB, 4 TB, 6 TB, 8 TB) otomatik eşleştirilir. İstenirse kullanıcı manuel kapasite belirtebilir.
7. **Platform doğrulaması:** Web derlendi ve küçük ekran widget testleri geçti. Windows native debug derlemesi ve yerel backend smoke testi doğrulandı. Android paketleme ve gerçek cihaz saha testi yapılmadı.

## Devam Noktası

**TP-013A ve TP-013B tamamlandı ve doğrulandı.** Hızlı Teklif Windows dialog çökmesi giderildi; 12V güç kaynağı ürün eşleşmesi, BNC/jack sarf kalemleri ve dinamik HDD kapasite hesaplama algoritması tamamlandı.
Git push yapılmadı. GitHub'a gönderim Polaris/Cenk kontrol kapısında kalacak.

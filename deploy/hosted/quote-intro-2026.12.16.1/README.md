# Teklif Pro web • 2026.12.16.1

Güde çalışma alanında kayıtlı bir satış teklifini açın. Çıktı ekranından **Tanıtım** düğmesini seçin. **İlk sayfaya ekle** seçeneğini işaretleyin. Yan yana veya alt alta düzeni ve tanıtmak istediğiniz ek hizmeti seçin. Üst yazıyı, ürünleri ve bağlantıları düzenleyin. **Uygula** ile aynı önizlemede sonucu inceleyin. Tanıtım başlığındaki bağlantı bilgi sayfasına veya e-posta düzenleyicisine gider. Kendiliğinden mesaj göndermez.

- Yedi ek hizmetten biri seçilebilir veya reklam kapatılabilir. Öneri, firma adı ve teklif içeriğine göre yapılır. Satıcı seçimden ve metinden sorumludur. Metinde açıkça görülen mevcut hizmetler için seçim devre dışı bırakılır.
- Üç uygun ürünle başlanır. Satıcı daha fazla ürün seçebilir. Miktarlar gerçek teklif satırlarından alınır. Tanıtımda fiyat üretilmez. Esas fiyatlar takip eden teklif sayfalarındadır. Proforma ve proje raporlarında kapak yoktur.
- Hatırlama isteğe bağlıdır. Tarayıcıda hazırlayan, teklif kimliği, revizyon ve son değişiklik tarihine göre tercihler ve metin farkları tutulur. Paylaşılan cihazlarda işaretlemeyin. Kaldırmak için işareti kaldırıp Uygula seçin. Sunucu kaydı, sunucudan e-posta, Windows istemcisi ve mevcut veritabanı değişmez.
- Tanıtımda tanınan ürün görselleri yerel paket içindedir. Diğer ürünlerde mevcut katalog küçük resmi kullanılır. Kullanıcı HTTPS bağlantısını değiştirebilir. Görsel için harici istek yapılmaz. Mevcut ürün fotoğrafı seçimi de gözetilir.
- Ürün görselleri önceki tekliflerde kullanılan Makim T250 ECO, T150 MSWG ve SC500, Hikvision DS-2CD1643G2-LIZSU ve Omada EAP650 kaynaklarıdır. Ürün sayfaları library.js içindedir.

## Derleme

Bu dizinde Python 3.11+, Dart 3.13.7 ve mevcut forms-2026.12.15.3 sürümü ile çalışın. Çıktı ve renderer klasörlerini deponun dışında oluşturun. WEB, 2026.12.15.3 dağıtımının web dizinidir. Dart çıktısı ve dört web dosyası derlemeden üretilir. Yalnız bu dosyalar ile yeni web manifesti ve sürüm bilgisi yayımlanır. Önceki JS sürümleri korunur.

```
python prepare.py /tmp/renderer
(cd /tmp/renderer && dart pub get --offline && dart compile js -O2 --no-source-maps -o ../intro-render-v10.js render.dart)
python build.py WEB /tmp/intro-render-v10.js /tmp/out
```

test.cjs çevrimdışı Windows Edge testi için PW_MODULE ile Playwright yolunu kullanır. İlk parametre örnek Flutter web kabuğu, ikinci parametre out/main.dart.js, üçüncü parametre yerel SC500 test görselidir. Testte web kökünün gude-quote-logo-v7.png dosyasını out dizinine koyun. Testi boş bir çalışma klasöründe başlatın. check.py parametre olarak o klasörü alır. PDF kontrolleri için pypdf ve pypdfium2 gerekir.

Mevcut web paketinin özeti değişmişse build.py birleştirmeyi durdurur. Yeni temel sürüme göre yamayı uyarlayıp yeniden test edin. Backend bu dağıtımda 2026.12.15.3 kalır.
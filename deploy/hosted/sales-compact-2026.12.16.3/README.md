# Satış formu · Web 2026.12.16.3

API 2026.12.16.2 ile çalışır. Veritabanı, yetki ve kayıt kuralları değişmedi. Canlı web uygulaması yerel Flutter istemcisinden farklıdır. Bu paket 2026.12.16.2 sürümüne uygulanır. Derleme girdi özetini ve yama noktalarını doğrular. Ana paketin üzerine derlemeyin.

## Kullanım

- Geniş ekranda miktar ve fiyat aynı satırdadır. Ürün seçiminden sonra Enter veya Tab ile miktardan fiyata geçilir. Detay düğmesiyle birim, açıklama, kod, para birimi, KDV ve satır iskontosu açılır. Yerel Flutter masaüstünde Diğer → Kompakt seçilebilir.
- Toplu iskonto yalnız eşleşen stoklu ürünlere uygulanır. Hizmetler ve serbest satırlar korunur. Hizmet sözcüğü taşıyan stoklu ürünler de tedbiren elle fiyatlandırılır. Son toplu indirim veya silme form kapanana kadar geri alınabilir. Sonradan farklı indirim girilen satırın oranı korunur.
- Web formu mevcut müşteri ve teklif kurları için fiyat aralığını mevcut oturumla alır. Aynı anahtarda bir dakika boyunca tekrar istek yapmaz. Aynı anda en çok dört kontrol çalışır. Net birim fiyat KDV hariç karşılaştırılır. Eksik kur veya aralık halinde sunucu kararı beklenir. Sınırlar ve kayıt yetkisi sunucuda uygulanmaya devam eder.
- Müşteri Excel dosyasında net fiyat ve tutar bulunur. İskonto ve liste fiyatı yazılmaz. Müşteriye açık serbest metinler olduğu gibi kalır.

## Tekrar üretme

1. Bu klasörde `python -B build.py WEB_16_2 OUT` çalıştırın. Çıktıdaki main.dart.js özetini candidate.sha256 ile karşılaştırın. Test için index.html, gude-quote-logo-v7.png, quote-print-render-v10.js ve quote-print-data-v11.js dosyalarını taban sürümden OUT içine alın.
2. `node rules.test.cjs` ile iskonto ve fiyat sınırı denetimlerini çalıştırın.
3. Windows, Edge ve Playwright ile boş bir klasörde `node PAKET/test.cjs FLUTTER_WEB OUT/main.dart.js SC500_JPG` çalıştırın. Yeni boş klasörde SALES_ONLY=1 ile yineleyin. Önceki quote-images-v11 tarayıcı ve PDF testlerini de aynı çıktıyla çalıştırın. Trafik yerel örneklerle karşılanır.
4. Yalnız web sürümünü yayınlayın. WEB_VERSION ve WEB_MANIFEST.json güncellenir. Önceki web sürümüne dönüş aynı API ile mümkündür. 4C için docs/Opsiyon-Kesif-Tanitim.md araştırma notudur.

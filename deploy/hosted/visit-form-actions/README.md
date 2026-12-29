# Teklif Pro Web 2026.12.29.1

Servis ana sayfasındaki üç işlem yeni servis formunun firma kartına taşındı. Mevcut servis düzenleme, planlı servis listesi, müşteri arama ve satış ana sayfası korunur. Fiş yükleme, önceki gibi bölüm adına muhasebeye taslak gönderir. Servis kaydetmez ve belgeyi otomatik olarak iş emrine bağlamaz.

Yeni formdan plan açıldığında form gezinme geçmişinde tutulur. Geri dönüldüğünde veya plan kaydedildiğinde, açık form varsa aynı forma dönülür. Doğrudan plan oluşturma ekranının listeye dönüşü değişmez.

## Doğrulama

1. 2026.12.28.4 web klasörünün etkin olmayan kopyasını 2026.12.29.1 adıyla oluşturun. `python build.py <eski>/main.dart.js <yeni>/main.dart.js <commit>` çalıştırın. Girdi özeti ve tekil değişiklik noktaları doğrulanır.
2. `node --check <yeni>/main.dart.js` ve `node test_web.cjs <web-klasörü> <yeni>/main.dart.js` çalıştırın. Playwright için PW_MODULE ve Edge için EDGE_PATH kullanılabilir. Testler sentetik verilerle çevrimdışı çalışır.
3. Beklenen main.dart.js SHA-256 değeri `52057d6473cdfc14d9e7bbbe1af362eda9689d9a1d9549000c80dcd680017d57`. Yeni web klasörünü etkinleştirdikten sonra dışarıdan bu özeti doğrulayın. Geri almak için web bağlantısını 2026.12.28.4 sürümüne döndürün. API ve veritabanı değişmez.

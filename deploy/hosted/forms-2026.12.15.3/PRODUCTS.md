# Teklif çıktısında ürün görselleri

Kayıtlı teklifin Çıktı ekranında katalog fotoğrafı bulunan her satır başlangıçta seçilidir. Ürün görselleri düğmesi yalnızca fotoğraf yüklenebildiyse görünür. Düzenlenen seçim, aynı ekran açıkken tüm stiller, KDV, Teklif ve Proforma için ortak kullanılır. Önizleme, indirme ve yazdırma aynı PDF baytlarını kullanır. Ekran tekrar açıldığında seçim sıfırlanır. Teklif kaydı ve revizyonları değişmez.

Önce stok kodu, sonra benzersiz model kodu eşleştirilir. Model kodunun nasıl üretildiğini Flutter ve PDF modülünün kullandığı Product.presentationCode belirler. Her kalem bağımsız seçilir. Teknik stilde fotoğraf teknik açıklama bölümüne bir kez eklenir. Diğer iki stilde ürün hücresinde görünür.

Web için yalnız yerleşik katalog dosyaları kullanılır. Dış bağlantılara istek yapılmaz. Bir varlık en fazla 5 MB kabul edilir. Görsel, en uzun kenarı 160 piksel olacak şekilde küçültülür. Aynı dosya bir kez yüklenir. Katalog ve fotoğraf istekleri 12 saniye sonra sonlandırılır, yüklenemeyen görseller için alan ayrılmaz.

## Web derlemesi

Mevcut sürümün UTF-8 main.dart.js metnine patch_products.py içindeki patch_products(source) uygulanır. HTML'de quote-print-data-v8.js yerine quote-print-data-v9.js yüklenir. Dart SDK 3.13.7 ile bu dizinden PDF modülünü derleyin.

```
cd renderer
dart pub get --offline
dart compile js -O2 --no-source-maps -o ../quote-print-render-v9.js render.dart
```

Web köküne quote-print-data-v9.js ve quote-print-render-v9.js ekleyin. Önceki sürümün dosyaları önbellekteki istemciler için tutulur.

## Çevrimdışı doğrulama

PowerShell oturumunda PW_MODULE değişkeni Playwright yolunu göstermelidir. Test Windows Edge ve Python pypdf kullanır. Test betiklerini, veri modülünü ve derlenen PDF modülünü aynı klasörde tutun. Komutları temiz bir geçici çıktı klasöründe çalıştırın. Web tabanı index.html, Flutter dosyaları, CanvasKit ve yazı tiplerini içermelidir.

```
node <dizin>/test_products.cjs <web-tabani> <yamali-main.dart.js> <ornek.jpg>
python <dizin>/test_products_pdf.py
```

- [ ] Aynı görselli ürünü iki kez ve görselsiz bir hizmeti bir kez ekleyin. Çıktıda iki fotoğraf seçili gelmeli ve hizmette boş kutu oluşmamalı.
- [ ] Yalnız ikinci fotoğrafı kaldırın. Stil ve KDV seçimini değiştirip PDF'yi indirin ve yazdırın. Birinci ürünün fotoğrafı tüm çıktılarda kalmalı ve ikinci fotoğraf gizlenmeli.
- [ ] Tüm görselleri kaldırıp ardından çıktı ekranını yeniden açın. Görseli olan tüm satırlar yeniden seçili gelmeli.

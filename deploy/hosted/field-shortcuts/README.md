# Teklif Pro Web 2026.12.29.2

Servis kartındaki başlık yeni formu, bağımsız düğmeler fiş ve fatura yükleme, fiyat karşılaştırma ve planlı servis ekranlarını açar. Form içindeki bağlantılar korunur. Servis ve satış sayfalarında Saha düğmesi, yetkiye göre yeni servis, fiş yükleme ve yeni teklif seçeneklerini sunar.

- Telefon ana ekranı için /saha.html adresini açıp ana ekrana ekleyin. Bu giriş ayrı bir web uygulaması simgesi sağlar. Normal açılış sayfası değişmez.
- Uygulama kısayolları /?hizli=servis, /?hizli=fis ve /?hizli=teklif adreslerini kullanır. İşletim sistemine göre uzun basma desteği değişir. Kısayollar oturum ve rol kontrollerini kullanır, dosya seçimini veya gönderimi kendiliğinden yapmaz.
- /saha.html dosyası mevcut başlatma sayfasından türetilir. Başlatma dosyaları değiştiğinde bu sayfayı da güncelleyin.

## Yayın

2026.12.29.1 sürümünün kopyasında `python build.py <eski>/main.dart.js <yeni>/main.dart.js <commit>` çalıştırın. Yeni dizin 2026.12.29.2 olmalıdır. Derleyici web paketi, index.html ve manifest.json özetlerini kontrol eder. Yeni main.dart.js SHA-256 değeri `fd89e5e481c475fc22f5a58ca249f223ea958cbf2021e8fdc6b992448119d34f`. PNG dosyaları icons.cjs ile üretilir. Sunucu tarafı ve veritabanı değişmez. Geri dönüş için önceki web sürümünü etkinleştirin.

Çevrimdışı tarayıcı testi için yeni web klasöründeki saha.html, saha.json, manifest.json ve hizli-*.png dosyalarını çalışma dizininde staging altına alın. Playwright ile `node test_web.cjs <yerel-flutter-web-dizini> <yeni>/main.dart.js` çalıştırın. PW_MODULE ve EDGE_PATH ayarlanabilir. Örnek verilerle çalışır. Fiziksel cihazda ana ekrana ekleme ve kamera izinleri ayrıca kontrol edilir.

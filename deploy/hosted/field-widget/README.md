# Güde Saha · 2026.12.29.3

Satış ve servis kartları aynı yerleşimi kullanır. Yeni Teklif kartı satış belgesi yüklemeyi, teklif fiyatlarını karşılaştırmayı ve projeleri açar. Servis kartındaki planlama işlemi aynen kalır.

Üç ayrı telefon bağlantısı /servis-ac.html, /fis-cek.html ve /teklif-ac.html adreslerindedir. Her birinin bağımsız açılış adresi ve ana ekran simgesi bulunur. Mobil widget’lar işletim sisteminin web tarayıcısı üzerinden bu bağlantıları açar. İnternet gerekir.

Fiş Çek, HTTPS sayfasında görüntüyü açar. Mikrofon kullanılmaz. İzin veya tarayıcı desteği yoksa cihaz kamerası ve dosya seçimi sunulur. Deklanşöre dokunulmadan fotoğraf alınmaz. Fotoğrafın oturuma aktarılması aynı sayfa içinde, bellekte gerçekleşir. Oturum bekleyen fotoğraf on dakika sonra bırakılır. Sayfayı kapatmak veya yenilemek seçimi kaybettirir. Yükleme için yetkili hesap ve ayrı gönderme işlemi gerekir.

## Android

Android 8 ve üzerinde uygulamayı açıp ana ekrana ekleme düğmesine dokunun veya Widget’lar listesinden Güde Saha’yı seçin. Yerel test paketi için Android SDK 36, Build Tools 36.0.0, JDK 17 ve mevcut Android geliştirme anahtarıyla android/build.ps1 çalıştırın. Paket android/out/GudeSaha.apk yoluna yazılır. Üretim dağıtımında kurumun yayın imzası gerekir. Uygulama oturum veya fotoğraf saklamaz.

## iPhone

iOS 17 ve üzerinde ios/GudeSaha.xcodeproj projesini Xcode’da açın. GudeSaha ve SahaWidget hedefleri için aynı geliştirme takımını seçin. Gerekiyorsa iki paket adını ortak ön ekle uyarlayın. GudeSaha hedefini bağlı cihaza derleyip çalıştırın. Ana ekrandan orta boy Güde Saha araç takımını ekleyin. Mac olmadan Safari kullanıcısı üç bağlantıyı ayrı ayrı ana ekranına ekleyebilir.

## Yayın ve denetim

2026.12.29.2 kopyası için Python 3.10+ ile `python build.py <eski>/main.dart.js <yeni>/main.dart.js <commit>` çalıştırın. Yeni klasör 2026.12.29.3 olmalıdır. Kod, HTML ve manifest girdileri doğrulanır. Web paketi SHA-256 değeri `9d9b5dbcacd2c4d1c78f87df0cafa82314869a7c7b55cd196571dc875a193bdb`. Geri dönüş için önceki web sürümüne dönün. API ve şema değişmez.

Yayın adayındaki web dosyalarını staging dizinine alın. `python check_widget.py` ile bağlantı, simge, XML ve proje referanslarını kontrol edin. Playwright ile `node test_web.cjs <yerel-flutter-web-dizini> <yeni>/main.dart.js` çevrimdışı koşulur. PW_MODULE ve EDGE_PATH ayarlanabilir. Kamera, kullanıcılar ve muhasebe verileri sentetiktir. Telefon testlerini saha kontrol listesindeki adımlarla ayrıca gerçekleştirin.

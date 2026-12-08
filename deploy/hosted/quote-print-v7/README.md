# Teklif yazdırma — 2026.12.08.7 kaynak paketi

Bu paket, canlı 2026.12.08.6 tabanına uygulanan teklif/proforma yazdırma değişikliklerini içerir. Sürüm dalı ebeveyni `64db50d616389fd1bff8816afbebc0eea5a72ed0` değeridir. Müşteri verisi veya kişisel `AppSetting` kaydı içermez.

`payload` içindeki kaynaklar sunucu ve web yamasıdır; üretilmiş büyük JS dosyaları Git'e eklenmez. `renderer/` PDF çıktısını üreten bağımsız Dart kaynaklarıdır. Çalışan sitenin mevcut `assets/fonts/noto/` içeriği kullanılır; dört Noto Sans fontu depo kökündeki `assets/fonts/noto/` altında sürümlüdür. `payload/web/gude-quote-logo-v7.png` özgün şeffaf logodur; başka firma için logo profil ayarına göre kullanılır.

## Tekrarlanabilir hazırlama

`.6` sürümünden, `api/backend/production_app.py`, `api/backend/app/services/quote_service.py`, `web/index.html` ve `web/main.dart.js` dosyalarını aynı dizin yapısıyla salt okunur bir taban klasörüne alın. Bunlar yalnız yazılım dosyalarıdır; müşteri verilerini bu klasöre eklemeyin. Paketleyici dört dosyanın SHA-256 değerini kontrol eder ve farklı sürüme uygulamayı reddeder. Çıktı klasörü önceden var olmamalıdır.

Renderer bağımlılıklarını Dart SDK 3.13.7 ile `renderer` klasöründe `dart pub get --offline` (veya önceden önbelleğe alınmamışsa `dart pub get`) çalıştırarak `pubspec.lock` üzerinden hazırlayın. Ardından:

```text
python build_release.py <v6-taban-klasörü> <yeni-payload-klasörü> <dart-sdk-executable>
```

Üçüncü argüman Windows'ta `dart.exe` olmalıdır. İşlem hash korumalı Flutter yamasını uygular, renderer'ı `dart compile js -O2 --no-source-maps` ile derler ve aşağıdaki çıktıları doğrular:

- `web/main.dart.js`: `248262ebe5d9d76da45392bb102b368e39de5f2a45730bbacda0471d823ad327`
- `web/quote-print-render-v7.js`: `bb966355696fc355477e7976a5e09e3fa4f887da2a42dcb86e81a20b6a3df9fb`
- `web/gude-quote-logo-v7.png`: `fba0e21c7fc30fb45e2ea41ca70c091284f0440b9127f153fca6b9a7295d5814`

Çıktı yalnız değişen dosyaları içerir; dağıtım ortamı diğer `.6` dosyalarını, özellikle fontları, korumalıdır. Bu komut dağıtım yapmaz.

## Yapay test

`tests/test_print_attribution.py` bağımsız ve bellekte SQLite kullanan testtir. Projenin Python bağımlılıkları ile `httpx` ve `aiosqlite` gerekir. `PYTHONPATH`, sırasıyla depo kökündeki `backend`, bu klasördeki `payload/api/backend` ve .6 sunucu yazılımının `web_pricing.py` içeren `api/backend` klasörünü göstermelidir. Örnek:

```text
python tests/test_print_attribution.py
```

Doğrulanan sonuç: 1 test başarılı; yazar bilgisinin teklif oluşturma ve revizyon işleminde saklanması, eski kayıtta boş kalması ve yetkisiz role 403 dönmesi kontrol edilir. Canlı veritabanı kullanılmaz.

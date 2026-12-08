# Teklif yazdırma 2026.12.08.8 — şirket başlığı

Bu yerel kaynak paketi, `.7` sürümünü temel alan `.8` web deltasını içerir. Güde çalışma alanında şirketin adresi ve web adresi PDF başlığında yeniden gösterilir; diğer çalışma alanlarına Güde bilgisi eklenmez. Hazırlayanın iletişim bilgileri korunur. `.7` sunucu dosyaları ve önceki sabit varlıkları kullanılır.

`.7` paketinin `web/index.html` ve `web/quote-print-data-v7.js` dosyalarını aynı göreli yollarla bir taban klasörüne alın. Bunlar yazılım dosyalarıdır; müşteri verisi içermez. `renderer` dizininde Dart SDK 3.13.7 ile `dart pub get --offline` çalıştırın. Ardından:

```text
python build_release.py <v7-taban-klasörü> <yeni-delta-klasörü> <dart-sdk-executable>
```

Çıktı klasörü önceden bulunmamalıdır. İşlem taban dosyalarını SHA-256 ile kontrol eder, renderer'ı `-O2 --no-source-maps` ile derler ve delta dosyalarının hash'lerini doğrular. Windows'ta üçüncü argüman Dart SDK `dart.exe` yoludur. `index.html` ve yeni adlandırılmış v8 yardımcı ve renderer dosyaları tarayıcı önbelleğindeki önceki varlıklardan ayrıdır. Paketleme komutu dağıtım yapmaz.

Beklenen renderer SHA-256: `2e5878bf08a14463d4ff6593512b9be3c6b902b08bc6fb8e7805962c6289fe61`.

## Yapay PDF regresyon testi

Testler altı stil/KDV birleşimini ve başka bir şirkete ait dokuz sayfalık proformayı doğrular; örnek kişi bilgileri sahtedir. Geçici bir test klasörüne `tests` içeriğini, üretilen `quote-print-render-v8.js` dosyasını, depo kökündeki `assets/fonts/noto` klasörünü ve `assets/branding/gude_logo_print.png` dosyasını aynı `assets` yapısında kopyalayın. Windows üzerinde Playwright modül yolunu `PW_MODULE` ortam değişkenine verin ve Edge kurulu ortamda klasörden `node test-browser.cjs`, ardından `pypdf` kurulu Python ile `python test-output.py` çalıştırın. PDF'ler yalnız geçici klasöre yazılır.

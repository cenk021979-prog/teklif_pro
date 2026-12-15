# Teklif Pro 2026.12.15.1

## Yönetici için limit altı teklif

Yönetici, bilinen asgari satış fiyatından düşük bir fiyatla yeni teklif veya revizyon kaydedebilir. Başarılı yazma işleminin yanıtı `pricing_warnings` dizisinde etkilenen teklif satırlarını, iskonto sonrası KDV hariç birim fiyatı ve uygulanan alt sınırı taşır. Teklif ayrıntısındaki uyarı bu kayıt işlemine aittir. Satış kullanıcısının fiyat denetimleri sunucuda uygulanır. Kabul edilmiş tekliflerin düzenleme denetimi de yürürlüktedir.

## Paketi üretme

Taban dizininde 2026.12.08.9 sürümünün `api/backend/web_pricing.py`, `api/backend/app/schemas/quote.py` ve `web/main.dart.js` dosyaları olmalıdır. Python ve Git ile aşağıdaki komut taban özetlerini, uygulanan yamayı ve çıktı dosyalarının SHA-256 özetlerini doğrular.

```sh
python -B build_release.py /path/to/base /path/to/output
```

## Kontrol

- Geçici SQLite ile API testi için üretim bağımlılıklarıyla aday backend dizinini `PYTHONPATH` olarak verip `python -B test_admin_floor.py -v` çalıştırın.
- Flutter teklif formu kontrollerini proje kökünden `flutter test test/widgets/quote_form_daily_flow_test.dart` komutuyla çalıştırın.
- Saha kontrolü için örnek bir üründe 32,40 USD alt sınır ve 20,00 USD birim fiyat kullanın. Yönetici kayıttan sonra ürün, fiyat ve alt sınır uyarısını görür. Aynı işlemi satış rolünde denediğinizde kayıt engellenir. Tam sınırdaki fiyat olağan akışla kaydedilir.

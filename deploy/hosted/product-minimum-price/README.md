# Teklif Pro ürün bazlı asgari satış fiyatı

Barındırılan Teklif Pro'da yönetici bir ürün için USD cinsinden asgari satış fiyatı belirleyebilir. Teklif oluşturma, fiyatı etkileyen düzenlemeler ve revizyonlar sırasında sunucu, iskonto ve kur dönüşümü sonrası KDV hariç birim fiyatı kontrol eder. Bu alt sınır yönetici ve satış kullanıcısı için geçerlidir.

Yönetici, `PUT /api/v1/pricing/products/{product_id}/minimum` ucuna `{"usd":"125.00"}` göndererek örnekteki alt sınırı kaydeder. `{"usd":null}` ayarı kaldırır. Liste fiyatı mevcut `PUT /api/v1/pricing/products/{product_id}` ucundan yönetilir. Satış fiyatı uç noktası müşteri grubuna uygulanabilen aralığı döndürür. Alış maliyeti henüz oluşmadıysa ve liste fiyatı girildiyse satış aralığı asgari ve liste fiyatından hesaplanır.

## Sürüm paketini hazırlama

Bu paket 2026.12.08.2 barındırılan API sürümünden 2026.12.08.3 için `web_pricing.py` dosyasını üretir. Hazırlama aracı özgün dosyanın ve çıktının SHA-256 değerlerini doğrular. Çıktı için yeni bir dosya yolu kullanın.

```sh
node build-release.mjs /path/to/production/backend/web_pricing.py ./web_pricing.py
node --test build-release.test.mjs
TEKLIFPRO_PRICING_FIXTURE=/path/to/production/backend/web_pricing.py node --test build-release.test.mjs
```

Yeni dosyayı API sürüm paketinde `backend/web_pricing.py` yoluna yerleştirin. Sürüm bilgilerini ve paket manifestindeki dosya özetini güncelleyip ilgili servis ve sağlık denetimlerini çalıştırın. Firma bazındaki ürün ve fiyat ayarları, ilgili firmanın mevcut ürün kataloğunda ve uygulama ayarlarında tutulur.

Ürün görseli için Web paketindeki `assets/assets/product_images/` dosyası ve Flutter'ın `assets/AssetManifest.bin` ile `assets/AssetManifest.bin.json` kayıtları birlikte güncellenir. Katalog kaydının `image_url` alanında Flutter varlık anahtarını `assets/product_images/ornek.jpg` biçiminde kullanın.

Fiyat davranışı testi, güncellenmiş barındırılan API kodunu ve sanal ortamını kullanır. Test geçici bellek içi SQLite veritabanıyla çalışır.

```sh
PYTHONPATH=/path/to/patched/backend /path/to/venv/bin/python -m unittest test_web_pricing_minimum
```

## Saha kontrolü

- [ ] Yönetici ve satış kullanıcısı ile asgari fiyat tanımlı ürünü teklife ekleyin. İskonto sonrası net birim fiyat alt sınırın bir sent altında olduğunda kayıt reddedilmeli. Tam sınırdan ve geçerli fiyat bandı içinde kayıt yapılabilmeli.
- [ ] Aynı ürünü TL ve EUR ile deneyin. Kur dönüşümünden sonra sınırın altına düşen fiyat hem yeni teklifte hem teklif revizyonunda reddedilmeli.
- [ ] Ürünü bayi ve perakende müşterisinde açın. Geçerli USD fiyat aralığı ve varsa ürün görseli görünmeli. Asgari fiyatı olmayan bir üründe mevcut kurallar uygulanmalı.

# Teklif Pro 2026.12.08.5 alış faturası ve fiyat listesi

Stok girişi oluşturan bir alış faturası kesinleştiğinde her stok satırı için fatura, miktar, iskonto sonrası birim maliyet, belge para birimi, dolar kuru ve USD birim maliyeti saklanır. Faturaya girilen kur önceliklidir. Kur girilmemişse fatura gününe veya önceki son yayın gününe ait TCMB efektif satış kuru aranır. Stok girişini ters kayıtla düzeltmek, ilk faturanın maliyet bilgisini korur. Muhasebe ve yönetici ürün ekranından ve fatura hareketlerinden bu kayıtlara erişebilir.

Mevcut ürün liste fiyatı ve para birimi korunur. Alış maliyeti bir liste fiyatı oluşturmaz. Yönetici eksik liste fiyatını ayrıca belirleyebilir. Alış maliyeti ve satış alt sınırı kendi alanlarında hesaplanır. Önceki sürümlerde saklanmamış bir geçmiş kur sonradan tahmin edilmez.

## Sürümü yeniden üretme

Bu paket, canlı `2026.12.08.4` kaynaklarına uygulanır. `baslangic` değişkenine bu sürümün uygulama dosyalarının bulunduğu mutlak yolu verin. İçinde `backend` ve `web` dizinleri olmalıdır. Dağıtımdan alınan API dizininin adı `api/backend` ise kaynak kopyayı aşağıdaki düzenle hazırlayın. Bu işlem için kod, web varlıkları ve JavaScript paketi yeterlidir. Müşteri verisi, yüklenen belgeler, veritabanı veya erişim bilgileri gerekmez.

Aşağıdaki komutları Git depolarının dışındaki geçici bir dizinde çalıştırın. İlk `sha256sum` denetimi yedi mevcut backend dosyasıyla web paketini doğrular. Yama bunları düzenleyip iki yeni backend modülü ekler. Web dönüşümü ayrıca giriş dosyasının özetini ve her değiştirme noktasının tekil olduğunu denetler.

```sh
set -eu
paket=/mutlak/yol/kaynak/deploy/hosted/stock-receipt-pricing
baslangic=/mutlak/yol/teklif-pro-2026.12.08.4
aday=$(mktemp -d)
(cd "$baslangic" && sha256sum -c "$paket/baseline.sha256")
cp -a "$baslangic/backend" "$baslangic/web" "$aday/"
cd "$aday"
git -c core.autocrlf=false apply --no-index --check --whitespace=nowarn "$paket/backend.patch"
git -c core.autocrlf=false apply --no-index --whitespace=nowarn "$paket/backend.patch"
node "$paket/build-receipt-ui.cjs" "$baslangic/web/main.dart.js" web/main.dart.js
sha256sum -c "$paket/candidate.sha256"
```

Son denetim, dokuz backend kaynağını ve web paketini doğrular. Alış geçmişi ve fatura kuru değişiklikleri için ayrı şema göçü gerekmez. Web dönüşümü, önceki sürümün tam olarak doğrulanan Flutter Web çıktısına uygulanır.

## İşlev testleri ve performans

Python 3.12 ortamında backend bağımlılıklarını, `httpx` ve `aiosqlite` paketlerini kurun. Aynı geçici aday dizininde aşağıdaki testleri çalıştırın. Tedarikçi referansı testi kendi dizinindeki `web_pricing.py` dosyasını kullandığı için testler geçici backend dizinine kopyalanır. Senaryolar bellek içi SQLite ve sentetik faturalar kullanır.

```sh
cp "$paket"/test_*.py "$paket/check_receipt_pricing.py" "$paket/bench_list_pricing.py" "$aday/backend/"
cd "$aday/backend"
export PYTHONPATH="$PWD"
python test_stock_receipts.py -v
python test_list_preservation.py -v
python test_supplier_reference.py -v
python check_receipt_pricing.py
python bench_list_pricing.py
```

Tarayıcı testi için Node.js ortamında `playwright` paketi ve Chromium gerekir. Yerel bir tarayıcı kullanmak için `PLAYWRIGHT_EXECUTABLE_PATH` ile çalıştırılabilir dosya belirtilebilir. Test, API yanıtlarını sentetik kayıtlarla üretir ve statik web varlıklarını yerel sürüm kopyasından okur.

```sh
node "$paket/test-receipt-ui.cjs" "$aday/web/main.dart.js" "$baslangic/web"
```

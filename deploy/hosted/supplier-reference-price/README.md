# Teklif Pro 2026.12.08.4 tedarikçi referans maliyeti

Ürün fiyat ekranında yönetici ve muhasebe, ürüne tanımlanmış tedarikçi referans maliyetini `supplier_reference_usd` alanında görür. Tutar `web_supplier_reference_{product_id}` ayarındaki `usd` değerinden okunur. Onaylı alış kaydı yoksa açıklamada da gösterilir. Onaylı alış varsa fatura maliyeti ve kaynağı kendi alanlarında sunulur. Satış fiyat aralığı mevcut fiyat politikasından gelir.

## Kaynak paketini hazırlama

Depo kökünde aşağıdaki komutları çalıştırın. `fixtures/2026.12.08.3/backend/web_pricing.py`, önceki sürümün yerel kopyasıdır. `mkdir` yeni ve boş bir aday dizini oluşturur. Her iki SHA-256 denetiminin de geçmesi gerekir.

```sh
set -eu
package=deploy/hosted/supplier-reference-price
patch_file="$(pwd)/$package/supplier-reference.patch"
source=fixtures/2026.12.08.3/backend/web_pricing.py
echo "b3668ac7af7417f186c7d2032bb931c60cdb18644145aab7bd95a1fe1762f18d  $source" | sha256sum -c -
mkdir fixtures/2026.12.08.4
mkdir fixtures/2026.12.08.4/backend
cp "$source" fixtures/2026.12.08.4/backend/web_pricing.py
# Git yamasını yalnızca yeni kopyaya uygula.
git -c core.autocrlf=false apply --check --directory=fixtures/2026.12.08.4 "$patch_file"
git -c core.autocrlf=false apply --directory=fixtures/2026.12.08.4 "$patch_file"
result=fixtures/2026.12.08.4/backend/web_pricing.py
echo "571e4a51684fc8f978c3c5077f4edaa1a26ec7b21c717add36c9738756c0c1a0  $result" | sha256sum -c -
```

## Yetki testi ve performans ölçümü

Python 3.12 backend ortamında `backend/requirements.txt` paketleri, `aiosqlite==0.21.0` ve `httpx==0.28.1` bulunmalıdır. Test fiyat uçlarını süreç içi HTTP istemcisiyle çağırır. Sentetik onaylı fatura örneğinde fatura ayrıştırıcılarının ve fiyat bandı yardımcısının dönüşleri sabittir. Her test yeni bir bellek içi SQLite veritabanı kullanır.

```sh
export PYTHONPATH="$(pwd)/backend"
export TEKLIFPRO_PRICING_FIXTURE="$(pwd)/$result"
python "$package/test_supplier_reference.py" -v
python "$package/benchmark.py" --backend backend --pricing "$result" --samples 3 --warmup 1
```

Aşağıdaki iki komut her sürüm için 200 sentetik ürün, 5 ısınma ve 40 seri örnekle çalışır. Üç ürün araması ile iskonto ve taban fiyatı doğrulamasından geçen üç satırlı taslağın kaydını ölçer. Kayıt doğrulaması zamanlama sonrasında yapılır. Rapor sürüm ve kaynak özetlerini, örnek sayısını, medyanı ve p95 değerini içerir. Senaryo satış rolünü kullanır. Özel muhasebe ekranı, PDF, ağ, alış geçmişi ve eşzamanlı yük bu ölçümün dışındadır.

```sh
python "$package/benchmark.py" --backend backend --pricing "$source"
python "$package/benchmark.py" --backend backend --pricing "$result"
```

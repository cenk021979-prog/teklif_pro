# Teklifte fotoğraf tercihleri · web PDF v11

Bu paket mevcut 2026.12.16.1 web sürümünün çıktı katmanı içindir. Önceki yedi tanıtım ve v10 PDF motoru korunur. form.py kalemlerin görsel tercihini web formuna bağlar. test-form.cjs aynı test girdileriyle kayıt isteğini sınar. API için server.py önceki sunucu kaynaklarını SHA-256 ile doğrulayarak yeni sürüm kopyasına yama uygular. Canlı zincirin önceki sürümü 0027 olduğu için yerel 0024 adımı sunucuda 0028 olarak üretilir. API ve web birlikte yayımlanır.

## Davranış

- Her teklif satırında show_image eksikse görsel varsayılan olarak açıktır. Kapalıysa ürün seçim listesinde kalır, çıktıdaki ilk seçime girmez. Kullanıcı önizlemede yeniden seçebilir. Tek seferlik seçim teklifi değiştirmez.
- Tanıtımın kendi yerleşik görseli varsa kayıtlı gizleme tercihi korunur. Tarayıcıda hatırlanan eski bir seçim bu kuralı aşmaz.
- Eski istemci revizyonda tercihi göndermediğinde aynı ürün kodundaki gizli görseller gizli kalır. Kodsuz satırlarda açıklama karşılaştırılır. Yinelenen ürünlerde ayrım yapılamıyorsa gizleme korunur. Açıkça gönderilen satır tercihi önceliklidir.

## Çevrimdışı doğrulama

1. Bu dizinde python build.py WEB OUT ile 2026.12.16.1 web klasöründen ayrı bir OUT klasörüne derleyin. Üç özeti candidate.sha256 ile karşılaştırın. Test için WEB içindeki gude-quote-logo-v7.png ve quote-print-render-v10.js dosyalarını OUT içine kopyalayın.
2. Boş bir çalışma klasöründe Playwright ve Edge ile node YOL/test.cjs FLUTTER_WEB OUT/main.dart.js SC500_JPG çalıştırın. Bağımsız birim testi yerine bir önceki yayının tarayıcı testini ek satırlarla çalıştırır. Ardından önceki sürümün check.py aracına bu klasörü verin.
3. Backend dizininde python -m pytest tests/test_quotes_api.py tests/test_image_assignments.py tests/test_image_migration.py çalıştırın. 0024 geçişi ve geri dönüşü bellekte denenir.
4. Gerçek bir geçişte önce uygulamanın etkin Alembic zincirini ve kullanılan veritabanını doğrulayın. Canlı teklif ve ürün verileri bu testlere dahil değildir.

## Katalog kontrolü

SL-550W [kremayer dişli](https://www.maksimumbilgisayar.com/urun/makim-sl-550w-kayar-kapi-icin-kremayer-disli-100-cm) ve [kumanda](https://www.maksimumbilgisayar.com/urun/makim-sl-550w-uzaktan-kumanda-verici) fotoğrafları ayrıldı. UHF PLUS yazan etiket Plus kaydına taşındı. Aşağıdaki ürünler doğrulanana kadar otomatik fotoğraf atamasının dışında kalır.

- CMR100-P kart okuyucu ve CMR 1000 Li-ion güç kaynağı
- CMP200 iki farklı verici ve kırılan kol aparatı
- K280P montaj kasası ile U aparatı
- UHF Sticker X

İlk tarama raporu tarihsel bir kayıttır. Son pakette 304 dosya ve 15 ek eşleştirme adayı bulunur. Ürün adı ve marka tam eşleşmeli, tek kayıt bulunmalı ve varsa kategori tutarlı olmalıdır. Özel görseller korunur. Yeni tarama adayları onaylı eşleştirme dosyasından ayrı tutulur. Katalog taraması canlı ürünleri güncellemez.

# Teklif Pro 2026.12.08.6 aylık gider ve avans takibi

Muhasebe ekranındaki aylık gider tablosu elle girilmiş alış faturalarını ve onaylanmış fiş/fatura taslaklarını belge tarihiyle gösterir. Her para biriminin toplamı ayrıdır. Verilen avans, mahsup ve ay sonu avans bakiyesi ayrı sütunlardadır. Ters kayıt, İstanbul tarihine göre işlem ayındaki gideri ve ilişkili mahsubu azaltır. Ödeme bayrağı belgenin güncel durumunu gösterir. Farklı numaralı fiş ve fatura aynı alışa aitse kullanıcı belge ilişkisini kontrol eder. Tedarikçi, tarih ve tutar benzerliği tek başına bir kaydı gider toplamından çıkarmaz.

## Paketi yeniden üretme

Girdi olarak canlı .5 sürümünün iki kod dosyası gerekir. Başlangıç dizininde bunlar api/backend/production_app.py ve web/main.dart.js yollarında bulunur. Python 3.11+, SQLite JSON işlevleri, Europe/Istanbul saat dilimi verisi ve Node.js gerekir. Aday dizini yalnızca değişen dosyaları içerir.

~~~sh
set -eu
pkg=/mutlak/yol/deploy/hosted/monthly-expenses
base=/mutlak/yol/2026.12.08.5
out=$(mktemp -d)
(cd "$base" && sha256sum -c "$pkg/baseline.sha256")
mkdir -p "$out/api/backend" "$out/web"
python "$pkg/build_backend.py" "$base/api/backend/production_app.py" "$out/api/backend/production_app.py"
cp "$pkg/expense_routes.py" "$pkg/expense_ledger.py" "$pkg/monthly_expense_report.py" "$out/api/backend/"
node "$pkg/build-web-bridge.cjs" "$base/web/main.dart.js" "$out/web/main.dart.js"
cp "$pkg/giderler.html" "$pkg/giderler.css" "$pkg/giderler.js" "$out/web/"
(cd "$out" && sha256sum -c "$pkg/candidate.sha256")
(cd "$pkg" && python -B -m unittest -v test_expense_ledger test_monthly_expense_report)
node "$pkg/test-web.cjs" "$base/web/main.dart.js" /mutlak/yol/chromium
~~~

## API entegrasyon testi

.5 sürümünün gerçek backend kaynakları ve bağımlılıklarıyla aşağıdaki testi çalıştırın. Test, geçici SQLite dosyasına kendi sentetik verisini yazar.

~~~sh
cd "$pkg"
PYTHONPATH="$pkg:$base/api/backend" python -B -m unittest -v test_expense_api_integration
~~~

## Saha doğrulaması

- [ ] Muhasebe veya yönetici hesabıyla aylık gider tablosunu açın. Ay seçildiğinde o aya ait belgeler ve para birimi bazında toplamlar görüntülenmelidir. Yetkisiz rol ile aynı API çağrısı 403 dönmelidir.
- [ ] Test şirketinde gerçek harcamaya ait onaylı bir fiş veya faturanın tarihi ve tutarını belge listesiyle karşılaştırın. Aynı belge taslağını yeniden onaylamak ikinci gider oluşturmamalıdır. Aynı harcama için farklı numaralı iki belge varsa dayanaklarını kontrol edin.
- [ ] Test şirketinde önceki aydan açık bir avansı bu ayın belgesine kısmen mahsup edin. Belge gideri sabit kalmalı, mahsup ve kalan tutar güncellenmelidir. Aynı işlem anahtarıyla tekrar gönderim tek kayıt bırakmalıdır.
- [ ] Sonraki ayda tesadüf eden ters kayıt, ayın giderinde ve net mahsubunda eksi hareket olarak görünmelidir. Avansın açık bakiyesi ilgili tutar kadar artmalıdır.
- [ ] Farklı firmanın oturumuyla raporu açın. Yalnız kendi şirket kayıtları görünmelidir. Dar ekranda form gönderildiğinde rapor otomatik yenilenmelidir.


## Flutter gezinme testi

Test, Edge veya Chromium ile derlenmiş .6 uygulamasını açar. .5 web dağıtımından index.html, Flutter açılış dosyaları, fontlar ve CanvasKit içeren web dizinini sağlar. İlk geçiş sekmeye ait oturumu, ikinci geçiş “beni hatırla” oturumunu kullanır. Test her ikisinde Muhasebe ekranından Gelen Faturalar ve Aylık Giderler üzerinden rapora ulaşır. İlk geçişte avans gönderimi ve rapor yenilemesi de doğrulanır. Playwright istekleri yerel dosyalardan ve sentetik API yanıtlarından karşılar.

~~~sh
node "$pkg/test-flutter-navigation.cjs" "$out/web/main.dart.js" "$base/web" /mutlak/yol/chromium /mutlak/yol/node_modules/playwright
~~~

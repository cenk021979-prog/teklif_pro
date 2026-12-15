# Teklif Pro web 2026.12.15.2

Teklifler listesi, ana panel ve satış özetleri aynı kök teklifin en yüksek aktif revizyonunu gösterir. Arama, durum ve sayaçlar bu seçimden sonra çalışır. Aynı müşteri için açılan bağımsız teklifler ayrı tutulur. Geçmiş revizyonları görmek için teklif özetinin altındaki Revizyon Geçmişi bölümünden bir sürüm seçin. Arşivdeki sürümler ana listeye dönmez.

Bu yayın yalnız web arayüzünü günceller. API sürümü 2026.12.15.1. Mevcut revizyon uçları ve kayıt biçimi kullanılır.

```sh
python -B build_web.py /path/to/2026.12.15.1/main.dart.js /tmp/main.dart.js
node test_history.cjs /path/to/web-shell /tmp/main.dart.js
```

Tarayıcı testi Playwright ve Chromium kullanır. Yerel modül için PW_MODULE, tarayıcı yolu için EDGE_PATH ayarlanabilir. Test tüm istekleri çevrimdışı karşılar.

## Saha kontrolü

- [ ] Aynı işin R0, R1 ve R2 kayıtları varken listede tek satır ve R2 tutarı görünsün. R1’e özgü durum filtresi eski kaydı geri getirmesin.
- [ ] Satırdan ayrıntıya girin. Revizyon Geçmişi üzerinden R0’a ve tekrar R2’ye geçin. Kalemler seçilen sürümle birlikte değişsin. Düzenleme formu açılmasın.
- [ ] Aynı firma ve başlıkla açılan farklı teklifler ayrı satırlarda kalsın. Farklı servis ziyaretleri birbirinden bağımsız görüntülensin.

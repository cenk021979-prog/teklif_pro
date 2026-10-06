# TP-021…025 — Servis formu, fotoğraf, belge taslağı, onaylı muhasebe/stok, düzeltme kitaplığı

Başlangıç: 05.10.2026 · Kök `C:\teklif_pro` · Başlangıç HEAD `7ccb9d0` (main).
Uygulayan: Claude (ana geliştirici). Bağımsız Polaris kabulü **yapılmadı**.
Kapsam dışı: production deploy, canlı veri, push, başka projeler, sırlar, ücretli servis.

## Kullanıcı kararları (05.10.2026)

| Konu | Karar |
|---|---|
| Servis ve malzeme indirimi | Yüzde (%), 0–100 |
| Standart servis bedeli | 2.500 TL başlangıç, **KDV hariç**; ayarlardan değişir. KDV eklenir, ödenecek toplam **en yakın 50 TL** (mevcut TP-019D kuralı korunur) |
| Stok | Servis malzemesi şimdilik stoktan **düşmez**; yalnız onaylı alış faturası stok girişi yazar |
| Kaydedilen servis | **Tamamlandı**; gerçekleşme zamanı ve teknisyen sunucuda, giriş yapan kullanıcıdan |

## Aşamalar ve durum

| Aşama | İçerik | Durum |
|---|---|---|
| A — TP-021 | Servis fiyatlandırma v2 (TL işçilik, kalem para birimi + kur snapshot, %indirimler, ücretsiz = işçilik 0), ayarlar tablosu, servis malzemesi sınıfı, teknisyen/zaman sunucuda; sade mobil form | ✅ migration 0015; backend 467 + yerel-DB testleri kopyada 7/7; Flutter 286, analyze 0 |
| B — TP-022 | Servis fotoğrafları: kamera/galeri, açıklama, kayıt öncesi kaldırma, yükleme durumu; dosya arşivde, DB'de ilişki + metadata | ✅ migration 0016; backend 469 (+ yerel-DB 7/7 kopyada); Flutter 291, analyze 0 |
| C — TP-023 | Fiş/fatura belgesinden düzenlenebilir taslak: fotoğraf/galeri/PDF, metinli PDF okuma, taranmış belge = elle giriş, belirsiz alan işareti | ✅ migration 0017; + e-Fatura UBL-TR XML yapısal okuma; backend 485 (+ yerel-DB 7/7 kopyada); Flutter 295, analyze 0 |
| D — TP-024 | Kullanıcı onayından sonra gelen fatura + kalemler + stok girişi tek işlemde; mükerrer koruma; alış maliyeti satış fiyatını değiştirmez | ✅ migration 0018; backend 494 (+ yerel-DB 7/7 kopyada); Flutter 296, analyze 0 |
| E — TP-025 | Düzeltme kitaplığı: ilk okuma ↔ onaylı sonuç, tedarikçi bazlı eşleştirme/birim kuralları, öneri ≠ otomatik onay | ✅ migration 0019; backend 498 (+ yerel-DB 7/7 kopyada); Flutter 298, analyze 0 |
| F — Astra | Oda: görev durumları (kayıt/gönderim/okuma/başlama/teslim/kabul), ajan kartında dinamik durum, gerçek token verisi | ✅ `work/TP-ASTRA-DEV-005-TASK-TRACKING` (git dışı), 108 test; canlı odaya yayınlanmadı (DEV-004 ile bağımsız kabul bekliyor) |

## Teknik kararlar

- Eski servisler `pricing_version=1` olarak aynen hesaplanır; yeni form `pricing_version=2` yazar.
- Fiyat v2:
  - satır TL = tam(miktar × tam(birim net TL));
  - malzeme indirimi % ara toplama bir kez uygulanır;
  - işçilik indirimi % yalnız işçiliğe uygulanır;
  - KDV tam liraya yuvarlanır;
  - final en yakın 50 TL (25 yukarı).
- TL kaleme kur uygulanmaz. USD/EUR kalemde kayıt anındaki kur ve TL karşılığı saklanır. Kur yoksa 422; uydurma kur üretilmez.
- Yükleme JSON+base64 ile yapılır (yeni sunucu paketi yok).
- Metinli PDF `pypdf` (BSD) ile okunur. Taranmış belge ve fotoğraf için ücretsiz yerel OCR motoru yok → elle düzeltme akışı. Ücretli OCR bağlanmaz.
- Flutter: `image_picker`, `file_selector` (resmi, BSD, ücretsiz).
- Dosyalar uygulama dışı arşivde tutulur (`TEKLIFPRO_PHOTO_DIR` / `TEKLIFPRO_DOCUMENT_DIR`, varsayılan veri klasörü). DB'de yalnız ilişki ve metadata; BLOB yok.
- Migration ve testler izole geçici SQLite üzerinde çalışır; `backend/dev_teklif_pro.db` ve canlı veri kullanılmaz.
- Fotoğraf yüklemesi: istemci kimliği (`client_uid`) ile idempotent; servis kaydı başarılı, fotoğraf yarım kalırsa form açık kalır ve tekrar "Kaydet" **güncelleme** olarak gider (mükerrer servis yok). Kamera yalnız destekleyen platformda gösterilir (Windows masaüstünde yalnız galeri/dosya). Kaldırma soft: arşiv dosyası silinmez.
- Belge taslağı: belge metni yalnız veridir (komut değil), dış modele/OCR servisine gitmez. Metinli PDF'te etiketli alanlar (Fatura No, Fatura Tarihi, ETTN, VKN, toplamlar) okunur; satıcı adı her zaman "tahmin" işaretlidir; kalem yalnız miktar × birim fiyat = tutar aritmetiği tutuyorsa önerilir. Taranmış PDF ve fotoğrafta tüm alanlar boş + "elle girin" işaretlidir. XML'de DOCTYPE/ENTITY reddedilir. Okunan değer şemaya uymuyorsa (ör. 12 haneli VKN, GBP) boş bırakılır ve işaretlenir. Aynı belge (sha256) ikinci kez taslak açmaz; vazgeçilen taslak yeniden yüklenebilir.
- Onay (TP-024): taslak `draft→confirmed` koşullu geçişiyle tek işlemde gelen fatura + `incoming_invoice_lines` + `stock_movements` + `products.stock_quantity` artışı yazılır; herhangi bir adım hata verirse hepsi geri alınır. Aynı onay anahtarı tekrar gelirse aynı sonuç döner. Aynı fatura (ETTN ya da tedarikçi + numara; elle silinmiş kayıt dahil) ikinci kez işlenmez. Yalnız ürünle eşleşen ve stok takibi açık kalem stoğa girer; diğerleri stoksuz gider kalemidir. Alış maliyeti hareketin `unit_cost` alanında durur; ürün liste/satış fiyatı değişmez.
- Düzeltme: "Ters Kayıtla Düzelt" negatif stok hareketi (`reversal_of_id`) yazar, gelen faturayı pasifleştirir, nedeni saklar ve numarasına `(ters #id)` ekler (DB'de tedarikçi + numara tekil); taslak yeniden düzenlenip yeni anahtarla onaylanabilir. Belgeden gelen fatura muhasebe ekranından silinemez; tutar/kimlik alanları değiştirilemez (ödendi/vade/not değişir).
- Düzeltme kitaplığı (TP-025): onayda, ilk makine okumasından farklı onaylanan alanlar `document_corrections`'a yazılır; tedarikçiye özel (`vkn:<no>`, yoksa `ad:<normalize ad>`) kurallar `supplier_rules`'a çıkarılır: VKN → satıcı adı, kalem açıklaması → ürün (+ stok çarpanı, ör. 1 Kutu = 305 m). Yeni belgede kural yalnız ön doldurur ve mavi `suggested` işaretler; kayıt için yine onay gerekir. Başka tedarikçiye uygulanmaz; veri dışarı gitmez; model eğitimi değildir. "Önerileri kullan" kapatılınca öneri uygulanmaz ve yeni kural çıkarılmaz; tek kural kapatılabilir/silinebilir. Stok çarpanında maliyet stok birimine bölünür.
- Belge testleri yalnız sentetik PDF/XML örnekleriyle yapıldı; gerçek tedarikçi PDF'leriyle deneme yapılmadı.
- Canlıya alma notu (bu devirde yapılmadı): ters vekil (nginx) istek gövdesi sınırı fotoğraf/belge için yeterli olmalı (`client_max_body_size`); base64 payı nedeniyle en az 21 MB; sunucuda `pip install -r backend/requirements.txt` (pypdf) ve `alembic upgrade head` gerekir.

## Değişmeyecek kurallar

- TP-019D final TL sözleşmesi;
- muhasebe onaylı servis kilidi;
- teklif revizyon kuralları;
- kirli çalışma ağacındaki mevcut değişiklikler (başlangıç özeti alındı).

Final rapor: `docs/checkpoints/TP_CLAUDE_DEVIR_RAPORU_2026-10-05.md`.

## 06.10.2026 — devralma ve devam (Claude, Cenk: "tek başınasın")

| İş | Durum |
|---|---|
| Gece yapılan kabul düzeltmeleri (TP-DEV-005-FIX01, TP-LOCAL-002/003, TP-PDF-LAYOUT-001) | Gözden geçirildi, birleştirildi: `b536d19` (backend + 0020), `c0fc1e5` (form/48dp/menü), `9019765` (uzun PDF). Zayıf Flutter yuvarlama testi gerçek yardımcıyla (`ServicePricingV2.unitNet`) sınanır hale getirildi. |
| TP-DOC-DISCOUNT-001 — satır/belge iskontosu, KDV tevkifatı | Migration `0021`; ödenecek tutar = ara toplam + KDV − tevkifat; belge iskontosu iki yazımla kabul; KDV yalnız `TaxTypeCode 0015`; ÖTV vb. işaretlenir; alış maliyeti net (satır tutarı / miktar). |
| Güneş bağımsız incelemesi TP-G14 | Antigravity ile, donmuş kod kopyası, kendi klasörü (`work/TP-G14-…`, `outputs/TP_G14_…`). Deneme 1 süre aşımı, deneme 2 teslim (19.232 token). Bulgu bazında karar: `outputs/TP_G14_DISCOUNT_WITHHOLDING_REVIEW/CLAUDE_VERDICT.md`. |
| Yerel DB | Yedek alındı (`backend/backups/dev_teklif_pro_before_0015-0021_*.db`), `0021`'e yükseltildi; satır sayıları aynı, bütünlük ok. Yerel-DB testleri 7/7. |

Not: Uygulama varsayılan olarak **canlı sunucuya** bağlanır; canlıda 0015–0021 yok. Yeni ekranlar yalnız yerel sunucuyla (`baslat.bat` + `--dart-define=API_BASE_URL=http://127.0.0.1:8055/api/v1`) denenmeli.

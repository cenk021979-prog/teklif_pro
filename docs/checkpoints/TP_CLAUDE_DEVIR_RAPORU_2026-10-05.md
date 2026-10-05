# Claude devir raporu — Teklif Pro servis/belge/muhasebe + Astra görev izi (05.10.2026)

Uygulayan: Claude (ana geliştirici). **Bağımsız Polaris kabulü yapılmadı.**
Başlangıç: `main 7ccb9d0`. Bitiş: `main dd9ad6a` (push yok, deploy yok).
Ayrıntılı aşama planı: `docs/checkpoints/TP-021_SERVIS_BELGE_PLAN_2026-10-05.md`.

## 1. Kullanılabilir özellikler

| # | Özellik | Nerede | Commit |
|---|---|---|---|
| 1 | Sade mobil servis formu (Firma → Malzemeler → Yapılan işlem → Müşteri notu → Fotoğraflar → Ücret → İndirimler → Ödenecek toplam → Kaydet). Planlanan tarih/durum/teknik personel/şikâyet yok; zaman ve teknisyen sunucuda girişten; kayıt "Tamamlandı". | `/visits/new`, `/visits/:id/edit` | 7652eb7 |
| 2 | Servis malzemesi sınıfı (`products.is_service_material`; ayrı katalog açılmadı, mükerrer ürün yok). Liste/iskonto/net ayrı; fiyat otomatik. | Ürün formu "Servis malzemesi"; formdaki malzeme seçici | 7652eb7 |
| 3 | Fiyatlandırma v2: ücretsiz → işçilik 0, malzeme ücretli; standart bedel 2.500 TL (KDV hariç, Sistem ekranından değişir); servis ve malzeme indirimi % ve birer kez; negatif yok; TL kaleme kur yok, döviz kuru snapshot; kur yoksa kayıt yok; KDV gizli ama uygulanır; en yakın 50 TL; sonuç snapshot. Eski servisler v1 olarak aynen. | Form + detay + PDF | 7652eb7 |
| 4 | Servis fotoğrafı: kamera (destekleyen platformda)/galeri, önizleme, açıklama, kayıt öncesi kaldırma, durum (Kaydedilmedi/Yükleniyor/Yüklendi/Yüklenemedi). Dosya arşivde, DB'de metadata; BLOB yok; tekrar gönderim mükerrer açmaz; yarım yüklemede form açık kalır, ikinci kayıt güncellemedir. | Form + servis detayı | 2393340 |
| 5 | Belgeden fatura taslağı: fotoğraf/galeri/PDF/e-Fatura XML. Metinli PDF (pypdf) ↔ taranmış PDF ayrılır, çok sayfa, belirsiz alan turuncu/eksik kırmızı; uydurma yok; belge metni yalnız veri; ücretli OCR yok (taranmış/fotoğraf = elle giriş). | Muhasebe › Gelen Faturalar › "Belgeden Taslak" (`/documents`) | 7d08f55 |
| 6 | Onaydan sonra gelen fatura + kalemler + stok girişi tek işlemde; kalem↔ürün eşleştirme; alış maliyeti satış fiyatını değiştirmez; onay anahtarıyla tekrar gönderim güvenli; aynı fatura (ETTN / tedarikçi+no) ikinci kez işlenmez; kısmi başarı yok; düzeltme ters kayıtla, iz kalır; GİB yok. | Taslak ekranı "Onayla ve Muhasebeye İşle", "Ters Kayıtla Düzelt" | 57182f2 |
| 7 | Düzeltme kitaplığı: onaylı örnekler, tedarikçiye özel kurallar (VKN→ad, açıklama→ürün, birim çarpanı); yalnız mavi "öneri", onayı atlamaz; tedarikçiler arası sızma yok; dışarı gönderim yok; toplu ve kural bazında kapatılabilir. Model eğitimi olarak sunulmaz. | `/documents/rules` | dd9ad6a |
| 8 | Astra odası görev izi: Kayıt/Gönderim/Okuma/Başlama/Teslim/Kabul ayrı ve kayıtlı; dinamik adım şeridi; yalnız CLI'nin bildirdiği token/maliyet; STOP, tek üretici, mükerrer engeli, yeniden başlatmada tekrar yok korunur; bağlantı engeli kaydedilir, otomatik tekrar yok. | `work/TP-ASTRA-DEV-005-TASK-TRACKING` (canlı odaya **yayınlanmadı**) | git dışı |

## 2. Değişen dosyalar ve migration'lar
- Migration'lar (sırayla, veri koruyan; her biri yükselt/geri al testli): `0015_service_pricing_v2`, `0016_service_visit_photos`, `0017_document_drafts`, `0018_document_confirmation`, `0019_correction_library`.
- Yeni tablolar: `app_settings`, `service_visit_photos`, `document_drafts`, `incoming_invoice_lines`, `stock_movements`, `document_corrections`, `supplier_rules`. Mevcut tablolara yalnız sütun eklendi (`service_visits`, `service_visit_items`, `products`, `incoming_invoices`).
- Dosya listesi: `git show --stat 7652eb7 2393340 7d08f55 57182f2 dd9ad6a`. Astra: `work/TP-ASTRA-DEV-005-TASK-TRACKING/REPORT.md` (+ `SHA256SUMS.txt`, taban `BASE_SHA256_FROM_DEV004.txt`).
- Kirli çalışma ağacındaki mevcut değişiklikler korunarak seçici staging yapıldı (ör. `pubspec.yaml`'daki `assets/product_images*` satırları commit'e girmedi).

## 3. Testler ve gerçek sonuçlar
| Ölçüm | Sonuç |
|---|---|
| Backend, çalışma ağacı (`dd9ad6a` + kirli ağaç), yerel-DB dosyası hariç | 498 geçti |
| Backend, temiz dışa aktarım (`dd9ad6a`) | 494 geçti, 11 atlandı (yerel DB yok: 7; `.git` gerektiren: 4) |
| `test_local_catalog_activation.py` gerçek `dev_teklif_pro.db` üzerinde | 3 BAŞARISIZ — DB `0014`'te; göç ettirilmedi (gerçek veri). DB'nin geçici kopyası `0019`'a yükseltilince 7/7 geçti; kopya silindi. |
| Flutter `flutter analyze` | 0 sorun (çalışma ağacı ve temiz dışa aktarım) |
| Flutter `flutter test` | 298/298 (çalışma ağacı ve temiz dışa aktarım) |
| Astra DEV-005 | taban 97 OK → son 108 OK (`python -m unittest test_room test_tasks test_dev005`) |

## 4. Denenemeyen platformlar ve engeller
- Yeni ekranlar yalnız widget testleri ve analyze ile doğrulandı; Android cihaz/emülatör, Windows masaüstü derlemesi ve web derlemesinde elle denenmedi. iOS hedefi yok.
- Kamera: Windows masaüstünde kamera düğmesi gösterilmez (yalnız galeri/dosya). Android'de ek izin gerekmez (sistem seçicisi); cihazda denenmedi.
- Belge okuma yalnız sentetik PDF/XML ile test edildi; gerçek tedarikçi PDF'leriyle denenmedi. Taranmış PDF/fotoğraf için yerel OCR yok.
- Astra: gerçek native CLI ile uçtan uca görev çalıştırılmadı; DEV-004+005 canlı odaya yayınlanmadı (bağımsız kabul bekliyor). Dar ekran görüntüsünde kartlar sağdan kesik göründü (şema kartı dahil; büyük olasılıkla başsız tarayıcı pencere sınırı, doğrulanmadı).
- Production'a dokunulmadı.

## 5. Bağımlılıklar ve maliyet
- Flutter: `image_picker ^1.2.3`, `file_selector ^1.1.0` (resmi, BSD, ücretsiz).
- Backend: `pypdf==6.19.0` (BSD-3-Clause, saf Python, ücretsiz) — `backend/requirements.txt`.
- Ücretli servis, OCR/model API'si, dış gönderim yok. Ek işletim maliyeti yok.

## 6. Ekranlar
`/visits/new` (sade form + fotoğraflar) · `/visits/:id` (fotoğraf galerisi, indirim satırı) · Sistem ekranı "Standart servis bedeli" · Ürün formu "Servis malzemesi" · Muhasebe › Gelen Faturalar › "Belgeden Taslak" · `/documents` (yükleme + liste) · `/documents/:id` (önizleme, işaretli alanlar, kalemler, ürün eşleştirme, stok çarpanı, onay, ters kayıt, kayıt izi) · `/documents/rules` (düzeltme kitaplığı) · Astra odası geliştirici görevi kartı (adım şeridi, bağlantı engeli bandı).

## 7. Canlıya almadan önce gerekenler (bu devirde yapılmadı)
1. Sunucu DB yedeği → `alembic upgrade head` (0015…0019).
2. `pip install -r backend/requirements.txt` (pypdf).
3. Ters vekilde istek gövdesi sınırı: belge 15 MB × base64 ≈ 20 MB → `client_max_body_size` en az 21 MB.
4. Arşiv klasörleri (`TEKLIFPRO_PHOTO_DIR`, `TEKLIFPRO_DOCUMENT_DIR` ya da DB yanındaki `service_photos/`, `documents/`) sunucu yedeğine dahil edilmeli.
5. Yerelde: `backend/dev_teklif_pro.db` yedeklenip `alembic upgrade head` yapılmadıkça yeni ekranlar yerel DB'de çalışmaz ve 3 yerel-DB testi başarısız kalır.

## 8. Açık işler (korunur)
- OTP ile müşteri silme — açık.
- Production verisinin sunucu dışı yedeği (hedef Google Drive; oda yedeğinden ayrı) — açık.
- Geri yükleme kanıtı — açık.
- TP-G01 tekrar uygulanmaz; TP-G02 Güneş'e atanmış sayılmaz.
- `d84e87c` (`release/catalog-assets-20261004`) main'e birleşmiş sayılmaz.
- `POLARIS_MASTER_CONTEXT.md` ile `AGENTS.md`/`CLAUDE.md` yönlendirmesi commit edilmedi (istenmedi).

## 9. Devam özeti
Teklif Pro A–E `main`'de (`7652eb7` → `dd9ad6a`), testleri geçiyor, canlıya alınmadı. Astra görev izi ayrı klasörde hazır, DEV-004 ile birlikte bağımsız kabul ve yayın bekliyor. Sıradaki doğal adımlar: Polaris kabul incelemesi; yerel DB yedeği + migration ile elle deneme (Android/Windows); gerçek bir tedarikçi PDF'i ve e-Fatura XML'i ile belge akışı denemesi; ardından production adımları (§7).

**Bağımsız Polaris kabulü yapılmadı.**

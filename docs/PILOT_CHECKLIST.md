# Pilot checklist (TP-020J)

Amaç: **5 ardışık gerçek teklifi** yalnız Teklif Pro ile hazırlamak ve nerede
takıldığımızı görmek. Kurumsal test formu değil; kısa not yeter.

Duraksadığınız anda: **Menü → Geri Bildirim Notu** (ekran ve sürüm otomatik
eklenir, yalnız bu bilgisayara kaydedilir:
`%LOCALAPPDATA%\TeklifPro\pilot_feedback.jsonl`).

## Başlamadan

- [ ] Program `TeklifPro.bat` / masaüstü kısayolu ile açılıyor.
- [ ] Menü → **Yedek & Sistem**: veritabanı "sağlam", son yerel yedek bugün.
- [ ] (İsteğe bağlı) Harici yedek klasörü seçildi, **Test Et** başarılı.

## 5 teklif boyunca en az bir kez denenecekler

- [ ] Müşteri arama
- [ ] Formdan çıkmadan yeni müşteri
- [ ] Ürün arama
- [ ] Manuel satır (katalogda olmayan kalem)
- [ ] KDV açık
- [ ] KDV kapalı
- [ ] Teklif PDF
- [ ] Proforma PDF
- [ ] Durum: Gönderildi
- [ ] Yeni revizyon
- [ ] Durum: Kabul
- [ ] Servis formu (firma, malzeme, kaydet → detay)
- [ ] Servis PDF (SKU yok, yalnız final TL)
- [ ] Muhasebe: servis onayı; cari tutar = PDF'teki final TL
- [ ] Yedek & Sistem → **Şimdi Yedekle**

## Her gerçek teklif için tek satır

| # | Başlama | Bitiş | Eski yönteme döndüm mü? | PDF'i elle düzelttim mi? | Nerede duraksadım? | Hata oldu mu? | Öneri |
|---|---|---|---|---|---|---|---|
| 1 | | | | | | | |
| 2 | | | | | | | |
| 3 | | | | | | | |
| 4 | | | | | | | |
| 5 | | | | | | | |

## Bitince

- "Eski yönteme döndüm" veya "PDF'i elle düzelttim" olan her satır bir sorun kaydıdır.
- `pilot_feedback.jsonl` ile bu tablo birlikte değerlendirilir.
- Sorun olursa: Yedek & Sistem ekranındaki sürüm satırı ve
  `logs\launcher.log` / `logs\backend.err.log` yeterli bilgiyi verir.

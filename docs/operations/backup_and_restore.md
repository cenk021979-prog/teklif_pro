# Yedek ve geri yükleme (TP-019K)

Teklif Pro yereldir: tüm iş verisi tek bir SQLite dosyasında
(`backend/dev_teklif_pro.db`). Bu dosya kaybolursa teklifler, müşteriler,
servisler ve cari kaybolur. Yedek bu yüzden otomatiktir.

## Ne zaman alınır?

`TeklifPro.bat` (`launcher\teklif_pro_launcher.ps1`) programı her açtığında
`backend/tools/backup.py run` çalışır. Günde en çok bir kopya alınır; aynı gün
tekrar açmak yeni kopya üretmez.

Elle almak için:

```powershell
backend\.venv\Scripts\python.exe backend\tools\backup.py run
backend\.venv\Scripts\python.exe backend\tools\backup.py list
```

## Nereye, ne kadar süre?

Kök: `E:\teklif_pro\backups\auto\` (değiştirmek için `TEKLIFPRO_BACKUP_DIR`).
Git bu klasörü yok sayar (`.gitignore: /backups/`).

| Klasör | İçerik | Saklanan |
|---|---|---|
| `daily\` | `teklif_pro_YYYY-MM-DD.db.gz` | son 7 gün |
| `weekly\` | `teklif_pro_YYYY-Www.db.gz` (haftanın ilk kopyası) | son 5 hafta |
| `monthly\` | `teklif_pro_YYYY-MM.db.gz` (ayın ilk kopyası) | son 12 ay |
| `pre_restore\` | geri yüklemeden hemen önceki durum | son 3 |
| `photos\` | servis fotoğraf arşivinin aynası (bkz. aşağı) | silinmez |
| `code\` | `git bundle` kod yedekleri | son 4 |
| `backup_log.jsonl` | her yedek/terfi/budama/geri yükleme olayı (sha256, boyut, bütünlük, sayımlar) | silinmez |

Toplam alan: veritabanı sıkıştırılmış ~150 KB; 24 kopya ≈ 4 MB.

Kurallar:

- Kopya SQLite **online backup** API'siyle alınır; program açıkken de tutarlıdır.
- Her kopya açılıp `PRAGMA integrity_check` ile doğrulanmadan yerine konmaz.
- Silme yalnız `.teklifpro-backup-root` işaret dosyası olan kökte ve yalnız
  yukarıdaki ad desenlerine uyan dosyalarda yapılır. Elle konmuş başka dosyalar
  (ör. `backups\` altındaki eski checkpoint'ler) hiçbir zaman silinmez.

## Geri yükleme

1. Programı ve sunucuyu kapatın (`TeklifPro.bat -Stop` ya da pencereyi kapatın).
2. Yedeği doğrulayın:
   `backend\.venv\Scripts\python.exe backend\tools\backup.py verify backups\auto\daily\teklif_pro_2026-09-30.db.gz`
3. Geri yükleyin:
   `backend\.venv\Scripts\python.exe backend\tools\backup.py restore backups\auto\daily\teklif_pro_2026-09-30.db.gz`

Araç sunucu 8055'te çalışıyorsa reddeder, bozuk yedeği reddeder ve mevcut
veritabanını önce `pre_restore\` altına kopyalar; yanlış yedeği seçerseniz
oradan geri dönebilirsiniz.

**Tatbikat (2026-09-30):** Canlı veritabanının bir kopyasında teklifler silindi,
günlük yedekten geri yüklendi; bütünlük `ok`, sayımlar canlıyla aynı
(6 müşteri, 653 ürün, 15 teklif, 1 servis), alembic `0014_service_final_total`.
Backend bu dosyayla ayrı portta açıldı; API girişten sonra 15 teklifi ve
servisin 4.400 TL final bedelini döndürdü.

## Kod yedeği

`backup.py code-bundle [--dest KLASÖR]` tüm dal ve etiketleri tek bir
`git bundle` dosyasına yazar ve doğrular (~4 MB). Varsayılan hedef
`backups\auto\code\` makinenin içidir; **makine dışı değildir**.

Öneri (henüz uygulanmadı, karar sizin): haftada bir
`--dest "%USERPROFILE%\OneDrive\TeklifPro_Kod"` ile OneDrive'a ya da bir USB
diske yazmak. Bundle'dan geri dönüş: `git clone teklif_pro_code_….bundle teklif_pro`.
Push/uzak depo kullanılmıyor.

## Bilinçli sınırlar

- Veritabanı ile yedek aynı diskte (E:). Disk arızasına karşı haftalık/aylık
  klasörün makine dışına (OneDrive/USB) kopyalanması önerilir; araç bunu kendi
  yapmaz.
- Ürün görselleri (`%LOCALAPPDATA%\TeklifPro\product_images`) ve derleme
  çıktıları yedeğe dahil değil; kaynak katalogdan yeniden üretilebilirler.

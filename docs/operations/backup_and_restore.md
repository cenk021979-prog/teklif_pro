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

Kök: `C:\teklif_pro\backups\auto\` (değiştirmek için `TEKLIFPRO_BACKUP_DIR`).
Git bu klasörü yok sayar (`.gitignore: /backups/`).

| Klasör | İçerik | Saklanan |
|---|---|---|
| `daily\` | `teklif_pro_YYYY-MM-DD.db.gz` | son 7 gün |
| `weekly\` | `teklif_pro_YYYY-Www.db.gz` (haftanın ilk kopyası) | son 5 hafta |
| `monthly\` | `teklif_pro_YYYY-MM.db.gz` (ayın ilk kopyası) | son 12 ay |
| `manual\` | "Şimdi Yedekle" kopyaları (Yedek & Sistem ekranı) | son 5 |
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

## Harici (makine dışı) yedek — TP-020, varsayılan KAPALI

Açmak için: uygulamada **Menü → Yedek & Sistem → Harici Yedek**. Klasör seçilir
(OneDrive/Google Drive Desktop senkron klasörü, USB disk, NAS...), **Test Et**
yazma iznini dener, anahtar açılır. Teklif Pro yalnız dosya yolu görür: bulut
API'si, OAuth, kimlik bilgisi yok. Ayar: `%LOCALAPPDATA%\TeklifPro\config.json`
(sır içermez). Komut satırı: `backup.py external-test <klasör>`,
`backup.py external-set --enable --path <klasör>` / `--disable`.

Başlatıcı her açılışta yerel yedekten sonra, bu hafta/ay için harici snapshot
yoksa oluşturur; **Şimdi Yedekle** bu haftanınkini tazeler.

```
<klasör>\TeklifPro_Backup\            (.teklifpro-backup-root işaretli)
  weekly_2026-W40\    son 5
  monthly_2026-09\    son 12
    teklif_pro.db.gz          veritabanı (online backup, gzip)
    backup_manifest.json      tarih, makine, build/commit, DB sha256 + boyut,
                              integrity, alembic, sayımlar, kaynak bilgisi
    source\
      TeklifPro_source.bundle  commit'li kod (HEAD + dallar + etiketler)
      HEAD.txt, git_status.txt
      working_tree.patch       commit edilmemiş tracked değişiklikler (varsa)
      untracked_manifest.txt   untracked dosyaların LİSTESİ (içerik kopyalanmaz)
```

- Hedefe yazılan kopya geri okunup bütünlük ve özet kontrolünden geçmeden
  manifest'e "verified" yazılmaz; yarım kalan iş `.tmp_*` klasöründe kalır ve
  sonraki çalıştırmada temizlenir.
- Budama yalnız `TeklifPro_Backup` içinde, `weekly_*`/`monthly_*` adlı **ve**
  Teklif Pro manifest'i taşıyan klasörlerde yapılır. Hedef kökündeki diğer
  dosyalar, tanınmayan ve manifestsiz klasörler silinmez.
- Hedefe ulaşılamazsa (USB takılı değil, senkron klasörü yok): program yine
  açılır, yerel yedek alınır; `logs\backup_external.log` ve Yedek & Sistem
  ekranı "Harici yedek alınamadı. Yerel yedek başarıyla oluşturuldu." der;
  "son başarılı" tarihi güncellenmez.
- Doğrulama: `backup.py verify <klasör>\TeklifPro_Backup\weekly_2026-W40`
- Geri yükleme: `backup.py restore <aynı klasör>` (manifest ve bütünlük
  kontrolünden sonra; diğer kurallar yukarıdaki gibi).

### Kod yedeği neyi korur, neyi korumaz?

| Korunur | Korunmaz |
|---|---|
| Commit edilmiş kod ve geçmiş: `git clone TeklifPro_source.bundle teklif_pro` | Untracked dosyaların içeriği (yalnız listesi var): ör. `baslat.bat`, `tools\*.py`, `kaynak_listeler\`, `assets\product_images*`, `GudeTeklif_v0_7_9_paket\` |
| Commit edilmemiş tracked değişiklikler: `git apply working_tree.patch` | `backend\.env` (sır; bilerek hariç), `.venv`, `build`, `.dart_tool` |
| Git durumu (`git_status.txt`) | Ürün görselleri (`%LOCALAPPDATA%\TeklifPro\product_images`) |

Önemli bir untracked dosya varsa tek güvenli yol onu commit etmektir.

Yerel kod paketi: `backup.py code-bundle [--dest KLASÖR]` (varsayılan
`backups\auto\code\`, makinenin içi).

## Bilinçli sınırlar

- Harici yedek kapalıyken veritabanı ile yedekler aynı diskte (E:) durur.
- Ürün görselleri (`%LOCALAPPDATA%\TeklifPro\product_images`) ve derleme
  çıktıları yedeğe dahil değil; kaynak katalogdan yeniden üretilebilirler.

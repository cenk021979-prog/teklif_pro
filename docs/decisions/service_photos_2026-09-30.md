# Servis fotoğrafları: program dışı, adlandırılmış arşiv (TP-019J)

**Tarih:** 2026-09-30 · **Durum:** Kabul edildi (kullanıcı kararı)

## Karar

- Teklif Pro'da şu an **fotoğraf galerisi / ek (attachment) modülü yok**.
  Veritabanında fotoğraf tablosu veya blob tutulmaz; program ve SQLite şişmez.
- Servis fotoğrafları, gerektiğinde bulunabilmek için program dışında,
  **adı servis numarasını taşıyan dosyalar** olarak arşivlenir.
- Arşiv, yedek aracının `--photos` seçeneğiyle yedeklenir (aşağıda).

## Klasör ve ad kuralı

Önerilen kök (değiştirilebilir): `E:\TeklifPro_Arsiv\Servis_Fotograflari\`

```
Servis_Fotograflari\
  2026-09\
    SRV260930-000005_01_switch-oncesi.jpg
    SRV260930-000005_02_switch-sonrasi.jpg
    SRV260930-000006_01_kamera-konumu.jpg
```

- Ay klasörü: `YYYY-MM` (servis tarihi).
- Dosya adı: `<Servis No>_<sıra>_<kısa-açıklama>.<uzantı>`; Servis No, servis
  formunda ve PDF'te görünen koddur (`SRV…`). Türkçe karakter yerine sade harf
  ve tire önerilir (başka cihazlara kopyalarken sorun çıkmaz).
- Aramak için: Windows Gezgini'nde Servis No yazmak yeterli.
- Kayıt (log): dosya adı servis kaydıyla bağı kurar; yedek aracı her
  aynalamada kopyalanan dosya sayısını `backups\auto\backup_log.jsonl`'e yazar.
  Ek bir fotoğraf kaydı gerekiyorsa teknisyen notuna "3 foto arşivde" gibi bir
  satır yeterli.

## Yedek

`TEKLIFPRO_PHOTO_DIR=E:\TeklifPro_Arsiv\Servis_Fotograflari` tanımlanırsa
başlatıcı her açılışta `backup.py run --photos …` çalıştırır:

- `backups\auto\photos\` altına **ayna** tutulur: yalnız yeni veya değişen dosya
  kopyalanır, aynı dosya ikinci kez kopyalanmaz.
- Aynadan hiçbir şey silinmez; kaynakta yanlışlıkla silinen fotoğraf aynada kalır.
- Veritabanının günlük/haftalık/aylık kopyalarından farklı olarak fotoğraflar
  **her hafta/ay yeniden kopyalanmaz** (bkz. aşağıdaki not).

## Yedek planıyla çelişki notu

Görev tanımındaki "haftalık klasör / aylık klasör" yaklaşımı veritabanı için
uygulandı (7 günlük + 5 haftalık + 12 aylık). Fotoğraflara aynen uygulanırsa
aynı fotoğraflar her hafta ve her ay yeniden kopyalanır; birkaç GB'lık arşiv
yılda 17 kat çoğalır. Bu, "şişmeme / gereksiz çoğalma yok" hedefiyle çelişir.
Bu yüzden fotoğraflar için **aylık kaynak klasörü + tek artımlı ayna** seçildi.

İkinci sınır: ayna aynı diskte (E:). Disk arızasına karşı arşiv klasörünün
makine dışına (OneDrive/USB) da kopyalanması önerilir; araç bunu kendi yapmaz.

## İleride galeri gerekirse

Araştırma notundaki yön geçerli: fotoğraflar backend'in sahip olduğu, içerik
özetiyle (SHA-256) adlandırılan bir dosya deposunda tutulur, veritabanında
yalnız üst veri (servis, dosya adı, boyut, açıklama, `include_in_pdf`) olur;
DB blob kullanılmaz. Bu, bugünkü adlandırılmış arşivle çelişmez: mevcut
dosyalar ad kuralı sayesinde servis kaydına otomatik bağlanabilir.

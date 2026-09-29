# Günlük açılış: TeklifPro.bat (TP-019L)

Günlük kullanım debug derlemesiyle değil, **release** uygulamayla yapılır.

## İlk kurulum / her kod güncellemesinden sonra

```powershell
launcher\build_release.ps1            # release derle (127.0.0.1:8055'e bağlı)
launcher\build_release.ps1 -Shortcut  # + masaüstüne "Teklif Pro" kısayolu
```

## Her gün

`TeklifPro.bat` (veya masaüstü kısayolu) çift tıklanır. Gizli pencerede:

1. Sunucu zaten açıksa ona bağlanır.
2. Değilse: günlük yedek → veritabanı güncellemesi (`alembic upgrade head`,
   yalnız yedek başarılıysa) → sunucu (gizli) → `/health` en çok 40 sn beklenir.
3. Release uygulama açılır. Uygulama kapanınca başlatıcının açtığı sunucu da
   kapanır (arka planda sahipsiz süreç kalmaz).

Kapatmak için: `TeklifPro.bat -Stop`. Yalnız sunucu: `TeklifPro.bat -NoApp`.

## Bir şey ters giderse

Kullanıcı yanıltıcı "İnternet bağlantısı gerekli" mesajı görmez; Teklif Pro
yereldir ve internet gerektirmez.

| Durum | Görülen | Bakılacak yer |
|---|---|---|
| Sunucu açılamadı / 40 sn'de hazır olmadı | "Teklif Pro - Sunucu başlatılamadı" kutusu | `logs\backend.err.log` (kutuda tam yol yazar) |
| 8055 portu başka programda | aynı kutu, portu tutan PID ile | `logs\launcher.log` |
| Veritabanı dosyası yok / ayar hatalı | aynı kutu; sunucu **açılmaz** (boş veritabanı yaratmasın diye) | beklenen yol + `backups\auto` + geri yükleme dokümanı |
| Release derlemesi yok | "Release derlemesi bulunamadı" | `launcher\build_release.ps1` |
| Uygulama açıkken sunucu düşerse | uygulamada "Sunucuya ulaşılamıyor" ekranı, 4 sn'de bir kendiliğinden dener | `logs\backend.err.log` |

Kayıtlar: `E:\teklif_pro\logs\` (`launcher.log`, `backend.out.log`,
`backend.err.log`; 5 MB'ı geçen dosya `.1` olarak döndürülür). Git bu klasörü
yok sayar.

## Eski betikler

`baslat.bat` / `baslat.ps1` (sürüm kontrolünde değil) debug derlemesini açar;
dokunulmadı. Günlük kullanım için `TeklifPro.bat` önerilir.

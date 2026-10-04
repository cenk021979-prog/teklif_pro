# Teklif Pro — sunucu doğrulaması ve müşteri silme koruması

Tarih: **04.10.2026**, Europe/Istanbul. Kök: `C:\teklif_pro`.
Başlangıç HEAD: `main / 3de347d`. Bu belgeyi içeren commit yalnız aşağıdaki
servis, yeni hedef test ve bu checkpoint dosyasını kapsar. Push yapılmadı.

## Sunucudan bugün doğrulananlar

SSH ve sudo parolaları kullanıcı tarafından terminale girildi; secret/env
değerleri raporlanmadı. Denetim salt okumaydı; servis restart, migration,
deploy, restore veya production veri değişikliği yapılmadı.

- API current: `/opt/teklifpro/releases/1.0.0+1-f32b62a`.
- Web current: `/opt/teklifpro/web/releases/1.0.0+1-f32b62a-dirty`.
- `teklifpro.service`: active/running; release venv'i üzerinden Python 3.10
  ve `app.main:app`; bind `127.0.0.1:8055`.
- Teklif Pro nginx: `/api/` proxy `127.0.0.1:8055`, web root
  `/opt/teklifpro/web/current`; giriş rate-limit kuralı mevcut.
- Env: `0640`, root:teklifpro. Veri/yedek dizinleri: `0750`, teklifpro.
- DB: `/var/lib/teklifpro/teklif_pro.db`, `0640`, teklifpro sahibi,
  **901120 bayt**. Salt-okuma immutable inceleme sırasında dolu WAL yoktu.
  `PRAGMA quick_check`: **ok**; migration **0014_service_final_total**.
- 18 tablo; sayımlar: 8 müşteri, 653 ürün, 22 teklif, 199 teklif kalemi,
  2 fatura, 2 servis ziyareti, 0 servis talebi, 1 kullanıcı. Bunlar inceleme
  anının toplamlarıdır; aktif kayıt filtresi uygulanmadı.
- Disk: 49 GB toplam, 22 GB kullanılabilir, %56 dolu.
- Backup timer: active/waiting. Son çalışma **04.10.2026 06:26:47–06:26:51
  Türkiye saati**, sonuç success (sunucu UTC kullanıyor).
- Son günlük yedek: `daily/teklif_pro_2026-10-04.db.gz`, 152179 bayt,
  `0640`; gzip CRC kontrolü başarılı. Bu kontrol SQLite backup integrity
  veya restore deneyi olarak sunulmaz.
- Yedek adetleri: daily 5, weekly 1, monthly 2, manual 1, pre_update 1,
  pre_restore 0. `pre_import` dizini yok. Mevcut adetler retention
  sınırlarını aşmıyor; eşik sonrası budama bu incelemede sınanmadı.
- Önceki API release `1.0.0+1-d5aabc2` ve güncelleme öncesi DB kopyası
  mevcut. Webde yalnız mevcut eski yayın var; yeni yayın öncesinde bu
  current hedefi rollback noktası olarak korunmalı.

## Müşteri silme sözleşmesi ve yapılan düzeltme

Temiz `3de347d` kopyasında hedef analyzer, servisin kullandığı
`AppConstants.websiteUrl` için `undefined_getter` hatasını yeniden üretti.
Sabit `f32b62a` canlı geçişinde kaldırılmış, servis aynı anda güncellenmemiş.
Önceden mevcut dirty `baseUrl` değişikliği ise PHP yolunu
`/api/v1/api/customer-delete-verification.php` olarak birleştiriyordu.

Canlı Teklif Pro müşteri router'ında yalnız CRUD var; doğrulama route'u yok.
Web/backend altında beklenen PHP dosyası bulunmadı. Teklif Pro env'inde
aktif SMTP/MAIL/EMAIL anahtar adları bulunmadı. Başka projelerin PHP veya
mail yapılandırması incelenmedi.

`lib/services/customer_delete_verification_service.dart` içindeki eski
PHP transportu, Dio/Storage/constants bağımlılıkları kaldırıldı. İki public
metot ve domain tipleri korundu; `sendCode` ile `verifyAndDelete` açık domain
hatası verir. Ağ isteği, kod gönderimi, silme veya DELETE/cascade fallback
yapılmaz. Önceki tek satırlık dirty değişiklik bu görev kapsamında
transportun kaldırılmasıyla yer değiştirdi; diğer mevcut çalışmalar korundu.

**Tamamlanan:** derleme engelinin kaldırılması ve desteklenmeyen silme
akışının güvenli biçimde durdurulması.
**Tamamlanmayan:** OTP ile müşteri silme desteği. Bu yeni backend sözleşmesi,
doğrulama teslim yöntemi ve bağlı kayıt politikası gerektiren açık iştir.

## Doğrulama

Temiz `git archive HEAD` kopyasına yalnız düzeltilen servis ve yeni test
eklenerek, mevcut dirty kaynak/pubspec değişiklikleri alınmadan:

- Hedef servis testi: **2/2 PASS**, iki metotta domain hatası ve sıfır yeni
  HttpClient girişimi. Testler VM üzerinde; Chrome ağ transport testi değil.
- Hedef test + `test/widgets/feature_workflows_test.dart`: **6/6 PASS**.
- `flutter analyze --no-pub lib test`: **0 sorun**.
- `flutter build web --release --no-pub`: **başarılı**, Wasm dry run başarılı.
- Bağımsız GPT salt-okuma incelemesi: **PASS**.
- Görev dışındaki 26 mevcut değişmiş dosyanın SHA-256 değerleri aynı.

## Yayın durumu ve sonraki iş

**Bu düzeltme yayınlanmadı.** Son HTTP kontrolü: health 200/ok,
API `1.0.0+1-f32b62a`; web `1.0.0+1-f32b62a-dirty`.
Mevcut Windows release `a70a8a4-dirty` değiştirilmedi. Web build çıktısı
izole geçici doğrulama kopyasındadır; mevcut release klasörlerini ezmez.

Sonraki küçük teknik adım: bu committen izlenebilir web/Windows release
hazırlığı; web yayınından önce mevcut current ve yedek/rollback noktası
yeniden kontrol edilir. API migration/deploy bu istemci düzeltmesi için
gerekmez. Sunucu dışı yedek ayrı ve önemli işletim açık işidir.

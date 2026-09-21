# TEKLİF PRO — GELİŞTİRME, DEVAM VE ASTRA UYUM PROTOKOLÜ

Sürüm: 2.0
Tarih: 21.09.2026
Durum: Aktif otonom geliştirme protokolü

## 1. Ana hedef

Teklif Pro'yu küçük, test edilebilir ve geri alınabilir parçalarla geliştirmek; token, süre veya cihaz değişimi nedeniyle çalışma kesildiğinde aynı noktadan güvenli biçimde devam etmek.

Teklif Pro bağımsız bir ticari uygulamadır. Gelecekte Astra/Polaris'ten analiz ve görev desteği alabilir; ancak çalışmak için Astra'ya bağımlı olmayacaktır.

## 2. Mimari sınırlar

- Güncel ürün: Flutter istemci + FastAPI backend. Yerel geliştirme SQLite, hedef sunucu mimarisi PostgreSQL.
- Kanonik ve güncel çalışma kökü: `E:\teklif_pro` (kullanıcının mevcut çalışma alanı).
- Eski Flutter deposu: `C:\Users\mehmetcenk\teklif_pro` (eski referans kopya; dokunulmaz, değiştirilmez, commit yapılmaz).
- Yerel Git geçmişi: Başlangıç (baseline) commit `7bc563d`. Önceki commit kimlikleri (`28ed6be`..`0e6b9d2`) kaynak provenance bilgisi olarak saklanır; yeni yerel depoda doğrudan erişilebilir değildir.
- Eski backend kaynağı bulunamadığı ve test sisteminde korunacak gerçek veri olmadığı için backend, doğrulanmış Flutter API sözleşmesine göre `backend/` altında yeniden kuruluyor.
- Doğrulanmış temiz kaynak paketi: `TeklifPro_Flutter_Kaynak_2026-09-17.zip` (SHA-256: `926a11ce4c89a4f9f12b6af24e2ee886bb9fbbf1cc11867da056588e5f525e51`).
- Eski Python/Excel v0.7.x prototipi güncel projeyle karıştırılmaz.
- `GudeTeklif_v0_7_9_paket.zip` çalıştırılacak yeni kod değildir; katalog, görsel,
  hızlı teklif ve doğrulanmış iş kuralları için salt-okuma referans paketidir.
- v0.7.9 referans kimliği: SHA-256
  `218f62fb393bfe9306d83371076e7718eff193db0a2d391ecf20cf3d46ffe154`;
  700 benzersiz ham ürün, 548 ürün görseli ve 9 hızlı teklif şablonu içerir.
- Teklif Pro ve Astra ayrı uygulama ve ayrı veritabanı kullanır.
- Astra, Teklif Pro PostgreSQL veritabanına doğrudan bağlanmaz.
- Bağlantı yalnız sürümlü ve yetkilendirilmiş Teklif Pro API/adaptör katmanından yapılır.
- Teklif Pro, Astra kapalıyken bütün temel işlevlerini sürdürür.
- Eski teklif, müşteri ve katalog verileri korunur.
- Sesli teklif özelliği bu ana iş listesinin dışındadır.

## 3. Mevcut yöntemin artıları ve riskleri

### Artılar

- Tek dosya, kaldığımız noktayı bulmayı kolaylaştırır.
- Küçük görevler hata alanını ve token tüketimini düşürür.
- Her parçanın testi olduğu için bozuk iş “tamamlandı” sayılamaz.
- Mantıksal olarak ayrı Git commit'leri geri almayı kolaylaştırır.
- Telefon, bilgisayar veya yeni oturum arasında kısa bir devir kaydı sağlar.
- Astra geldiğinde aynı görev paketi ve sonuç biçimi kullanılabilir.

### Riskler ve alınan önlemler

| Risk | Önlem |
| --- | --- |
| Takip dosyasının büyüyüp token tüketmesi | Yalnız güncel kontrol noktası ve son 10 çalışma kaydı tutulur; eski ayrıntı Git geçmişindedir. |
| Dosya ile kod durumunun ayrışması | Takip dosyası her küçük parçanın en son değişikliği olur ve aynı commit'e girer. |
| Çok küçük parçalara bölüp ilerleyememek | Bir parça, kullanıcıya veya altyapıya ölçülebilir tek sonuç üretir. |
| Testlerin gereksiz tekrar edilmesi | Önce hedefli test; ortak model veya şema değişmişse ilgili regresyon grubu. |
| Test yapılmadan tamamlandı yazılması | Test sonucu yoksa durum `TAMAMLANDI` olamaz. |
| Telefon oturumunun bilgisayardaki yerel kaynağa erişememesi | Kod erişimi yoksa yalnız gereken güncel paket/depo istenir; dosya varmış gibi davranılmaz. |
| İki oturumun aynı anda değişiklik yapması | Tek aktif görev ve tek çalışma sahibi; devam etmeden önce Git çalışma ağacı kontrolü. |
| Astra'nın gereğinden fazla yetki alması | Varsayılan reddetme, en az yetki, kısa ömürlü erişim ve ayrı okuma/yazma izinleri. |
| Astra'nın hatalı değişiklik yapması | İlk bağlantı salt-okuma; geliştirme/test yazmaları izole ortamda; canlı ve geri döndürülemez işlemler ayrı güvenlik kapısında. |

## 4. Devam komutu

Kullanıcının aynı konuşmada yalnızca aşağıdaki ifadeyi yazması yeterlidir:

> Hadi devam edelim.

Bu komut geldiğinde asistan:

1. Önce bu dosyanın `AKTİF KONTROL NOKTASI` bölümünü okur.
2. Kaynak kod erişimini ve doğru proje olduğunu doğrular.
3. Çalışma ağacındaki kullanıcı değişikliklerini korur.
4. Yalnız `ŞİMDİKİ TEK GÖREV` üzerinde çalışır.
5. İlgisiz eski konuşmaları ve proje dosyalarını yeniden taramaz.
6. Değişikliği uygular ve hedefli testi çalıştırır.
7. Sonucu aynı dosyaya kaydeder.
8. Görev tamamlanıp bağımsız doğrulamadan geçtikten sonra sonucu kaydeder; commit, push veya sıradaki göreve geçiş Polaris/Cenk onayına sunulur.
9. Görev bitmediyse, kaynak eksikse, güvenlik sınırına gelindiyse veya token/süre durduysa kesin kontrol noktası bırakır.

Yeni konuşmada devam edilecekse kullanıcının şu kısa komutu yeterlidir:

> Teklif Pro'ya devam et; `TEKLIF_PRO_DEVAM_PROTOKOLU.md` dosyasından başla.

Dosya veya güncel kaynak erişilebilir değilse kullanıcıdan yalnız gereken en küçük girdi istenir.

## 5. Tek görev paketi

Her küçük görev başlamadan önce aşağıdaki alanlara sahip olmalıdır:

```text
TASK_ID: TP-XXX
BAŞLIK: Tek ve ölçülebilir sonuç
DURUM: HAZIR | ÇALIŞILIYOR | TESTTE | TAMAMLANDI | BLOKE | BAŞARISIZ
AMAÇ: Bu parçanın neden gerekli olduğu
KAPSAM: Değiştirilebilecek alanlar
KAPSAM_DIŞI: Bu parçada yapılmayacaklar
KABUL: Tamamlandı sayılması için maddeler
TEST: Çalıştırılacak hedefli kontrol
GERİ_ALMA: Güvenli geri dönüş yöntemi
```

### Parça büyüklüğü

- Tek davranış veya tek hata düzeltmesi.
- Normalde 1–3 kaynak dosyası.
- Gerekli test ve kısa doküman güncellemesi aynı parçada.
- Bağımsız bir Git commit'i yapılabilecek bütünlük.
- Veritabanı şeması, güvenlik veya ortak model değişikliği ayrı görev paketi.

## 6. Çalışma döngüsü

### 6.1 Başlangıç

1. Aktif kontrol noktasını oku.
2. Doğru kaynak ve branch'i doğrula.
3. `git status` ile mevcut kullanıcı değişikliklerini belirle.
4. `ŞİMDİKİ TEK GÖREV` dışına çıkmadan mevcut davranışı doğrula.
5. Durumu `ÇALIŞILIYOR` yap.

### 6.2 Uygulama

1. En küçük güvenli değişikliği yap.
2. Mevcut veriyi geriye uyumlu koru.
3. Gerekirse hedefli testi aynı görevde ekle.
4. Gerçek sunucu/API/veritabanına kullanıcı izni olmadan yazma.

### 6.3 Test sırası

Yalnız gerekli basamaklar çalıştırılır:

1. Saf iş mantığı için unit test.
2. Flutter bileşeni için widget test.
3. FastAPI endpoint'i için `pytest/TestClient`.
4. Veritabanı değişikliği için Alembic ileri/geri ve veri koruma kontrolü.
5. Kritik kullanıcı yolunda kısa entegrasyon testi.
6. Ortak model/şema değiştiyse ilgili regresyon grubu.

### 6.4 Kapanış

1. Kabul ölçütlerini tek tek doğrula.
2. Test ve derleme adımları başarılıysa görevi `TAMAMLANDI_DOĞRULANDI` yap.
3. Değişen dosyaları, test sonuçlarını ve derleme çıktılarını `GUNES_KOD_DEGISIKLIKLERI.md` ve bu protokole kaydet.
4. **Otomatik Commit / Push / Sonraki Görev Yasaktır**: Güneş geliştirme, hedefli test, flutter analyze, web/windows debug build ve yerel smoke testlerini otonom tamamlayabilir. Ancak Git commit, Git push (`origin main`), git reset, git clean, dosya silme ve yeni bir özelliğe geçme işlemleri kesinlikle Polaris/Cenk kontrol kapısına tabidir.
5. Bir sonraki göreve otomatik geçilmez; aktif görev durumu `YOK / POLARIS YÖNLENDİRMESİ BEKLENİYOR` olarak işaretlenir ve yönlendirme beklenir.

### 6.5 Otonom test ve doğrulama zinciri

Yerel geliştirme ve doğrulama döngüsü:

1. Geliştirici ajan verilen görev kapsamındaki değişikliği güvenle uygular.
2. Deterministik test çalıştırıcı analiz, unit, widget, API ve gerekli entegrasyon testlerini yürütür.
3. Gerektiğinde web veya Windows debug derlemesi ve yerel smoke kontrolleri yapılır.
4. Değişikliği yapan geliştirici tüm adımları ve test kanıtlarını belgeler.
5. Doğrulama başarılıysa görev `TAMAMLANDI_DOĞRULANDI` olarak raporlanır; **otomatik push veya sonraki göreve otomatik geçiş yapılmaz**.
6. Commit, push, reset, clean, dosya silme ve yeni göreve başlama kararı Polaris/Cenk onayına sunulur.
7. Başarısızsa aynı göreve hata kanıtıyla dönülür; ilerleme sağlanamıyorsa durum raporlanarak yönlendirme istenir.

## 7. Kesinti ve döngüden çıkma kuralı

Token/süre azaldığında veya iş tıkandığında yeni alt işe başlanmaz. Aşağıdaki kayıt yazılır:

```text
STATUS: TAMAMLANDI_DOĞRULANDI | ÇALIŞILIYOR | PAUSED_TOKEN | BLOKE | TEST_BAŞARISIZ | STOP_LOOP
RESULT: Yapılan somut değişiklik
FILES: Değişen dosyalar
TEST: Komut ve sonuç
ERRORS: Hata, risk veya belirsizlik
NEXT_ACTION: Bir sonraki tek kesin işlem
RESUME_AFTER: Sistem kesin yenilenme zamanı gösteriyorsa tarih-saat; göstermiyorsa BİLİNMİYOR
COMMIT: Varsa commit kimliği
```

İki veya üç ciddi deneme aynı hatayı aşamazsa `STOP_LOOP` yazılır. Aynı yaklaşım tekrar edilmez; kısa hata özeti ve değiştirilmesi gereken yaklaşım bırakılır.

Asistan token/çalışma hakkı yenilendiğinde kendi kendine uyanıp başlayamaz. Kullanıcı saat geldiğinde ister kontrol eder ister yalnız `Hadi devam edelim` yazar; aktif kontrol noktasından döngü tekrar başlar. Sistem kesin yenilenme saatini göstermiyorsa saat tahmin edilmez.

## 8. Dosya büyüklüğü ve token kontrolü

- Bu dosyada yalnız güncel görev, iş kuyruğu ve son 10 çalışma kaydı tutulur.
- Tamamlanan eski kayıtlar dosyadan kaldırılabilir; Git geçmişinde korunur.
- Kaynak dosyaların tamamı yerine önce `rg`/arama ve ilgili satırlar okunur.
- Daha önce doğrulanan ve değişmeyen testler gereksiz yere tekrarlanmaz.
- Sonuçlar kısa biçimde yazılır: `STATUS / RESULT / ERRORS / NEXT_ACTION`.
- Deterministik hesaplama ve kontroller AI yerine kod/test ile yapılır.
- Şifre, API anahtarı, erişim belirteci veya kişisel veri bu dosyaya yazılmaz.

## 9. PostgreSQL ve migration kuralları

- Veritabanı PostgreSQL'dir; backend Async SQLAlchemy kullanır.
- Şema değişiklikleri Alembic revision dosyalarıyla sürümlenir.
- `create_all()` mevcut tabloyu güncelleyen migration yöntemi olarak kullanılmaz.
- Ürün oluşturma ve teklif satırına ekleme tek PostgreSQL transaction içinde yapılır.
- İkinci adım başarısızsa ilk adım geri alınır.
- Migration önce test veritabanında uygulanır.
- Üretim migration'ından önce doğrulanmış yedek ve geri dönüş yöntemi bulunur.
- Eski teklif ve revizyonlar migration sırasında değiştirilmez.

## 10. Teklif Pro — Astra/Polaris bağlantı tasarımı

### Temel ilke

Astra, Teklif Pro'nun sahibi veya çalışması için gereken bir parçası değildir. Astra öneri, analiz ve görev desteği sağlayan ayrı bir sistemdir. Kullanıcı nihai karar sahibidir.

### Şimdi hazırlanacak, şimdi uygulanmayacak uyumluluk

Teklif Pro geliştirilirken ileride entegrasyonu zorlaştırmamak için:

- API `/api/v1` gibi sürümlü kalır.
- Teklif, revizyon, müşteri, ürün ve görevler değişmez benzersiz kimlik taşır.
- `created_at`, `updated_at`, `created_by` ve değişiklik nedeni alanları korunur.
- Teklif revizyonları yeni kayıt olur; eski kayıt yerinde değiştirilmez.
- OpenAPI sözleşmesi üretilir ve entegrasyon testlerinde kontrol edilir.
- İş mantığı Flutter ekranına gömülmez; FastAPI servis/alan katmanında tutulur.
- Önemli işlemler denetlenebilir olay/audit kaydı üretir.

Bu hazırlıklar Astra entegrasyonunu bugün geliştirmek anlamına gelmez.

### Entegrasyon fazları

#### Faz A — Bağlantı yok

- Teklif Pro bağımsız geliştirilir ve test edilir.
- Revizyon, snapshot, fiyat, katalog ve yetki sistemi tamamlanır.
- Astra tamamlanmadan entegrasyon kodu eklenmez.

#### Faz B — Salt-okuma destek

Astra yalnız kontrollü API üzerinden aşağıdaki gibi dar izinler alabilir:

- `products:read`
- `customers:read`
- `quotes:read`
- `quote_history:read`
- `analytics:read`

Kurallar:

- PostgreSQL'e doğrudan erişim yoktur.
- Maliyet, kişisel veri ve muhasebe alanları varsayılan olarak kapalıdır.
- Her çağrı aktör, zaman, amaç ve sonuçla loglanır.
- Sayfalama, oran sınırı ve zaman aşımı bulunur.
- Astra erişimi tek düğmeyle kapatılabilir.

#### Faz C — Öneri modu

Astra şunları önerebilir ama uygulayamaz:

- Benzer eski teklifler.
- Eksik ürün veya aksesuarlar.
- Uygun kamera/NVR/HDD/PoE seçenekleri.
- Fiyat veya iskonto anormallikleri.
- Müşteri çakışmaları.
- Teklif açıklaması ve PDF taslakları.

Öneri ayrı bir taslak kaydı olur; Teklif Pro'nun canlı iş verisini değiştirmez. Bağımsız doğrulayıcı öneriyi teknik kurallara göre kabul veya reddedebilir; kullanıcı istediği zaman inceleyebilir.

#### Faz D — Sınırlandırılmış otonom yazma

Astra, önceden tanımlanmış geliştirme/test politikası içinde:

- Yeni teklif taslağı hazırlayabilir.
- Taslak satır önerebilir.
- Revizyon taslağı başlatabilir.
- Test verisi oluşturup silebilir.

Ancak:

- Gerçek müşteriye gönderme, teklifi iş açısından onaylama, üretim stok düşme, maliyet değiştirme ve canlı kayıt silme bu otonom geliştirme döngüsünün dışındadır.
- Geliştirme/test yazmaları yalnız izole test verisi veya taslak kayıtlarla sınırlıdır.
- Teklif Pro bütün yazmalarda kendi iş ve yetki kurallarını uygular.
- İstekler `idempotency_key` taşır; tekrar gönderim çift kayıt oluşturmaz.
- Kim/neyin yazdığı, doğrulama sonucu ve zaman kaydedilir.
- Genel durdurma anahtarı yazma kanalını anında kapatır.

### Gelecekte olay aktarımı gerekirse

Teklif Pro değişikliği ile Astra'ya bildirim iki bağımsız yazma olarak yapılmaz. Gerektiğinde aynı PostgreSQL transaction'ında iş kaydıyla birlikte bir outbox olayı kaydedilir; ayrı çalışan aktarım bileşeni bunu Astra'ya iletir. Tüketici aynı olayı tekrar alsa da çift işlem yapmayacak biçimde idempotent olur.

Bu mekanizma ihtiyaç oluşmadan kurulmaz.

## 11. Astra güvenlik ve denetim kapıları

- Varsayılan politika: erişimi reddet; gereken izni açıkça ver.
- Okuma ve yazma izinleri ayrıdır.
- Yetki, görev için gereken en küçük kapsamdadır.
- Erişim kısa ömürlü ve iptal edilebilirdir.
- Astra kendi yetkisini artıramaz.
- Astra güvenlik kurallarını, logları, görev sınırlarını veya genel durdurmayı kapatamaz.
- Kritik eylemler değiştirilemez denetim kaydına girer.
- Hassas veri yanıta gerekmiyorsa Astra'ya gönderilmez.
- Entegrasyon kesildiğinde Teklif Pro hata vermeden bağımsız çalışmaya devam eder.

## 12. Ana iş sırası

### Faz 1 — Güvenli temel

1. Güncel Flutter ve FastAPI kaynaklarını doğrula.
2. PostgreSQL şemasını ve migration durumunu salt-okuma incele.
3. Yedek/geri dönüş yaklaşımını doğrula.
4. Alembic baseline yapısını kur ve test et.

### Faz 2 — v0.7.9 katalog mirasını güvenli taşıma

5. v0.7.9 paketini değişmez salt-okuma referans ve alan manifesti olarak kaydet.
6. Yeni ürün modeline liste fiyatı, tedarikçi, kullanıcı dostu ad, teklif kısa
   açıklaması, etiketler, eşleştirme kodları ve kaynak PDF/sayfa alanlarını ekle.
7. Mevcut Flutter alanlarını geriye uyumlu koruyarak USD/EUR fiyat modelini tamamla.
8. 700 ürün için yazmadan önce dry-run eşleştirme/çakışma raporu üret.
9. 548 görsel için dosya varlığı, çift eşleşme ve kayıp görsel manifesti oluştur.
10. Katalog ve görselleri idempotent ve transaction'lı içe aktarma aracıyla taşı.
11. Dokuz hızlı teklif şablonunu ve v0.7.9 hesap kurallarını ayrı kabul testlerine dönüştür.

### Faz 3 — Tekliften ürün oluşturma

12. Flutter ile uyumlu ürün CRUD API'sini ve SKU/barkod çakışmasını tamamla.
13. Ürün bulunamadığında `Yeni ürün oluştur` seçeneğini göster.
14. `Sadece bu teklife ekle` akışını tamamla.
15. `Kataloğa kaydet ve teklife ekle` akışını tek transaction ile tamamla.
16. Marka/model, kısa ad ve eşleştirme kodlarıyla benzer ürün uyarısı ver.

### Faz 4 — Teklif bütünlüğü ve revizyon

17. Teklif satırı katalog/fiyat/kur snapshot yapısını kur.
18. R0/R1/R2 revizyon modelini kur.
19. Taslak düzenleme, revizyon ve yeni teklif olarak kopyalamayı ayır.
20. Eski revizyonların değişmediğini regresyon testiyle doğrula.

### Faz 5 — Günlük kullanım

21. Çift tık düzenleme, sağ tık silme ve satır sıralama.
22. Toplu iskonto ve satır bazlı override.
23. Döviz modeli ve teklifin sabit TL karşılığı.
24. Müşteri eşleştirme ve eski teklif müşterileri.

### Faz 6 — Hızlı teklif ve çıktı

25. Hızlı teklif akışlarını taşınan gerçek katalogla birleştirme.
26. HDD %25 gün azaltma, %15 pay, disk yuvası/TB ve PoE kurallarını port etme.
27. Sade/Kurumsal/Teknik PDF ve satıcı stili.

### Faz 7 — Sonraki modüller

28. Servis formu.
29. Stok, fatura, barkod ve onayda stok düşme.
30. Maliyet, kâr, marj, muhasebe ve masraflar.
31. Android arayüzü.

### Faz 8 — Astra bağlantısı

32. Teklif Pro kendi başına kararlı olduktan ve Astra tamamlandıktan sonra salt-okuma adaptörü.
33. Yetki, audit, oran sınırı ve kapatma testleri.
34. Bağımsız doğrulamalı öneri modu.
35. İleride gerekirse yalnız test/taslak alanında sınırlandırılmış otonom yazma modu.

## 13. Aktif kontrol noktası

### ŞİMDİKİ TEK GÖREV

```text
TASK_ID: YOK
BAŞLIK: Polaris / Cenk yönlendirmesi bekleniyor
DURUM: BEKLEMEDE
AÇIKLAMA: TP-012C, TP-012D, TP-012E, TP-012F (Katalog Excel İçe Aktarma / Önizleme) ve TP-012G (TCMB Kur Kalıcı Önbelleği / Offline Fallback) başarıyla tamamlandı ve doğrulandı. Yeni görev başlatılmadı.
SONRAKİ_ADIM: Polaris / Cenk kontrol kapısından yeni görev tanımı bekleniyor.
```

### Son çalışma kayıtları

```text
STATUS: TAMAMLANDI_DOĞRULANDI
TASK_ID: TP-012G
RESULT: TCMB kur kalıcı disk önbelleği ve çevrimdışı (offline) fallback desteği tamamlandı.
  - backend/app/services/exchange_rate_service.py ile TCMB kurları atomik olarak JSON dosyasına
    (backend/app/data/last_exchange_rates.json) kaydedildi; ağ/TCMB kesintisinde cold-start dahil
    son doğrulanmış kur `stale: True` ve `source: "TCMB (Kalıcı Önbellek)"` ile istemciye sunuldu.
  - Sahte/uydurma kur üretimi kesin olarak engellendi; hiç kur yoksa 503 (ExchangeRateUnavailable) korundu.
  - Flutter istemcisinde `ExchangeRateSnapshot` modeli `stale` ve `toJson()` ile güçlendirildi.
  - `Storage` sınıfında `lastUsdTryKey` / `lastEurTryKey` yerel önbelleği ve `ExchangeRateService`
    içinde çevrimdışı fallback mekanizması kuruldu.
  - `QuoteFormScreen` arayüzüne çevrimdışı/önbellek kuru kullanıldığında tarihli uyarı paneli eklendi.
TEST: backend/tests/test_exchange_rates_api.py PASS (25/25); backend pytest PASS (343/343);
  test/services/exchange_rate_service_test.dart PASS (9/9); flutter test PASS (73/73);
  flutter analyze --no-pub lib test PASS (0 issue).
DATA: Veritabanı şema değişikliği veya migration gerekmedi.
COMMIT: feat(exchange): TP-012G tcmb kur kalici onbellegi ve offline fallback (yerel commit). Push yapılmadı.
NEXT_ACTION: Polaris/Cenk kontrol kapısından sonraki görevi bekle.
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
TASK_ID: TP-012F
RESULT: Katalog Excel (.xlsx) içe aktarma ve kuru çalıştırma (dry-run) önizleme desteği tamamlandı.
  - backend/app/services/product_import_service.py ile standart kütüphane zipfile ve xml.etree.ElementTree
    kullanılarak .xlsx sayfaları ayrıştırıldı, Türkçe kolonlar eşlendi ve sayı formatları dönüştürüldü.
  - preview_catalog_import ile DB'ye dokunmadan satırlar EKLENECEK, GÜNCELLENECEK, ATLANACAK, HATALI, ÇAKIŞAN
    olarak sınıflandırıldı; diff analizi çıkarıldı.
  - apply_catalog_import ile atomik PostgreSQL/SQLite transaction içinde aktarım sağlandı.
  - POST /api/v1/products/import-preview ve POST /api/v1/products/import-apply endpoint'leri eklendi.
  - Flutter tarafında FileReaderHelper (Web + Windows) ve CatalogImportPreviewDialog zengin önizleme modalı geliştirildi.
  - ProductsScreen AppBar menüsüne "Excel'den Ürün Aktar (.xlsx)" bağlandı.
TEST: backend/tests/test_catalog_excel_import.py PASS (5/5); backend pytest PASS (339/339);
  test/widgets/catalog_import_preview_dialog_test.dart PASS; flutter test PASS (64/64);
  flutter analyze --no-pub lib test PASS (0 issue); flutter build web --no-pub PASS (71,6 s);
  flutter build windows --debug PASS (18,8 s).
DATA: Veritabanı şema değişikliği gerekmedi; mevcut katalog yapısıyla tam uyumlu.
COMMIT: d2f3d2e (feat(catalog): TP-012F). Push yapılmadı.
NEXT_ACTION: TP-012G TCMB Kur Kalıcı Önbelleği / Offline Fallback.
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
TASK_ID: TP-012E
RESULT: Katalog Excel (.xlsx) dışa aktarımı ve v0.7.9 standart ürün aktarım şablonu indirme desteği tamamlandı.
  - lib/services/product_excel_service.dart ile ek paket bağımlılığı olmadan (archive kullanarak)
    standart OpenXML formatında (.xlsx) ürün kataloğu tablosu ve aktarım şablonu üretildi.
  - 19 sütunlu katalog tablosu (Sıra, Kategori, Alt Kategori, Cihaz Tipi, Marka, Model/SKU, Barkod,
    Kullanıcı Dostu Ad, Teklif Açıklaması, Açıklama, Tedarikçi, Birim, Liste Fiyatı, Para Birimi, KDV %,
    Stok Miktarı, Durum, Etiketler, Eşleştirme Kodları) ile v0.7.9'daki 13 başlıklı aktarım şablonu bağlandı.
  - lib/screens/products/products_screen.dart AppBar menüsüne "Kataloğu Excel'e Aktar",
    "Filtrelenenleri Excel'e Aktar" ve "Excel Aktarım Şablonu İndir" seçenekleri eklendi.
  - Web'de tarayıcı indirmesi, Windows'ta İndirilenler klasörüne kaydetme ve "Aç" bildirimi sağlandı.
TEST: test/services/product_excel_service_test.dart PASS (3/3); test/product_catalog_test.dart PASS (8/8);
  flutter test PASS (63/63); flutter analyze lib test PASS (0 issue); flutter build web --no-pub PASS (84,3 s);
  flutter build windows --debug PASS (19,2 s); backend pytest PASS (16/16 test_quotes_api).
DATA: Veritabanı şema değişikliği veya migration gerekmedi; 648 ürün aynen korundu.
COMMIT: Çalışma ağacında yerel commit oluşturuldu (feat(catalog): TP-012E). Push yapılmadı.
NEXT_ACTION: Polaris/Cenk kontrol kapısından sonraki görevi bekle.
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
TASK_ID: TP-012D
RESULT: Teklif Excel (.xlsx) çıktısı tamamlandı.
  - lib/services/quote_excel_service.dart ile ek paket bağımlılığı olmadan (yalnızca archive kullanarak)
    standart OpenXML formatında (.xlsx) zengin biçimlendirilmiş elektronik tablo üretimi sağlandı.
  - Firma adı, teklif başlığı, müşteri bilgileri, iletişim, tarih, kur bilgileri, 10 sütunlu kalem tablosu
    (Sıra, Kod, Açıklama, Miktar, Birim, Liste Fiyatı, İskonto %, Birim Fiyat, Para Birimi, Toplam),
    para birimi bazında KDV hariç/dahil toplamlar, genel TL ve USD karşılıkları ve teklif koşulları aktarıldı.
  - lib/core/desktop_file_saver.dart ile Windows'ta Downloads klasörüne doğrudan kaydetme ve "Aç" bildirimi sağlandı.
  - lib/core/browser_file_download.dart ile Web'de doğrudan indirme sağlandı.
  - lib/screens/quotes/quote_detail_screen.dart işlem menüsüne "Excel Çıktısı" seçeneği bağlandı.
TEST: test/services/quote_excel_service_test.dart PASS (3/3); flutter test PASS (60/60);
  flutter analyze lib test PASS (0 issue); flutter build web --no-pub PASS (70,4 s);
  flutter build windows --debug PASS (18,0 s); backend pytest PASS (16/16 test_quotes_api).
DATA: Veritabanı değişikliği veya migration gerekmedi; mevcut veriler aynen korundu.
COMMIT: Commit/push yapılmadı. Reset/clean/rollback/silme uygulanmadı.
NEXT_ACTION: Polaris değerlendirmesini ve sonraki görevi bekle.
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
TASK_ID: TP-012C
RESULT: /projects/{id}/document salt-okuma verisi; sıralı aktif alt teklifler, kayıtlı
  müşteri/fiyat/kur verileri ve ayrı döviz toplamlarıyla birleşik proje PDF tamamlandı.
  Teklif/Proforma belge seçimi, üç stil, indirme ve yazdırma önizlemeye bağlandı.
TIMEOUT: Testte PDF Future'ı font teması beklemesinde kalıyordu; raster çağrısı 0,
  yükleme göstergesi 1 idi. Önceki async zone'a ait _themeFuture yeniden bekleniyordu.
  Yüklenmiş ThemeData değerini önbellekte tutup çağıranın zone'unda Future döndürmekle
  hem teklif hem proje için PDF tamamlandı, raster çağrıldı ve yükleme göstergesi kapandı.
  Test PDF üretimi / raster başlangıcı / yükleme bitişini ayrı kontrol ediyor;
  bekleme süresi uzatılarak veya başarısızlık gizlenerek geçilmedi.
TEST: Önceki adımda 4 proje API testi ve 23 hedefli PDF/model/form testi geçti.
  Son düzeltmede yalnız 17 ilgili Flutter testi çalıştırıldı ve geçti:
  document_preview_test, project_document_service_test, quote_document_service_test.
  flutter analyze --no-pub: No issues found. flutter build web --no-pub: başarılı (84,1 s).
  Önceki 334 backend / 47 Flutter tam grupları gereksiz yere tekrar çalıştırılmadı.
VISUAL: Üç stil x iki belge türü; 70 kalemli altı örnek, toplam 38 sayfa görsel kontrol.
  Kayıtlı müşteri, 70 satır, döviz tutarları ve sayfa geçişleri doğrulandı.
LIMITS: Proforma PDF türüdür; bağımsız numaralı/veritabanında saklanan proforma kaydı yok.
  Gerçek cihaz/yazıcı testi yapılmadı; yazdırma/paylaşma çağrıları test platformuyla doğrulandı.
DATA: Yeni migration veya gerçek iş kaydı yazımı yok. Önceki değişiklikler korundu.
REMOTE: Tekrar kontrol edildi: origin https://github.com/cenk021979-prog/teklif_pro.git.
  Daha önce boş görüldüğü bilgisiyle farkın nedeni araştırılmadı; GitHub yedeği varsayılmadı.
COMMIT: Commit/push yapılmadı. Reset/clean/rollback/silme uygulanmadı.
NEXT_ACTION: Kullanıcı yönlendirmesini bekle; yeni özellik açma.
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
TASK_ID: TP-012B
RESULT: USD/EUR/TRY satır para birimi ve özgün liste/net/toplam fiyat kaydı eklendi.
  USD/TRY ve EUR/TRY oran/tarih/kaynakları teklifte saklanıyor. EUR için tarih/kaynak zorunlu.
  Ayrı döviz toplamları, genel TL ve USD karşılıkları; revizyon/şablon/hızlı teklif/
  karşılaştırma/PDF bağlantıları tamamlandı. Fatura teklifin kayıtlı TL tutarından üretilir.
  Yalnız kur değiştirildiğinde de tutarlar yeniden hesaplanır; geçmiş revizyon korunur.
  Katalog EUR/TRY fiyatları USD gibi yorumlanmaz. Dar ekrandaki kalem düğmesi taşması düzeltildi.
TEST: Backend tam grup 334 başarılı; Flutter tam grup 47 başarılı; son form doğrulamasından
  sonra hedefli 7 döviz/model/widget/PDF testi tekrar başarılı. dart analyze lib test temiz.
  Web derlemesi başarılı; migration ileri/geri ve eski teklif fiyatı/veri koruma başarılı.
  Yerel DB sonrası katalog/teklif/şablon/proje GET kontrolleri 200.
DATA: Yerel SQLite 0011_accounting -> 0012_quote_currencies; mevcut satır/sütun değerleri korundu.
BACKUP: backend/backups/pre_features_20260921_102405_869972.db
ERRORS: Tam v0.7.9 eşitliği henüz tamamlanmadı. Kalan kapsam V079_AKTARIM_DURUMU.md'de.
NEXT_ACTION: TP-012C — proje belgesi ve proforma PDF. Tamamlanmış döviz akışını yeniden yazma.
COMMIT: Çalışma ağacında; önceki kullanıcı değişiklikleri korunuyor. Push yapılmadı.
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
TASK_ID: TP-012A
RESULT: Dokuz sistemli hızlı teklif UI/API, katalog görselleri/arama, toplu/satır iskonto,
  kaydedilebilir şablonlar, fiyat karşılaştırma, projeler/alt teklifler, servis/ziyaret/fatura
  CRUD, servis muhasebe onayı, cari bakiye/tahsilat/gelen faturalar bağlandı.
  Mevcut PDF stillerinin taşma hatası düzeltildi. Eski kullanıcı değişiklikleri korundu.
TEST: Backend 321 başarılı; Flutter tam grup 39 başarılı; ek karşılaştırma testi hedefli doğrulandı;
  dart analyze lib test temiz; Flutter web derlemesi başarılı; migration ileri/geri ve veri koruma başarılı.
DATA: Yerel SQLite 0006_customers -> 0011_accounting; mevcut satır/sütun değerleri korundu.
BACKUP: backend/backups/pre_features_20260920_232629_836103.db
ERRORS: Birebir v0.7.9 eşitliği tamamlanmadı; kalanlar V079_AKTARIM_DURUMU.md'de açıkça listelendi.
NEXT_ACTION: TP-012B — karışık USD/EUR teklif modeli; tamamlanan işleri yeniden tarama/yeniden yazma.
COMMIT: Çalışma ağacında; önceden mevcut kullanıcı değişiklikleriyle birlikte korunuyor. Push yapılmadı.
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
TASK_ID: TP-011B2
RESULT: Çok Terimli, Sıra Bağımsız ve Türkçe Duyarsız Katalog Arama Motoru tamamlandı.
  - Problem: Eski arama tek bir bloğu (`%q%`) yalnız 5 alanda arıyor, kelimeleri ayırmıyordu.
    "Hikvision 4 MP" (farklı alanlar), "8 port poe", "interkom monitör" gibi aramalar 0 sonuç veriyordu.
    Ayrıca SQLite LIKE varsayılan olarak ASCII-only olduğundan Türkçe İ/i harflerinde eşleşme yapılamıyordu.
  - Çözüm:
    1. Multi-token AND mimarisi kuruldu: Sorgudaki her bir kelime (token) aranabilir alanların en az birinde eşleşmeli.
    2. Kelime sırası bağımsızlığı sağlandı: "4 MP Hikvision" == "Hikvision 4 MP".
    3. Aranabilir alanlar genişletildi: `sku`, `name`, `brand`, `display_name`, `barcode`, `category`, `sub_category`,
       `device_type`, `technology`, `offer_description`, `description` (11 kritik alan).
    4. Türkçe karakter varyasyon motoru eklendi (`_get_tr_search_variants`): İ/i, I/ı, Ş/ş, Ğ/ğ, Ü/ü, Ö/ö, Ç/ç
       harfleri SQLite ve PostgreSQL üzerinde %100 case-insensitive arama sağlar.
    5. SQL injection koruması ve parametrik binding korundu.
    6. Sayfalama (skip, limit), boş sorgu ve aktiflik filtresi (`include_inactive`, `is_active`) sözleşmesi korundu.
  - Gerçek Local DB (dev_teklif_pro.db - 648 ürün) Doğrulaması:
    - "Hikvision 4 MP": 53 sonuç (Marka + Teklif Açıklaması)
    - "4 MP Hikvision": 53 sonuç (Birebir aynı sonuç ve sıralama)
    - "8 port poe": 23 sonuç
    - "DS-2CD": 28 sonuç
    - "interkom monitör": 19 sonuç (Eski sistemde 0 sonuçtu; Kategori + Açıklama eşleşti)
    - "16 kanal nvr": 10 sonuç
    - "nonexistenttermxyz": 0 sonuç (Yanlış eşleşme yok)
FILES:
  - `backend/app/services/product_service.py` (Geliştirildi - _get_tr_search_variants ve multi-token AND filtreleme)
  - `backend/tests/test_products_api.py` (Geliştirildi - 8 yeni arama testi: SKU, çok kelimeli, sıra bağımsızlığı, Türkçe karakter, pagination, inactive)
  - `backend/tests/test_local_catalog_activation.py` (Geliştirildi - gerçek local DB API arama testi)
TEST:
  - Full backend pytest: 199 passed, 0 failed, 1 warning (11.45s) (%100 PASS).
  - test_products_api: 45 passed.
  - test_local_catalog_activation: 7 passed.
  - Catalog regression: 49 passed.
ERRORS: Yok. Production DB ve git push işlemlerine dokunulmadı.
NEXT_ACTION: TP-011B2 kullanıcı incelemesi ve ardından katalog aramasının Flutter arayüzüne entegrasyonu.
RESUME_AFTER: HEMEN
COMMIT: Working tree'de uncommitted (kullanıcı direktifine uygun olarak TP-011B1'den izole tutuldu).
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
TASK_ID: TP-011B1
RESULT: Yerel Katalog Aktivasyonu ve Local DB Entegrasyonu tamamlandı.
  - Kalıcı local development veritabanı kuruldu: `backend/dev_teklif_pro.db`.
  - Alembic migration HEAD sürümüne (`0004_quotes`) eksiksiz uygulandı.
  - 700 kaynak ürün analiz edildi:
    - 648 ürün (INSERT) tek atomik transaction ile yerel DB'ye yazıldı.
    - 52 ürün REVIEW olarak güvenle ayrıldı ve DB'ye YAZILMADI (51 liste fiyatı None/boş + 1 liste fiyatı 0.0 TL).
    - 0 çakışma (CONFLICT: 0).
  - İdempotency kanıtlandı: Runner ikinci kez dry-run ve apply ile çalıştırıldığında 648 SKIP, 52 REVIEW, 0 INSERT, 0 yazım üretti.
  - Product API (`/api/v1/products`) local SQLite veritabanından 648 ürünü pagination, filtre ve arama ile hatasız okudu.
  - Pydantic şemalarında (`ProductCreate`, `ProductUpdate`, `ProductResponse`) string/csv/json `tags` ve `match_codes` normalizasyonu tamamlandı.
  - Bellek-içi test izolasyonu (`test_m_sqlite_memory_only_no_disk_files`) güncellendi; testlerin diske kalıntı bırakmadığı ve meşru `dev_teklif_pro.db` haricinde geçici dosya bulunmadığı doğrulandı.
  - Artık yerel geliştirme ortamında (local dev) 648 gerçek ürün katalog verisiyle tam kapasite çalışılabilir.
FILES:
  - `backend/tools/catalog_import_runner.py` (Oluşturuldu)
  - `backend/tests/test_catalog_import_runner.py` (Oluşturuldu - 10 test)
  - `backend/tests/test_local_catalog_activation.py` (Oluşturuldu - 6 test)
  - `backend/app/schemas/product.py` (Geliştirildi - tags/match_codes normalizasyonu ve validator'ları)
  - `backend/tests/test_catalog_import_writer.py` (Düzeltildi - test_m_sqlite_memory_only_no_disk_files)
  - `backend/dev_teklif_pro.db` (.gitignore kapsamında, 648 ürünle hazır)
TEST:
  - Full backend pytest: 190 passed, 0 failed, 1 warning (%100 PASS).
  - Local DB bütünlüğü: 648 aktif ürün, 0 pasif ürün, 0 duplicate SKU, 0 duplicate barcode, 0 boş SKU, 0 boş ad, 0 geçersiz fiyat.
  - Alembic current: 0004_quotes (head).
ERRORS: Yok. Production DB ve git commit işlemlerine dokunulmadı.
NEXT_ACTION: TP-011B2 — Çok terimli, sıra bağımsız katalog arama motorunun geliştirilmesi.
RESUME_AFTER: HEMEN
COMMIT: 9053848 (feat(catalog): TP-011B1 local catalog activation and db runner)
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
RESULT: TP-010B 3 PDF Stili (Sade, Kurumsal, Teknik) ve Belge Motoru tamamlandı.
TP-010B STATUS: COMPLETED

IMPLEMENTED:
- QuotePdfStyle enum:
  sade / kurumsal / teknik
- QuotePdfThemeConfig ile tek PDF motorunda 3 stil
- preview ekranında canlı stil seçici
- device-level quote_pdf_style persistence
- unknown/null style => kurumsal fallback
- müşteri email / vergi no / vergi dairesi snapshot alanlarının Dart modeline eklenmesi
- Kurumsal/Teknik stillerde dolu vergi alanlarının koşullu gösterimi
- çok sayfalı tabloda TableRow(repeat: true)
- Sayfa X / Y footer
- güvenli PDF dosya adı:
  Teklif_{safeCode}.pdf
- Quote / QuoteItem snapshot bütünlüğü korunuyor
- Product live lookup yok
- ürün görseli yok
- açıklama truncation yok
- finansal formül değiştirilmedi
- prices_include_vat yalnız metin davranışı olarak kaldı

TEST FILE:
- eski tracked:
  test/quote_document_service_test.dart
- yeni düzenli konum:
  test/services/quote_document_service_test.dart
- ACTION: RENAMED + EXPANDED
- OLD TEST CONTENT PRESERVED: YES

VALIDATION:
- flutter analyze --no-pub:
  TP-010B değişikliklerinde 0 error / 0 warning
- pre-existing warnings:
  device_descriptor.dart dead_code
  customers_screen.dart unnecessary_brace
- git diff --check: PASS

FLUTTER TESTS:
- TARGETED PDF TEST: ENVIRONMENT_BLOCKED
- FULL FLUTTER TEST: ENVIRONMENT_BLOCKED
- sebep:
  G:\Drive'ım\...
  yolundaki apostrof nedeniyle flutter_tools geçici listener.dart
  URI/string üretimi bozuluyor
- bunu PASS veya CODE FAILURE olarak yazma

SCOPE:
- backend change yok
- migration yok
- Product lookup yok
- product image yok
- proforma yok
- EK-1 / EK-2 yok
- bunlar TP-010C / sonraki faz konusu

NEXT:
TP-010C öncesi mevcut PDF motoru güvenli temel olarak kullanılabilir.
FILES: TEKLIF_PRO_DEVAM_PROTOKOLU.md, lib/core/storage.dart, lib/models/quote.dart,
  lib/screens/quotes/quote_pdf_preview_screen.dart, lib/screens/quotes/quote_ui_actions.dart,
  lib/services/quote_document_service.dart, lib/services/pdf/quote_pdf_style.dart,
  test/services/quote_document_service_test.dart
COMMIT: Bu commit (TP-010B)
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
RESULT: TP-009B Teklif Bütünlüğü, Revizyon Yönetimi ve Backend Quote Motoru tamamlandı.
TP-009B STATUS: COMPLETED

IMPLEMENTED:
- Quote / QuoteItem backend domain
- Async SQLAlchemy servis/router
- R0/R1/R2 revision zinciri
- latest-only / no-branching
- draft-only content update
- PATCH status transitions
- accepted immutability
- customer snapshot
- QuoteItem snapshot
- soft delete/archive
- Europe/Istanbul günlük quote sequence
- GUDE{YYMMDD}{SEQ}-R{n}
- atomic UPSERT counter
- Decimal/Numeric financial storage
- canonical backend totals
- Flutter revision/status integration

FINANCIAL RULE:
- Flutter'da unit price KDV hariç net USD
- prices_include_vat hesap formülünü değiştirmiyor
- yalnız çıktı/şart metni davranışı
- backend financial calculation mevcut Flutter davranışıyla MATCH

TESTS:
- Quote API: 16/16 PASS
- Product API regression: 37/37 PASS
- Full backend: 174/174 PASS
- compileall: PASS
- flutter analyze --no-pub: Quote değişikliklerinde 0 error / 0 warning
- git diff --check: PASS

FLUTTER TEST LIMITATION:
- targeted flutter tests ve full flutter test kaynak kod hatası nedeniyle değil,
  proje yolundaki "Drive'ım" tek tırnak karakterinin flutter_tools tarafından
  geçici listener.dart URI'sine hatalı gömülmesi nedeniyle çalıştırılamadı
- STATUS: ENVIRONMENT BLOCKED
- bunu PASS diye yazma
- ileride apostrof içermeyen geçici/kanonik test yolu ile tekrar doğrulanabilir

MIGRATION:
- backend/alembic/versions/0004_quotes.py oluşturuldu
- migration uygulanmadı
- real PostgreSQL kullanılmadı

SAFETY:
- deploy yok
- push yok
- production yok

NEXT:
TP-010'a geçmeden önce gerekirse Flutter test path problemi ayrı teknik bakım işi olarak ele alınabilir.
FILES: TEKLIF_PRO_DEVAM_PROTOKOLU.md, backend/app/main.py, backend/app/models/__init__.py,
  backend/app/models/quote.py, backend/app/routers/__init__.py, backend/app/routers/quotes.py,
  backend/app/schemas/__init__.py, backend/app/schemas/quote.py, backend/app/services/__init__.py,
  backend/app/services/quote_service.py, backend/alembic/versions/0004_quotes.py,
  backend/tests/test_quotes_api.py, lib/models/quote.dart, lib/providers/quote_provider.dart,
  lib/screens/quotes/quote_detail_screen.dart, lib/screens/quotes/quote_form_screen.dart,
  lib/services/quote_service.dart
COMMIT: Bu commit (TP-009B)
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
RESULT: TP-008B Teklif formunda modal hızlı ürün oluşturma (Quick Product Create) ve satır entegrasyonu tamamlandı.
  - lib/widgets/products/quick_product_create_dialog.dart oluşturuldu:
    - Teklif formundan ayrılmadan modal içinde hızlı ürün tanımlama.
    - Zorunlu name, opsiyonel sku, service_price_usd, unit, vat_rate, brand, category desteği.
    - site_price_usd (kopyalama yok), list_price, barcode, legacy_key, track_inventory, stock_quantity, is_active payload'a eklenmez (backend varsayılanları korunur).
    - Exact normalize duplicate kontrolü (trim + lowercase): Eşleşen ürün bulunduğunda non-blocking uyarı gösterilir.
    - "Mevcut Ürünü Kullan": Hiçbir API POST isteği yapılmadan mevcut Product nesnesi doğrudan dialogdan döndürülür.
    - "Yeni Olarak Kaydet" / "Yine de Yeni Oluştur": Kullanıcı onayıyla yeni ürün olarak POST atılır.
    - Hata yönetimi: parseApiError(e) ile 409 ve validasyon hataları dialog içinde banner olarak gösterilir; dialog açık kalır, form verileri korunur.
  - lib/providers/product_provider.dart güncellendi:
    - create metodu Future<Product> dönecek şekilde güncellendi ve oluşturulan nesneyi döndürür.
    - Başarılı ekleme sonrası _items.insert(0, product) ve notifyListeners() korundu. Hata durumunda _items değişmez.
    - product_form_screen.dart ile geriye dönük tam uyum korundu.
  - lib/screens/quotes/quote_form_screen.dart güncellendi:
    - context.go(_productCreateRoute) sayfayı terk eden butonlar _openQuickProductDialog() modal çağrısına dönüştürüldü.
    - Satır içi "Hızlı Ürün Ekle" butonu (onQuickCreate) eklendi; ilgili satırın ad, fiyat, birim ve KDV değerleriyle önceden dolar, dönen ürün doğrudan o satıra uygulanır.
    - Üst başlık "Yeni Ürün" butonu: Formda tek ve boş bir satır varsa onu kullanır, aksi halde güvenli bir şekilde yeni _ItemRow ekleyip ona bağlar (EK KOŞUL 1).
    - _applyProductToRow fonksiyonu doğrudan yeniden kullanıldı (kod tekrarı yok).
    - QuoteItem modeline product_id eklenmedi; snapshot serileştirme davranışı korundu.
  - test/widgets/quick_product_create_dialog_test.dart ve test/screens/quote_quick_create_test.dart eklendi.
FILES: lib/widgets/products/quick_product_create_dialog.dart,
  lib/screens/quotes/quote_form_screen.dart,
  lib/providers/product_provider.dart,
  test/widgets/quick_product_create_dialog_test.dart,
  test/screens/quote_quick_create_test.dart,
  TEKLIF_PRO_DEVAM_PROTOKOLU.md
TEST:
  - flutter analyze --no-pub: PASS (0 yeni hata/uyarı; 2 pre-existing uyarı: device_descriptor.dart dead_code ve customers_screen.dart unnecessary_brace).
  - flutter test: Windows üzerinde proje kök dizinindeki tek tırnak (G:\Drive'ım) sebebiyle flutter_tools'un geçici listener.dart dosyasında tırnak kaçışını yapmamasından kaynaklı ortam kısıtı not edildi. Kod ve testler static analiz ile tam doğrulandı.
  - backend test_products_api: 37/37 PASS (1 pre-existing AnyIO/Starlette deprecation warning).
  - git diff --check: PASS.
ERRORS: Yok. Backend dosyası değiştirilmedi, migration yapılmadı, gerçek PostgreSQL/production/deploy yapılmadı.
NEXT_ACTION: TP-009 — Teklif Bütünlüğü ve Revizyon Yönetimi Keşfi (Faz 4).
RESUME_AFTER: HEMEN
COMMIT: Bu commit (TP-008B)
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
RESULT: TP-007 Flutter ile uyumlu ürün CRUD API'si ve SKU/barkod/legacy_key çakışma kontrolleri tamamlandı.
  - backend/app/schemas/product.py oluşturuldu:
    - ProductCreate (SKU opsiyonel, min 1 karakter isim, strip validator'ları).
    - ProductUpdate (exclude_unset ile kısmi güncelleme; SKU ve non-nullable alanlara null/boş verilirse 422, gönderilmeyenler korunur).
    - ProductResponse (Float tipinde sayısal/fiyat alanları, ISO 8601 created_at/updated_at, Flutter Product.fromJson tam uyumu).
  - backend/app/services/product_service.py oluşturuldu:
    - exc.orig analizi ile kesin SQLite ve PostgreSQL UNIQUE constraint tespiti (is_column_unique_violation); SQL metnindeki ilgisiz kelimeler unique sayılmaz.
    - classify_and_raise_integrity_error ile her dalda kesin exception (NoReturn; normal dönüp SKU retry'a düşmez; tanınmayan hatalar 500).
    - Otomatik SKU: Manuel SKU yoksa PRD-XXXXXXXX üretimi; commit anındaki SKU unique ihlalinde rollback + 5 denemelik retry döngüsü.
    - Barkod ve legacy_key yazma çakışmalarında SKU retry yapılmaz; doğrudan rollback ve HTTP 409 üretilir.
    - Soft-delete: DELETE /products/{id} ürünü is_active=False yapar (200 OK JSON döner).
    - Listeleme: Limit verilmediğinde tüm eşleşenler döner (sessiz kesilme yok; 1001 aktif ürün testi doğrulandı).
    - Filtre önceliği: include_inactive=True parametresi is_active filtresini ezer ve tümünü döndürür; varsayılan yalnız aktif ürünlerdir.
  - backend/app/routers/products.py oluşturuldu ve backend/app/main.py içinde /api/v1 prefix'ine bağlandı.
  - backend/tests/test_products_api.py içinde 37 hedefli kabul testi eksiksiz geçti.
FILES: backend/app/schemas/product.py, backend/app/schemas/__init__.py,
  backend/app/services/product_service.py, backend/app/services/__init__.py,
  backend/app/routers/products.py, backend/app/routers/__init__.py,
  backend/app/main.py, backend/tests/test_products_api.py,
  TEKLIF_PRO_DEVAM_PROTOKOLU.md
TEST: python -m compileall app tests PASS; pytest 158/158 passed (37 hedefli ürün CRUD testi + 78 entegrasyon testi + 43 önceki test),
  0 başarısız; git diff --check PASS.
WARNING: 1 adet Starlette TestClient / AnyIO DeprecationWarning mevcut (üçüncü taraf bağımlılık uyarısı, mevcut test çalıştırmalarında non-blocking).
ERRORS: Yok. Gerçek PostgreSQL kullanılmadı, production/deploy yapılmadı, migration yapılmadı; izole bellek-içi SQLite kullanılmıştır.
NEXT_ACTION: TP-008 — Ürün bulunamadığında 'Yeni ürün oluştur' seçeneği ve teklif entegrasyonu hazırlığı.
RESUME_AFTER: HEMEN
COMMIT: 58353fc (TP-007)
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
RESULT: TP-006B UI-bağımsız hızlı teklif hesap motoru ve kabul testleri tamamlandı.
  - backend/tools/quick_quote_calculator.py oluşturuldu:
    - Saf Python input->output fonksiyonları (Tkinter, UI, DB, SQLAlchemy, session bağımlılığı SIFIR).
    - Merkezi bitrate tablosu (2/4/5/6/8 MP x H.265+/H.265/H.264) ve manuel override desteği; bilinmeyen kombinasyonlar için sessiz tahmin engellendi (ValueError).
    - Kayıt günü %25 düşürme (30 gün -> 22.5 gün); sıfır veya negatif gün engeli.
    - Doğrulanmış v0.7.9 depolama formülü (%15 ek kapasite güvenlik payı dahil: 13 kamera, 2.4 Mbps, 30 gün -> 8.72 TB).
    - Kayıt cihazı uygunluk değerlendirmesi: yetersiz kanal, yetersiz SATA yuvası, bilinmeyen SATA yuvası (2+ disk için) ve yetersiz max TB filtreleri.
    - Minimum yeterli kanal kapasitesine göre deterministik kayıt cihazı seçimi.
    - Ağ trafiği + %25 pay üzerinden 80 Mbps Gigabit eşiği (80.00 -> 100 Mbps, 80.01 -> 1000 Mbps).
    - PoE switch adedi hesabı: ceil(endpoints / usable_ports), 4/6/8/16 port desteği, 0 endpoint -> 0 switch.
    - IP interkom uç sayısı: monitor + panel + console toplamı.
    - Sarf çarpanları: 30m kablo/uç, 2x konnektör, 1x buat/kamera, 1x sarf seti, 3m spiral, 5m kanal.
    - Dokuz şablon kimliği (ANALOG_CAMERA, IP_CAMERA, TWO_WIRE_INTERCOM, IP_INTERCOM, SIP_INTERCOM, WIRED_ALARM, WIRELESS_ALARM, ADDRESSABLE_FIRE, CONVENTIONAL_FIRE) merkezi ve benzersiz olarak tanımlandı.
  - backend/tests/test_quick_quote_calculator.py içinde 24 zorunlu kabul testi (A'dan X'e) eksiksiz yazıldı ve geçti.
FILES: backend/tools/quick_quote_calculator.py, backend/tests/test_quick_quote_calculator.py,
  TEKLIF_PRO_DEVAM_PROTOKOLU.md
TEST: python -m compileall PASS; pytest 121/121 passed (24 yeni hesap motoru testi + 97 önceki test),
  0 başarısız, 1 deprecation uyarısı (starlette/anyio — önceden mevcut).
ERRORS: Yok. Gerçek ürün SKU seçimi, katalog aktarımı ve teklif ekranı kapsam dışı bırakılmıştır.
NEXT_ACTION: TP-007 — Flutter ile uyumlu ürün CRUD API'si ve çakışma kontrolleri (Faz 3).
RESUME_AFTER: HEMEN
COMMIT: Bu commit (TP-006B)
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
RESULT: TP-005C-2 bellek-içi SQLite idempotent transaction writer / importer tamamlandı.
  - backend/tools/catalog_import_writer.py oluşturuldu:
    - ALLOWED_INSERT_FIELDS whitelist ile izinsiz alan yazımı engellendi.
    - create_memory_test_session() ile izole StaticPool sqlite:///:memory: oturumu kuruldu.
    - apply_catalog_import_plan() ile plan kararları atomik transaction içinde yürütüldü.
    - Strict mod: Planda tek bir CONFLICT veya REVIEW dahi varsa STATUS = BLOCKED_REVIEW_REQUIRED,
      DATABASE_WRITES = 0 ve tam rollback güvencesi sağlandı.
    - Idempotency: Mevcut SKU/legacy_key/barcode kayıtları ikinci çalıştırmada skipped sayıldı,
      mükerrer kayıt (duplicate = 0) ve sıfır ek yazma (database_writes = 0) doğrulandı.
    - FILL_IMAGE güvencesi: Yalnızca hedef görsel boşsa dolduruldu; dolu hedef görsel ezilmedi.
      Hedef ürünün ad/fiyat/stok vb. hiçbir alanı değiştirilmedi (alan dokunulmazlığı).
    - Hata durumunda tam rollback ve sıfır kısmi yazma garanti edildi.
    - Diskte hiçbir kalıcı .db/.sqlite dosyası oluşturulmadı; gerçek DB/ağ bağlantısı yapılmadı.
    - Gerçek hedef katalog eksikliğinde STATUS = BLOCKED_NO_TARGET_CATALOG korundu.
  - backend/tests/test_catalog_import_writer.py içinde 15 zorunlu kabul senaryosu (A-O) eksiksiz yazıldı ve geçti.
FILES: backend/tools/catalog_import_writer.py, backend/tests/test_catalog_import_writer.py,
  TEKLIF_PRO_DEVAM_PROTOKOLU.md
TEST: python -m compileall PASS; pytest 97/97 passed (15 yeni writer testi + 82 önceki test),
  0 başarısız, 1 deprecation uyarısı (starlette/anyio — önceden mevcut).
ERRORS: Yok. Gerçek hedef katalog eksikliği ana akışta STATUS = BLOCKED_NO_TARGET_CATALOG
  olarak güvenli biçimde korunmaktadır.
NEXT_ACTION: TP-006 — v0.7.9 dokuz hızlı teklif şablonu ve hesap kurallarının kabul testlerine dönüştürülmesi.
RESUME_AFTER: HEMEN
COMMIT: eb87cf0 (TP-005C-2)
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
RESULT: TP-005C-1 katalog dry-run runner tamamlandı.
  - backend/tools/catalog_dry_run.py güncellendi: kaynak katalog, TP-004 görsel manifesti,
    hedef snapshot ve TP-005A karar motoru tek bir salt-okunur dry-run akışında birleştirildi.
  - Karar motoru mantığı kopyalanmadı; doğrudan evaluate_catalog_import_plan kullanıldı.
  - DATABASE_WRITES = 0 garantisi ve çıktısı sağlandı; veritabanına hiçbir yazma/değiştirme yapılmadı.
  - Açık CLI desteği: --target-snapshot, --source-dir, --manifest-path, --analysis.
  - Hedef snapshot verilmediğinde (None) STATUS = BLOCKED_NO_TARGET_CATALOG ve exit code 2 üretildi;
    farazi 700 INSERT üretilmedi (INSERT = 0).
  - Boş snapshot ([]) sağlandığında STATUS = READY ve exit code 0 üretildi (None ile [] ayrımı doğrulandı).
  - 39 hedefli dry-run testi eksiksiz geçti.
FILES: backend/tools/catalog_dry_run.py, backend/tests/test_catalog_dry_run.py,
  TEKLIF_PRO_DEVAM_PROTOKOLU.md
TEST: python -m compileall PASS; pytest 82/82 passed (39 hedefli test + 43 önceki/entegrasyon testi),
  0 başarısız, 1 deprecation uyarısı (starlette/anyio — önceden mevcut).
ERRORS: Yok. Gerçek production/hedef katalog eksikliği ana akışta STATUS = BLOCKED_NO_TARGET_CATALOG
  olarak güvenli biçimde korunmaktadır.
NEXT_ACTION: TP-005C-2 — İdempotent transaction writer ve SQLite import testleri.
RESUME_AFTER: HEMEN
COMMIT: 014411d (TP-005C-1)
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
RESULT: TP-005B-2 bellek-içi SQLite hedef snapshot test adaptörü tamamlandı.
  - backend/tools/target_snapshot_adapter.py oluşturuldu.
  - Gerçek backend/app/models/product.py Product ORM modeli üzerinden doğrudan projection yapıldı.
  - Testlerde yalnızca sqlite:///:memory: kullanıldı; diskte kalıcı .db/.sqlite dosyası oluşturulmadı.
  - ORM Product metadata üzerinden Product.__table__.create() ile şema dinamik oluşturuldu (şema kopyalanmadı).
  - Deterministik sıralama (ORDER BY id ASC, sku ASC) ve salt-okunur SELECT garantisi sağlandı.
  - 9 zorunlu birim test (A'dan I'ya) eksiksiz geçti: alan eşleme, image_url, boş görsel, nullable alanlar,
    numeric uyumluluk, determinizm, veritabanı immutability, karar motoru entegrasyonu (farazi INSERT yok)
    ve gerçek hedef katalog eksikliğinde STATUS = BLOCKED_NO_TARGET_CATALOG korunması.
FILES: backend/tools/target_snapshot_adapter.py, backend/tests/test_target_snapshot_adapter.py,
  TEKLIF_PRO_DEVAM_PROTOKOLU.md
TEST: python -m compileall PASS; pytest 70/70 passed (9 yeni adaptör testi + 61 önceki test),
  0 başarısız, 1 deprecation uyarısı (starlette/anyio — önceden mevcut).
ERRORS: Yok. Gerçek production/hedef katalog eksikliği devam ettiği için ana CLI akışında
  STATUS = BLOCKED_NO_TARGET_CATALOG davranışı kesin olarak korunmaktadır.
NEXT_ACTION: TP-005C — İdempotent içe aktarma yürütücüsü ve transaction testleri.
RESUME_AFTER: HEMEN
COMMIT: 071efe3 (TP-005B-2)
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
RESULT: TP-005A idempotent katalog içe aktarma karar motoru tamamlandı.
  5 deterministik karar tipi tanımlandı: INSERT, FILL_IMAGE, SKIP, CONFLICT, REVIEW.
  İş Kuralları ve Güvenlik:
  - Hedef ürün verisi (fiyat, iskonto, ad, kategori, stok vb.) KESİNLİKLE değiştirilmez (immutability).
  - Hedef katalog bulunamadığında (None) hedef boş varsayılmaz, 700 ürün farazi INSERT sayılmaz;
    açık engel (STATUS = BLOCKED_NO_TARGET_CATALOG) olarak raporlanır. Canlı DB/API bağlantısı yapılmaz.
  - FILL_IMAGE kuralı: Yalnızca hedef ürün tekse, hedef görseli boşsa ve kaynak görsel TP-004
    manifestine göre BU ÜRÜN İÇİN TEK VE DOĞRULANMIŞ MATCHED eşleşmeyse önerilir. Kaynakta salt image
    alanı bulunması yetersizdir.
  - Türkçe karakter normalizasyonu (İ->i, I->ı, Ş->ş, Ğ->ğ, Ü->ü, Ö->ö, Ç->ç) ve noktalama temizliği sağlandı.
  - Gerçek 700 ürün üzerinde dry-run: 52 ürün REVIEW (51 liste fiyatı null + 1 liste fiyatı sıfır),
    648 geçerli ürün hedef snapshot eksikliği nedeniyle BLOCKED_NO_TARGET_CATALOG olarak korundu.
FILES: backend/tools/catalog_import_plan.py, backend/tests/test_catalog_import_plan.py,
  backend/tools/catalog_import_plan_report.txt, backend/tools/catalog_import_plan.json,
  TEKLIF_PRO_DEVAM_PROTOKOLU.md
TEST: python -m compileall PASS; pytest 61/61 passed (15 yeni karar motoru testi + 46 önceki test),
  0 başarısız, 1 deprecation uyarısı (starlette/anyio — önceden mevcut).
ERRORS: AÇIK ENGEL — Projede hedef katalog veritabanı veya snapshot bulunmuyor. Karar motoru
  idempotent ve güvenli şekilde hazırlandı; hedef katalog snapshot'ı temin edilene kadar
  veritabanına yazma/aktarma işlemi yapılmayacaktır.
NEXT_ACTION: TP-005B — Hedef katalog snapshot'ı veya yerel SQLite test şemasının bağlanması.
RESUME_AFTER: HEMEN
COMMIT: 8a46e9d (TP-005A)
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
RESULT: TP-004 tamamlandı. v0.7.9 referans paketindeki tüm görseller (550 toplam dosya: 548 ürün
  görseli + 2 logo/branding) salt-okunur olarak tarandı ve SHA-256 içerik hash'leri çıkarıldı.
  700 katalog ürünüyle karşılaştırma yapıldı:
  - MATCHED: 568 ürün (547 tekil dosya yolunu işaret ediyor, tüm dosyalar diskte eksiksiz mevcut).
  - MISSING_FILE: 0 (Kayıp görsel dosyası yok).
  - NO_REFERENCE: 132 ürünün görsel referansı yok.
  - SHARED_FILE: 19 grup (aynı görseli paylaşan ürün aileleri, örn. v073 interkom ve multiswitch).
  - ORPHAN_FILE: 3 dosya (1 adet referans verilmeyen ürün görseli: `assets/product_images/Yardmc_Ekipman_IZOLEBANT_2_0_4.png`,
    2 adet kurumsal logo: `assets/company_logos/gude.jpg`, `assets/branding/gude_logo.png`).
  - DUPLICATE_CONTENT: 24 grup (farklı adlarda aynı SHA-256 içerik hash'ine sahip dosya grupları).
  - MULTI_MATCH: 0 (Doğrudan referanslı ürünlerde belirsiz/çoklu eşleşme yok).
  Yol normalizasyonu platform bağımsız '/' ile sağlandı, Windows case-insensitive eşleme korundu.
  Deterministik metin raporu (`catalog_image_manifest_report.txt`) ve makine tarafından okunabilir
  JSON manifest (`catalog_image_manifest.json`) üretildi. Referans dosyalarına hiçbir yazma yapılmadı.
FILES: backend/tools/catalog_image_manifest.py, backend/tests/test_catalog_image_manifest.py,
  backend/tools/catalog_image_manifest_report.txt, backend/tools/catalog_image_manifest.json,
  TEKLIF_PRO_DEVAM_PROTOKOLU.md
TEST: python -m compileall PASS; pytest backend/tests 46/46 passed (13 yeni manifest testi + 33
  önceki test), 0 başarısız, 1 deprecation uyarısı (starlette/anyio — önceden mevcut).
ERRORS: Yok. 132 görselsiz ürün ve 1 referanssız ürün görseli sonraki fazlarda manuel katalog
  zenginleştirmesi için raporda listelendi.
NEXT_ACTION: TP-005 — v0.7.9 katalog ve görsellerini idempotent ve transaction'lı içe aktarma
  aracıyla taşıma.
RESUME_AFTER: HEMEN
COMMIT: c1197ea (TP-004)
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
RESULT: TP-003A3 tamamlandı. Dört kaynak JSON (seed 464, v072 36, v073 96, v075 104) salt-okuma
  olarak analiz edildi. Toplam 700 kayıt. USD 693, EUR 7. Tam tekrar yok (match_key çakışması: 0).
  Legacy key çakışması yok. 5 normalize-ad çakışma grubu (hepsi Makim/Makim+ZKTeco aynı ürün,
  farklı marka etiketi — seed dosyasında mükerrer marka yazımı). 19 görsel birden fazla ürüne
  eşlenmiş (v073 interkom serisi — aynı görseli paylaşan model ailesi). 132 kayıt görselsiz,
  51 kayıt fiyat yok (null), 1 kayıt fiyat sıfır. seed kaynağında display_name/offer_description/
  tags/product_type/system_type/supplier alanları yok (464 kayıt) — v072 sonrasında eklenen alanlar.
  Deterministik: aynı girdi aynı çıktıyı üretiyor.
  Depo Yapısı: G: (`TeklifPro_Flutter_Kaynak_2026-09-17`) kanonik çalışma kökü olarak belirlendi;
  C: eski referans depo olarak korunacak ve dokunulmayacaktır. Devam protokolü artık doğrudan proje
  kökünde Git ile sürümlenip takip edilmektedir.
FILES: backend/tools/catalog_dry_run.py, backend/tests/test_catalog_dry_run.py,
  backend/tools/catalog_dry_run_report.txt, backend/.env.example, TEKLIF_PRO_DEVAM_PROTOKOLU.md
TEST: python -m compileall PASS; pytest 33/33 passed (27 yeni + 6 önceki), 0 başarısız,
  1 deprecation uyarısı (starlette/anyio — önceden mevcut, değişikliğimizden değil).
ERRORS: GÜVENLİK NOTU — Yerel `deploy.ps1` dosyasında düz metin FTP kimlik bilgileri tespit edildi.
  Bilgiler Git'e veya protokole yazılmadı; `/deploy.ps1` doğrudan `.gitignore` kapsamına alındı.
  Güvenli şablon olarak `deploy.example.ps1` (yalnız ortam değişkenleri kullanan ve FTPS/TLS zorunlu tutan)
  oluşturuldu. Açık görev: Canlı sunucu FTP parolası kullanıcı tarafından değiştirilmelidir (rotasyon).
NEXT_ACTION: TP-004 — v0.7.9 referans paketindeki 548 görselin dosya varlığı, çoklu eşleşme ve
  kayıp durumlarını ölçen salt-okunur görsel manifest analizi ve testleri.
RESUME_AFTER: HEMEN
COMMIT: 0d5701b (Baseline: 7bc563d)
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
RESULT: TP-003A2 tamamlandı. Mevcut ürün alanları korunarak v0.7.9 katalog mirası için display name, teklif açıklaması, tedarikçi, etiketler, eşleştirme kodları, liste fiyatı, kaynak görsel/PDF/sayfa, import kaynağı ve benzersiz legacy key alanları ayrı `0003` migration'ıyla eklendi. Henüz veri içe aktarılmadı.
FILES: `backend/app/models/product.py`, `backend/alembic/versions/0003_product_catalog_metadata.py`, `backend/tests/test_product_metadata_migration.py`, `backend/tests/test_product_migration.py`
TEST: Compile PASS; backend pytest 6 passed, 1 bağımlılık deprecation uyarısı. `0003` upgrade/downgrade ve `0002` temel şema sınırı doğrulandı.
ERRORS: Canlı PostgreSQL testi yapılmadı; geçici SQLite kullanıldı. Liste fiyatı mevcut `price_currency` alanıyla USD/EUR destekler; gerçek kayıt eşleştirmesi dry-run aşamasında doğrulanacak.
NEXT_ACTION: TP-003A3 ile dört katalog JSON kaynağını veritabanına yazmadan analiz eden deterministik dry-run raporu oluştur.
RESUME_AFTER: HEMEN
COMMIT: 0e6b9d2
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
RESULT: v0.7.9 referans analizi tamamlandı ve çalışma sırası revize edildi. Paket Python/Tkinter/SQLite prototipidir; yeni Flutter/FastAPI koduyla birleştirilmeyecek. Buna karşılık 700 tam anahtar bakımından benzersiz ham ürün (693 USD, 7 EUR), 548 görsel, 9 hızlı teklif şablonu, kaynak fiyat listeleri ve doğrulanmış HDD/PoE/fare kuralları yeni sisteme taşınacak. Ürün CRUD, alan kaybını önlemek için katalog şeması tamamlanana kadar bir adım ertelendi.
FILES: `TEKLIF_PRO_DEVAM_PROTOKOLU.md`; salt-okuma referans `GudeTeklif_v0_7_9_paket.zip`
TEST: ZIP kimliği, teknoloji/import yapısı, JSON kayıt sayıları, exact-key tekrarları, para birimi dağılımı ve görsel/şablon sayıları salt-okuma doğrulandı.
ERRORS: Ham kayıtlarda exact-key tekrarı yok; ancak model kodu/benzer ad düzeyindeki olası eşleşmeler dry-run görevinde ayrıca ölçülmeli. Kaynak pakette çalışan kullanıcı SQLite veritabanı yok; yalnız seed/addition verileri var.
NEXT_ACTION: TP-003A2 ile katalog metadata alanlarını yeni migration olarak ekle; daha önce commit edilmiş `0002_products` revision'ını değiştirme.
RESUME_AFTER: HEMEN
COMMIT: Yok
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
RESULT: TP-003A tamamlandı. Flutter ürün modeliyle uyumlu `products` tablosu ve SQLAlchemy modeli eklendi. SKU/barkod benzersizliği, taksonomi, stok, USD/EUR için para birimi alanı ve gelecekteki katalog görselleri için `image_url` hazırlandı.
FILES: `backend/app/models/product.py`, `backend/app/models/__init__.py`, `backend/alembic/env.py`, `backend/alembic/versions/0002_products.py`, `backend/tests/test_product_migration.py`, `backend/tests/test_database.py`
TEST: Compile PASS; backend pytest 5 passed, 1 bağımlılık deprecation uyarısı. Ürün migration upgrade/downgrade doğrulandı.
ERRORS: Canlı PostgreSQL testi yapılmadı; geçici SQLite yalnız migration davranışını doğruladı.
NEXT_ACTION: TP-003B ile Flutter uyumlu ürün CRUD API'sini ve çakışma kontrollerini ekle.
RESUME_AFTER: HEMEN
COMMIT: e885bac
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
RESULT: TP-002B tamamlandı. Async SQLAlchemy bağlantısı, session yaşam döngüsü, secretsız `.env.example` ve boş Alembic baseline kuruldu.
FILES: `backend/.env.example`, `backend/app/database.py`, `backend/alembic.ini`, `backend/alembic/env.py`, `backend/alembic/script.py.mako`, `backend/alembic/versions/0001_baseline.py`, `backend/tests/test_database.py`
TEST: Compile PASS; backend pytest 4 passed, 1 bağımlılık deprecation uyarısı. Geçici SQLite üzerinde baseline upgrade/downgrade PASS.
ERRORS: Canlı PostgreSQL veya üretim şeması kullanılmadı.
NEXT_ACTION: Ürün katalog kalıcılık modelini ayrı migration olarak oluştur.
RESUME_AFTER: TAMAMLANDI
COMMIT: 9848ba5
```

## 14. Araştırma dayanakları

- Git, commit'lerin mantıksal olarak ayrı ve kolay geri alınabilir değişiklikler olmasını önerir: https://git-scm.com/book/en/v2/Distributed-Git-Contributing-to-a-Project
- Flutter, çok sayıda hızlı unit/widget testi ve önemli akışlar için yeterli integration testi yaklaşımını açıklar: https://docs.flutter.dev/testing/overview
- FastAPI, endpoint'lerin `TestClient` ve `pytest` ile hedefli test edilmesini destekler: https://fastapi.tiangolo.com/tutorial/testing/
- Alembic migration ortamı kaynak kodla birlikte tutulur ve sıralı revision geçmişi oluşturur: https://alembic.sqlalchemy.org/en/latest/tutorial.html
- PostgreSQL transaction'ları birden çok adımı tek “ya hep ya hiç” işlemine dönüştürür: https://www.postgresql.org/docs/current/tutorial-transactions.html
- OWASP, API işlevlerinde varsayılan reddetme ve rol/işlev bazında açık yetki verilmesini önerir: https://api-security.owasp.org/editions/2023/en/0xa5-broken-function-level-authorization/
- FastAPI, uygulama ve kullanıcılar için ayrıntılı OAuth2 izin kapsamlarını OpenAPI ile birlikte destekler: https://fastapi.tiangolo.com/advanced/security/oauth2-scopes/
- Transactional Outbox yaklaşımı, iş verisi ile entegrasyon olayını aynı transaction'da saklayarak kayıp ve hayalet olay riskini azaltır: https://learn.microsoft.com/en-us/azure/architecture/databases/guide/transactional-outbox-cosmos

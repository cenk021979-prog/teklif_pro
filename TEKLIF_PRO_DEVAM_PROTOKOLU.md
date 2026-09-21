# TEKLİF PRO — GELİŞTİRME, DEVAM VE ÇALIŞMA PROTOKOLÜ

Sürüm: 2.1
Tarih: 21.09.2026
Durum: Sadeleştirilmiş ve Güncellenmiş Otonom Geliştirme Protokolü

---

## 1. Ana Hedef

Teklif Pro'yu küçük, test edilebilir, geriye uyumlu ve geri alınabilir parçalarla geliştirmek; token, süre, cihaz veya oturum değişimlerinde aynı noktadan kesintisiz devam etmek.

Teklif Pro bağımsız bir ticari masaüstü ve web uygulamasıdır. Gelecekte Astra/Polaris'ten analiz, denetim ve görev desteği alabilir; ancak temel çalışması Astra'ya bağımlı değildir.

---

## 2. Mimari ve Çalışma Sınırları

- **Kanonik Çalışma Kökü:** `E:\teklif_pro` (kullanıcının güncel geliştirme alanı).
- **Referans Paket:** `E:\teklif_pro\GudeTeklif_v0_7_9_paket` (salt-okunur referans; katalog, görsel, kural ve şablon kaynağıdır; içine yazılmaz, kod birleştirilmez).
- **Eski Depo:** `C:\Users\mehmetcenk\teklif_pro` (eski referans kopyadır; dokunulmaz, değiştirilmez, commit yapılmaz).
- **Teknoloji Yığını:** Flutter (İstemci - Web & Windows Native) + FastAPI (Python Backend - SQLite yerel, PostgreSQL hedef sunucu).
- **Veri Güvenliği:** Mevcut ürün (648 kayıt), müşteri, teklif ve revizyon verileri korunur; sahte/uydurma kur veya veri üretilmez.

---

## 3. Otonom Çalışma Modeli ve Yetki Sınırları

Geliştirici asistan (Güneş) ve denetçi/yönetici katmanı (Polaris & Cenk) arasındaki iş bölümü aşağıdaki kesin kurallara göre yürütülür:

### 3.1 Güneş'in Kesintisiz Otonom Yetkileri (Ara İzin İstenmez)
Güneş, kendisine tanımlanan bir görev grubu üzerinde çalışırken aşağıdaki adımları kullanıcıya ara sorular sormadan baştan sona tamamlar:
1. **Kod ve Proje İnceleme:** Proje içi dosyaları okumak, `Get-ChildItem`, `Select-String`, `git status`, `git diff`, `git log` kontrolleri yapmak.
2. **Kaynak Kod Düzenleme:** Flutter/Dart ve Python kaynak kodlarını düzenlemek, yeni kaynak, model, servis ve yardımcı dosyalar oluşturmak.
3. **Test Geliştirme ve Koşma:** Unit, widget, entegrasyon testleri yazmak; `flutter test` ve `pytest` çalıştırmak.
4. **Kalite ve Statik Analiz:** `flutter analyze` çalıştırmak, linter ve tip uyarılarını gidermek.
5. **Derleme ve Build:** Flutter Web (`flutter build web`) ve Windows Native Debug (`flutter build windows --debug`) derlemelerini üretmek.
6. **Yerel Veritabanı ve Servis İşlemleri:** Yerel test veritabanında migration (`alembic`) çalıştırmak, yerel 127.0.0.1 backend ve frontend smoke kontrollerini yapmak.
7. **Yerel Git Commit:** Tamamlanan ve tüm testlerden geçen görevi yerel depoda izole ve açıklayıcı commit ile kaydetmek (`git commit`).
8. **Dokümantasyon:** `GUNES_KOD_DEGISIKLIKLERI.md`, `TEKLIF_PRO_DEVAM_PROTOKOLU.md` ve `V079_AKTARIM_DURUMU.md` dosyalarını senkronize etmek.
9. **Final Rapor:** Görev tamamlandığında Polaris ve Cenk'e doğrulanmış test kanıtları, derleme süreleri ve commit detaylarını içeren kapsamlı final raporunu sunmak.

### 3.2 Polaris ve Cenk Denetim Kapısı (Ayrı Kontrol Noktaları)
Aşağıdaki işlemler Güneş'in otonom yetki sınırları dışındadır ve kesinlikle Polaris / Cenk açık onayına tabidir:
- **`git push`:** Uzak sunucuya (`origin main`) kod göndermek.
- **Production Deploy:** Canlı sunucuya dağıtım veya dış sistemleri etkileyen işlemler.
- **Yıkıcı Git İşlemleri:** `git reset`, `git clean`, `git checkout .`, rollback işlemleri.
- **Dosya Silme:** Geçici test dosyaları hariç proje dosyalarını veya dizinlerini silmek.
- **Kapsam Dışı Göreve Başlama:** Verilen görev tamamlanıp raporlandıktan sonra onay almadan yeni bir özelliğe geçmek.

---

## 4. Devam Komutu

Yeni oturumda veya devam edildiğinde kullanıcının şu kısa komutu yeterlidir:

> **Teklif Pro'ya devam et; `TEKLIF_PRO_DEVAM_PROTOKOLU.md` dosyasından başla.**

Asistan bu komutu aldığında:
1. Bu dosyadaki `AKTİF KONTROL NOKTASI` bölümünü okur.
2. `git status` ile çalışma ağacını doğrular.
3. Yalnızca tanımlı açık görev üzerinde çalışır; tamamlanmış görevleri tekrar yapmaz.
4. İşi baştan sona test edip derleyerek yerel commit'ini atar ve final raporunu sunar.

---

## 5. Tek Görev Paketi Standardı

Her görev aşağıdaki alanlarla tanımlanır:

```text
TASK_ID: TP-XXX
BAŞLIK: Tek ve ölçülebilir sonuç
DURUM: HAZIR | ÇALIŞILIYOR | TESTTE | TAMAMLANDI_DOĞRULANDI | BLOKE
AMAÇ: Bu parçanın neden gerekli olduğu
KAPSAM: Değiştirilecek dosyalar ve alanlar
KABUL: Tamamlandı sayılması için nesnel kriterler
TEST: Çalıştırılacak hedefli test komutları
GERİ_ALMA: Sorun anında izole geri dönüş yöntemi
```

---

## 6. Çalışma ve Doğrulama Zinciri

1. **Uygulama:** En küçük güvenli değişiklik yapılır; mevcut veriler ve geriye dönük uyumluluk korunur.
2. **Hedefli Test:** İlgili birim/widget/API testleri çalıştırılır.
3. **Regresyon & Statik Analiz:** `flutter analyze --no-pub lib test`, `flutter test` ve `pytest` çalıştırılarak sıfır hata doğrulanır.
4. **Derleme:** Web ve Windows Debug derlemeleriyle runtime bütünlüğü kontrol edilir.
5. **Kayıt ve Yerel Commit:** Değişiklikler `GUNES_KOD_DEGISIKLIKLERI.md` ve protokole yazılır; yerel `git commit` oluşturulur.
6. **Rapor:** Polaris/Cenk denetimi için final raporu verilir; yönlendirme beklenir.

---

## 7. Veritabanı ve Şema Kuralları

- Veritabanı hedefi PostgreSQL, yerel geliştirme SQLite'tır; backend Async SQLAlchemy kullanır.
- Tüm şema değişiklikleri Alembic revision dosyaları ile sürümlenir; `create_all()` tablo güncelleme amacıyla kullanılmaz.
- Kritik veri yazımları (örn. ürün oluşturma ve teklife ekleme, Excel aktarımı) tek atomik transaction içinde yapılır.
- Eski teklifler, revizyonlar ve müşteri kayıtları migration veya aktarımlarda asla değiştirilmez/ezilmez.

---

## 8. Astra / Polaris Entegrasyon İlkeleri

- Teklif Pro, Astra kapalıyken tüm temel işlevlerini bağımsız olarak sürdürür.
- Astra, veritabanına doğrudan bağlanamaz; yalnızca sürümlü API (`/api/v1`) üzerinden yetkilendirilmiş erişim sağlayabilir.
- Varsayılan politika: erişimi reddet; gereken izni açıkça ver.

---

## 9. Aktif Kontrol Noktası

### ŞİMDİKİ TEK GÖREV

```text
TASK_ID: YOK
BAŞLIK: Polaris / Cenk yönlendirmesi bekleniyor
DURUM: BEKLEMEDE
AÇIKLAMA: TP-012E (Katalog Excel Dışa Aktarma), TP-012F (Katalog Excel İçe Aktarma / Önizleme) ve TP-012G (TCMB Kur Kalıcı Önbelleği / Offline Fallback) başarıyla tamamlandı, test edildi, derlendi ve yerel commit'leri atıldı.
SONRAKİ_ADIM: Polaris / Cenk kontrol kapısından yeni görev tanımı bekleniyor.
```

---

## 10. Son Tamamlanan Görevlerin Özeti

*(Ayrıntılı görev geçmişi ve dosya bazlı değişiklik dökümü `GUNES_KOD_DEGISIKLIKLERI.md` dosyasında ve Git geçmişinde tutulmaktadır.)*

```text
STATUS: TAMAMLANDI_DOĞRULANDI
TASK_ID: TP-012G
BAŞLIK: TCMB Kur Kalıcı Disk Önbelleği ve Çevrimdışı (Offline) Fallback
SONUÇ:
  - TCMB kurları backend/app/data/last_exchange_rates.json dosyasına atomik kaydedildi.
  - Ağ kesintisinde cold-start dahil son doğrulanmış kur `stale: true` ve "TCMB (Kalıcı Önbellek)" ile sunuldu.
  - Sahte/uydurma kur üretimi kesin olarak engellendi (hiç kur yoksa 503 korundu).
  - Flutter ExchangeRateSnapshot modeline stale desteği ve Storage'a yerel önbellek eklendi.
  - QuoteFormScreen arayüzüne tarihli çevrimdışı uyarı paneli entegre edildi.
TEST: backend pytest 25/25 PASS (tam grup 343/343 PASS); flutter test 9/9 PASS (tam grup 73/73 PASS); flutter analyze 0 issue.
COMMIT: 5aa5825 (feat(exchange): TP-012G tcmb kur kalici onbellegi ve offline fallback). Push yapılmadı.
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
TASK_ID: TP-012F
BAŞLIK: Katalog Excel (.xlsx) İçe Aktarma ve Kuru Çalıştırma (Dry-Run) Önizlemesi
SONUÇ:
  - Sıfır ek kütüphane bağımlılığı ile standart OpenXML (.xlsx) ayrıştırıcı geliştirildi.
  - Veritabanına dokunmadan satırlar EKLENECEK, GÜNCELLENECEK, ATLANACAK, HATALI, ÇAKIŞAN olarak sınıflandırıldı.
  - Değişen fiyat ve özellik diff analizi ile onaylı atomik transaction aktarımı sağlandı.
  - POST /api/v1/products/import-preview ve POST /api/v1/products/import-apply endpoint'leri bağlandı.
  - Çapraz platform FileReaderHelper ve CatalogImportPreviewDialog zengin önizleme modalı geliştirildi.
TEST: backend pytest 5/5 PASS (tam grup 339/339 PASS); widget test PASS; flutter test 64/64 PASS; flutter analyze 0 issue; web & windows build PASS.
COMMIT: d2f3d2e (feat(catalog): TP-012F katalog excel ice aktarma ve onizleme destegi). Push yapılmadı.
```

```text
STATUS: TAMAMLANDI_DOĞRULANDI
TASK_ID: TP-012E
BAŞLIK: Katalog Excel (.xlsx) Dışa Aktarma ve v0.7.9 Aktarım Şablonu
SONUÇ:
  - OpenXML (.xlsx) formatında 19 sütunlu zengin katalog tablosu ve v0.7.9 standart aktarım şablonu üretildi.
  - ProductsScreen AppBar menüsüne dışa aktarma ve şablon indirme eylemleri eklendi.
  - Web'de tarayıcı indirmesi, Windows'ta İndirilenler klasörüne kaydetme ve "Aç" bildirimi sağlandı.
TEST: flutter test 63/63 PASS; flutter analyze 0 issue; web (84.3s) & windows (19.2s) build PASS.
COMMIT: dd6265f (feat(catalog): TP-012E katalog excel disa aktarma ve aktarim sablonu destegi). Push yapılmadı.
```

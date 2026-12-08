# Teklif Pro firma başvurusu arşivleme

Barındırılan Teklif Pro'da sistem yöneticisi, **Firma Başvuruları** ekranındaki **Sil** işlemiyle başvuruyu arşive alır. Başvuru listeden kalkar, firmanın yeni ve açık oturumları kapatılır. Firma veritabanı, teklifleri, dosyaları ve başvuru kaydı saklanır. Yalnız mevcut platform başvuru yöneticisi yetkisi olan hesaplar işlemi yapabilir.

## Sürüm paketini hazırlama

Bu değişiklik barındırılan 2026.12.08.1 sürümünün üzerinde 2026.12.08.2 için hazırlandı. İki kaynak dosyanın özgün baytları gerekir. Hazırlama aracı SHA-256 değerlerini denetler ve dosyaları yeni bir çıktı klasörüne yazar.

~~~sh
node build-release.mjs /path/to/production_accounts.py /path/to/main.dart.js ./archive-release
node --test patch-company-applications.test.mjs
python -m unittest test_company_application_archive
~~~

- API paketindeki `production_accounts.py` dosyasını çıktıdaki `backend/production_accounts.py` ile değiştirin. `backend/company_application_archive.py` dosyasını aynı dizine ekleyin.
- Web paketindeki `main.dart.js` dosyasını çıktıdaki `web/main.dart.js` ile değiştirin.
- API ve web sürüm bilgilerini ve ilgili paket manifestlerindeki denetim toplamlarını güncelleyin. Yeni API modülünü manifestte listeleyin.
- Önce API'yi, ardından web paketini etkinleştirin. Sağlık kontrolüne ve aşağıdaki saha adımlarına göre doğrulayın. SQLite arşiv tablosu ilk ilgili işlemde oluşturulur. Önceki dosyalara dönmek gerekirse kayıtların saklanması için SQLite veritabanını ve arşiv tablosunu koruyun.

Çıktıdaki baytlar, depodaki yeni modül ve eklemelerle yerel kaynak dosyalarından üretilir. API değişiklik listesindeki kopyalama aralıkları, mevcut kodun yeniden kullanılan parçalarını giriş dosyasından alır.

## Saha kontrolü

- [ ] Sistem yöneticisiyle Firma Başvuruları sayfasını açın. Bekleyen, onaylı ve engelli deneme başvurularının her birinde **Sil** düğmesi görünmeli. Dar ekranda işlemler taşmadan kullanılabilmeli.
- [ ] **Sil** seçip onay penceresini iptal edin. Başvuru mevcut filtrede kalmalı ve firmanın erişimi değişmemeli.
- [ ] Bir bekleyen ve bir engelli deneme başvurusunu silmeyi onaylayın. İki başvuru da uygulamayı yeniden başlatmadan listeden kalkmalı. Sayfayı yenileyince listede kalmamalı.
- [ ] Önceden açık bir firma oturumu ve kayıtlı bir teklif içeren onaylı deneme başvurusunu silin. Açık oturumun sonraki API isteği ve yeni giriş reddedilmeli. Firma veritabanı, teklif ve dosya saklanmalı.
- [ ] Firma kullanıcısının Firma Başvuruları sayfasına ve arşivleme API işlemine erişimi reddedilmeli. Diğer deneme başvurularında mevcut onaylama ve engelleme işlemleri çalışmalı.

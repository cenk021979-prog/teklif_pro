# Teklif Pro 2026.12.28.4 · Belge taslakları

Bu paket 2026.12.28.3 sunucu ve web sürümlerinin doğrulanmış kopyalarına uygulanır. Farklı girdide derleme durur. Kullanıcı verisi, kimlik bilgisi ve üretilmiş uygulama pakete girmez.

- Fişte işletmeden farklı bir satıcı numarası ve geçerli şirket tanımı varsa, belgede alıcı numarası yoksa alış yönü belirlenebilir. Satıcı numarası, tutar, KDV, mükerrer kayıt, rol ve şirket kontrolleri korunur. Fatura, UBL, ETTN ve çelişkili alıcı işaretleri bu kolaylıktan yararlanmaz.
- Belge üzerindeki taraf bilgileri önce gelir. Yeni alanlar satıcı vergi dairesi, satıcı kişi adı ve alıcı vergi dairesidir. Fotoğraf ve metin okumaları gözden geçirilmelidir. Öneriler açık ve ilgili kural etkinse aynı numaranın son onaylı, geri alınmamış alışından eksik satıcı bilgileri önerilebilir. Eski istemciler yeni alanları silmez.
- Belge aslı, satıcı ve alıcı, tutarlar, kalemler ve ek bilgiler ayrılır. Fişte boş alıcı bölümü isteğe bağlı açılır. Kaydetme ve muhasebe onayı ayrıdır.

## Kurulum ve test

1. Sunucu ve web sürümlerini ayrı ayrı 2026.12.28.4 adlı etkin olmayan klasörlere kopyalayın. Sunucu için `python server.py <yeni-sunucu-klasörü>` çalıştırın.
2. Yeni backend dizinini PYTHONPATH'e ekleyin ve uygulama ortamından `python -B <paket>/check_identity.py` çalıştırın. Test veritabanı bellektedir.
3. Web için `python web.py <eski>/main.dart.js <yeni>/main.dart.js <git-commit>` çalıştırın. Beklenen SHA-256 `74296d221d34f0d759f0e866b1278199dcf31eff0617b57f71adc8111750b0de`. Arayüz bu sürümün derlenmiş Flutter paketine uygulanır. Yeni Flutter derlemesinde uyumluluk ayrıca doğrulanmalıdır.
4. Playwright ve yerel Flutter web dosyaları ile `node test_web.cjs <web-klasörü> <yeni>/main.dart.js` çalıştırın. Gerekirse PW_MODULE ve EDGE_PATH tanımlayın. Tarayıcı çevrimdışı çalışır ve tüm istekler örnek verilerle yanıtlanır.
5. İki dosya listesindeki özetleri karşılaştırın. Önce API sağlık kontrolü ve yetkisiz erişim denetimi, sonra web sürümü kontrolü yapın. Geri dönüşte iki etkin bağlantıyı önceki sürüme çevirip servisi yeniden başlatın. Şema değişikliği yoktur. Mevcut taslaklar kendiliğinden onaylanmaz.

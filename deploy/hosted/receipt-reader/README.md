# Teklif Pro · Fiş okuyucu 2026.12.28.2

Bu paket canlı API'nin 2026.12.28.1 kopyasına uygulanır. Flutter ekranındaki mevcut belge türü, gider kategorisi, açıklama ve kalem uyarısı kullanılır. Web derlemesi değişmez. Yeni tablo açılmaz.

## Kullanım

- Fiş yükleyin veya taslakta **Belgeyi yeniden oku** seçin. Elle düzenlenen alanlar korunur. Onaylı belge değiştirilemez.
- Pompa fişi tek motorin, benzin veya LPG satırı ve litre × fiyat ile doğrulanır. Fişteki brüt fiyat açıklamada, muhasebedeki satır fiyatı KDV hariç görünür. Kart, nakit, Z ve tabanca bilgileri satış satırı sayılmaz.
- %20 ancak oran veya iç KDV ve brüt tutar uyuştuğunda önerilir. Tek başına istasyon bilgisi yeterli değildir. Market, restoran ve hırdavat gibi perakende fişlerinde her oran kendi satırında değerlendirilir. Belirsiz, çok indirimli veya eksik belge kontrol gerektirir.
- Taslak hiçbir gideri kendiliğinden muhasebeye veya stoğa işlemez. Mevcut alış yönü, firma, kullanıcı ve onay denetimleri sürer. Alıcı vergi numarası yoksa gider onayı için ayrıca belge kontrolü gerekir. Eksik kimlik üretilmez.
- Öneriler etkinse geçerli TL fişi onaylandığında aynı firma veritabanı ve tedarikçi içindeki normalize ürün adı için receipt_vat kuralı o işlemde saklanır. Onay tarihi yerine belge tarihini, oranı, kategoriyi, kullanıcı kimliğini ve aynı seçimin sayısını tutar. Daha eski belgeye uygulanmaz. Değişen oran veya kategori sayacı sıfırdan başlatır. Uyarılar belgeyi geçersiz kılmaz. Stok kartı ve katalog KDV'si otomatik değişmez.

## Doğrulama ve yayın

1. Yalnız doğrulanmış API sürümünden ayrı, etkin olmayan 2026.12.28.2 dizini üretin. Paketin satır sonlarını LF tutun. `python -B stage.py /.../2026.12.28.2` ile hazırlayın. Girdiler farklıysa uygulamayın.
2. Paket dizininde `python -B -m unittest discover` çalıştırın. Hazırlanan API'nin backend dizinini PYTHONPATH yaparak API sanal ortamıyla `check_hosted.py` ve `check_reread.py` çalıştırın. Testler geçici bellek veritabanı kullanır.
3. Sürüm kökünde `sha256sum -c /.../candidate.sha256` çalıştırın. Etkin API bağlantısını atomik değiştirin, servisi yeniden başlatın ve /api/v1/health sürümünü denetleyin. Sorunda bağlantıyı 2026.12.28.1 sürümüne geri alıp servisi yeniden başlatın.
4. Kişisel veriler, gerçek belge, üretim ayarları ve modeller pakete dahil değildir. Saha kontrol listesi depo kökündedir.

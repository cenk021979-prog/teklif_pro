# Rol bazlı açılış ekranları ve sade servis formu — karar kaydı (06.10.2026)

Karar veren: Cenk. Hazırlayan: Claude. **Bağımsız Polaris kabulü yapılmadı.**
Görsel taslak (8 ekran, Claude tasarım tuvali): https://claude.ai/artifact/9CK4ZuovVNpSbsLn1r8byR (sayfa varsayılan olarak özel; ekip için Share menüsünden paylaşılmalı).
Bu aşamada uygulama kodu değişmedi. Altyapı Cenk'in görsel onayından sonra yapılır.

## Bugünkü durum (kodda)
- Giriş yapan herkes `/panel`'e düşer; Panel teklif ağırlıklıdır ("Teklif Hazırla" ana düğme).
- Rol / yetki kavramı yok (backend `User`: id, username, email, full_name, phone, company_name, is_active). Her etkin kullanıcı her uca erişir.
- Servis formunda standart 2.500 TL alanı personel tarafından değiştirilebilir; malzeme fiyatı dokunarak elle değiştirilebilir.
- Belgeler menüde yok (Muhasebe içinden). Eski masaüstü uygulamada (v0.7.9) admin/sales/technical/accounting rolleri ve role göre ayrı ana ekran vardı.

## Kararlar
1. **Profiller (yetkiler):** Satış / Servis / Muhasebe / Yönetici — ayrı. Yönetici bütün modülleri görür. Bir kullanıcıya birden fazla yetki verilebilir.
2. **Yetki ≠ açılış ekranı:** yetki girebildiği bölümleri belirler (yönetici verir); açılış ekranını kullanıcı yalnız yetkili olduğu alanlar arasından seçer (Satış / Servis / Muhasebe).
3. **Servis ana ekranı:** Yeni Servis Formu (büyük), Müşteri ara, **Açık Servis Talepleri** (arıza bildirildi, gidilmedi) ve **Tamamlanmamış Formlar** (teknisyen başladı, bitirmedi) ayrı bölümler, bugün tamamlananlar / son servislerim.
4. **İskonto:** servis personeli hem servis bedeline hem malzemeye iskonto uygular; katalog fiyatını elle değiştiremez. Katalog fiyatı → iskonto → net fiyat. Personel için en fazla iskonto sınırı sonraki sürümde (ilk sürümde yok).
5. **Katalog:** servis personeline varsayılan olarak küçük Servis Malzemeleri kataloğu (adaptör, PoE switch, switch, konnektör, kablo, HDD vb.); ikinci seçenek "Tüm katalogda ara" (yasak değil).
6. **Kur:** yalnız USD malzeme seçildiğinde görünür. Servis kataloğundaki EUR ürünler servis için TL fiyatla tanımlanır.
7. Önceki kurallar sürer: tarih ve personel otomatik, KDV görünmez, Ücretli/Ücretsiz en altta, ücretlide standart 2.500 TL (yalnız yönetici değiştirir), ödenecek toplam KDV dahil en yakın 50 TL.

## Ertelenenler (Cenk, 06.10.2026)
- OTP ile müşteri silme bekler.
- Canlıya alma yok: önce gerçek tedarikçi PDF/XML örnekleriyle iskonto, tevkifat, farklı KDV oranı doğrulanacak.
- Antigravity CLI yeniden pinlenmez; yeni ikili Google'ın güncel resmî dağıtım kaynağı/manifesti ile ayrıca doğrulanmadan kabul edilmez. Eski doğrulanmış kopya kullanılır.

## Onaydan sonra uygulama planı (öneri, sıra)
1. **Backend yetki modeli:** kullanıcıya `roles` (sales, service, accounting, admin) ve `start_screen`; migration; `/auth/me` bunları döndürür; kullanıcı yalnız yetkili olduğu açılışı seçebilir (sunucu doğrular). Modül uçlarında yetki denetimi (403). Mevcut kullanıcı `cenk` → admin. Kullanıcı ve yetki yönetimi önce `teklifpro-admin` aracıyla, sonra Yönetici ekranıyla.
2. **Flutter:** girişte açılış ekranına yönlendirme; Satış / Servis / Muhasebe ana sayfaları; menü yetkiye göre süzülür ve sırası açılışa göre; Profil ekranında "Başlangıç ekranı".
3. **Servis formu:** taslak durumu ("Sonra devam et" → Tamamlanmamış Formlar; "Tamamla" → Tamamlandı); katalog fiyatı kilitli (fiyat düzenleme kaldırılır); servis/malzeme iskontosu; kur satırı yalnız USD malzemede; malzeme seçici varsayılan servis kataloğu + "Tüm katalogda ara".
4. Testler, yerel deneme, Güneş bağımsız kullanılabilirlik/denetim; canlıya alma ayrı karar.

## Açık soru
- "Katalog dışı malzeme" (adı ve fiyatı elle girilen kalem) servis personeline açık kalsın mı? Katalog fiyatı kilidiyle çelişmemesi için yalnız yetkili kişilere bırakılabilir.

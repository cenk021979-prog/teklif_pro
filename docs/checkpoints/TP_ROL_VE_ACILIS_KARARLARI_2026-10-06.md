# Rol bazlı çalışma alanları ve servis formu — karar kaydı (06.10.2026, 3. tur · onaylandı)

Karar veren: Cenk. Hazırlayan: Claude. **Bağımsız Polaris kabulü yapılmadı.**
Görsel taslak (12 ekran, Claude tasarım tuvali): https://claude.ai/artifact/9CK4ZuovVNpSbsLn1r8byR (varsayılan özel; ekip için Share menüsünden paylaşılmalı).
Cenk kararları onayladı; yerel geliştirmeye geçildi. Canlıya alma ayrı onay gerektirir.

## Bugünkü durum (kodda)
- Giriş yapan herkes `/panel`'e düşer; Panel teklif ağırlıklıdır ("Teklif Hazırla" ana düğme).
- Rol / yetki kavramı yok (backend `User`: id, username, email, full_name, phone, company_name, is_active); her etkin kullanıcı her uca erişir.
- Servis formunda 2.500 TL alanı ve malzeme fiyatı elle değiştirilebiliyor; servis kaydı = "Tamamlandı"; servis sonucu alanı yok.
- Servis kalemlerinde birim alanı yok; fotoğrafta kaynak (kamera/galeri) tutulmuyor.
- Eski masaüstü uygulamada (v0.7.9) admin/sales/technical/accounting rolleri ve role göre ayrı ana ekran vardı.

## Kararlar
1. **Dört ayrı çalışma alanı (şablon):**
   - **Satış:** Yeni Teklif, müşteriler, bekleyen / onaylanan / son teklifler. Muhasebe ve servis menüde yok.
   - **Servis:** Yeni Servis Formu, açık servis talepleri, bugünkü servisler, son yaptığım servisler, müşteri arama. Teklif, alış faturası, muhasebe menüde yok.
   - **Muhasebe:** cari, alış / satış faturaları, tahsilat / ödeme, belge inceleme, stok hareketleri. Servis formu ve teklif oluşturma düğmeleri yok.
   - **Yönetici:** ayrı, sade genel bakış — bugünkü işler, bekleyen teklifler, açık servis talepleri, satış / servis / muhasebe kısa özetleri, kullanıcılar ve ayarlar. Diğer üç ekranın kutularını yan yana koymaz; ayrıntıya gerektiğinde girer.
2. **Yetkisi olmayan şey ekranda hiç yok** (gri/pasif değil). Birden fazla yetkisi olan kişi yalnız o alanların menüsünü görür (ör. Satış + Servis); açılış ekranını yetkili olduğu alanlardan seçer.
3. **Her servis ziyareti kapanır.** "Tamamlanmamış form" yok. Formun sonunda **Servis Sonucu**: İşlem tamamlandı · Parça gerekli · Müşteri yerinde yoktu · Müşteri işlemi istemedi · Sorun tespit edildi / işlem yapılmadı · Tekrar ziyaret gerekli · Diğer.
4. **Takip ayrı iştir:** "Parça gerekli" / "Tekrar ziyaret gerekli"de tek dokunuşla yeni servis talebi açılabilir; mevcut servis kapalı kalır. (Ör. 5 Ekim gidildi, parça yoktu = bir kayıt; 8 Ekim parçayla gidilecek = ayrı iş.)
5. **Fotoğraf zorunlu değil.** Uygulama kamerasıyla çekilen fotoğraf sahada bulunmanın doğal kanıtıdır; galeriden yüklenen aynı kanıt sayılmaz. Ayrıca "ziyaret gerçekleşti mi?" sorulmaz.
6. **Katalog dışı malzeme açık:** ürün adı + adet + birim + fiyat + para birimi; gerekirse iskonto. Kurumsal büyümede yetki/limit sonra. Katalog malzemesinin fiyatı otomatik gelir.
7. **İskonto:** personel hem servis bedeline hem malzemeye iskonto uygular. Ücretli servis 2.500 TL başlangıç bedeliyle gelir.
8. **Akış:** Firma → kullanılan malzemeler → yapılan işlem → müşteri notu → fotoğraflar → servis sonucu → gerekiyorsa takip servis talebi → ücretli / ücretsiz → servis ve malzeme iskontosu → TL toplam → **SERVİSİ KAPAT**. Tarih ve teknik personel otomatik, KDV görünmez.
9. Varsayılan malzeme listesi küçük Servis Malzemeleri kataloğu; ikinci seçenek "Tüm katalogda ara".

İlk turdaki "Tamamlanmamış formlar / taslak durumu / Sonra devam et" ve "katalog dışı kalemi kısıtla" önerileri bu turda **kaldırıldı**.

### 3. tur (06.10.2026)
10. **Servis daima TL.** Servis formu ve müşteriye çıkan servis belgesi yalnız TL. Katalog fiyatı TL / USD / EUR olabilir; servis sırasında o günkü kayıtlı kurla TL'ye çevrilir ve hesaba yalnız TL girer (ör. 20 USD → 985 TL, 15 EUR → o günkü EUR kuruyla TL). Personel USD + EUR + TL ayrı toplam görmez. Kur ve dönüşüm servisle snapshot olarak saklanır; kur sonra değişse de eski servisin tutarı değişmez. Kalemin altında küçük bilgi ("20 USD → 985 TL") gösterilebilir. Katalog dışı kalemde de kaynak fiyat TL / USD / EUR girilebilir, TL'ye çevrilir. (2. turdaki "kur yalnız USD malzemede görünür" kuralının yerini alır.) **Yalnız Servis modülü için;** Teklif modülünün para birimi yapısı değişmez ("X USD + Y EUR" devam eder).
11. **Takip zinciri:** "Parça gerekli" / "Tekrar ziyaret gerekli"de "Yeni servis talebi aç" sunulur; zorunlu değil, servis her durumda kapanır. Açılan talep müşteriye ve önceki servise bağlıdır: önceki servis no, tarih, sonuç, yapılan işlem / notlar ve gerekirse ihtiyaç duyulan parça görünür; başka teknik personele atanabilir (ör. Ahmet "Parça gerekli" ile kapattı, Mehmet üç gün sonra gidince nedeni görür).
12. **Müşteri kartında servis geçmişi zinciri:** ilk ziyaret → sonucu → açılan takip talebi → ikinci ziyaret → sonucu. Kapalı servisten sonradan da "Bu servisten yeni takip talebi oluştur" denebilir.
13. **Fotoğraf etiketleri:** "Uygulamada çekildi" / "Galeriden eklendi" olarak saklanır. "Ziyaret gerçekleşti mi?" alanı yok; formun oluşması, teknisyen, tarih ve varsa uygulamada çekilmiş fotoğraf ziyaret geçmişinin parçasıdır.

## Ertelenenler
- OTP ile müşteri silme bekler.
- Canlıya alma yok: önce gerçek tedarikçi PDF/XML örnekleriyle iskonto, tevkifat, farklı KDV oranı doğrulanacak.
- Antigravity CLI yeniden pinlenmez; yeni ikili Google'ın güncel resmî dağıtım kaynağı/manifesti ile ayrıca doğrulanmadan kabul edilmez. Eski doğrulanmış kopya kullanılır.

## Onaydan sonra uygulama planı (öneri, sıra)
1. **Yetki modeli (backend):** kullanıcıya `roles` (sales, service, accounting, admin) ve `start_screen`; migration; `/auth/me` bunları döndürür; açılış yalnız yetkili alanlardan (sunucu doğrular); modül uçlarında yetki denetimi (403). Mevcut `cenk` → admin. Kullanıcı/yetki yönetimi önce `teklifpro-admin` aracıyla, sonra Yönetici ekranıyla.
2. **Flutter çalışma alanları:** girişte açılış ekranına yönlendirme; Satış / Servis / Muhasebe / Yönetici ana sayfaları; menü yetkiye göre süzülür (yetkisiz öğe hiç çizilmez), yetkisiz rotalar açılmaz; Profil'de başlangıç ekranı.
3. **Servis formu ve zincir:** `service_result` (+ "Diğer" açıklaması); takip talebi servisle aynı işlemde isteğe bağlı açılır (önceki servise ve müşteriye bağlı, ihtiyaç duyulan parça, atanan teknisyen, plan tarihi) ve kapalı servisten sonradan da açılabilir; servis talebi ekranında "neden tekrar gidiliyor" bloğu; müşteri kartında servis zinciri; fotoğrafta kaynak (`camera`/`gallery`, uygulamanın bildirdiği — sunucu tek başına kanıtlayamaz, dürüstçe belirtilir); kalemde birim; katalog dışı kalem formu (ad, adet, birim, fiyat, para birimi TL/USD/EUR, iskonto); katalog fiyatı formda düzenlenmez; satırda "20 USD → 985 TL" bilgisi, toplam yalnız TL (mevcut v2 fiyatlandırma zaten kalem bazında TL'ye çevirip kur snapshot'ı saklıyor); malzeme seçici varsayılan servis kataloğu + "Tüm katalogda ara"; buton "SERVİSİ KAPAT".
4. Testler, yerel deneme, Güneş bağımsız kullanılabilirlik/denetim; canlıya alma ayrı karar.

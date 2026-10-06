# Claude devir raporu — rol çalışma alanları, servis sonucu ve takip zinciri, iskonto/tevkifat (06.10.2026)

Uygulayan: Claude (ana geliştirici, Cenk'in "projeye devam etmeni istiyorum tek başınasın" yetkisiyle).
**Bağımsız Polaris kabulü yapılmadı.**
Başlangıç: `main 5bc6766`. Bitiş: `main adaa5ee` (push yok, deploy yok, production'a dokunulmadı).
Kararlar: `docs/checkpoints/TP_ROL_VE_ACILIS_KARARLARI_2026-10-06.md` (3 tur, onaylı).
Görsel tasarım: claude.ai Design artifact `https://claude.ai/artifact/9CK4ZuovVNpSbsLn1r8byR`.

## 1. Yapılanlar

| # | İş | Commit |
|---|---|---|
| 1 | Gece ekip değişiklikleri toparlandı: FIX01 backend düzeltmeleri + `0020` fatura kimliği; servis formu kayıt/hassasiyet yarışları, 48dp dokunma alanları, gruplu çekmece; uzun servis PDF'i sayfalara akar. | `b536d19`, `c0fc1e5`, `9019765` |
| 2 | TP-DOC-DISCOUNT-001: satır ve belge iskontosu, KDV tevkifatı (genel toplam = matrah + KDV − tevkifat), UBL-TR'de KDV yalnız `0015` alt toplamından, ek vergi/artırım işaretlenir; metinli PDF'te "Ödenecek (Net) Tutar" önce; `0021`. Güneş TP-G14 incelemesi: F-01 daraltılarak kabul, F-03 kısmen, F-02/F-05 yanlış pozitif, F-04 zaten vardı. | `934b8ea` |
| 3 | Rol/açılış kararları 3 turda Cenk ile netleşti ve görsele işlendi. | `1046e1b`, `a931e85`, `b203386` |
| 4 | TP-ROLE-001 (backend): `users.roles` (sales/service/accounting/admin, birden çok) + `start_screen`; merkezi `MODULE_RULES` + `module_guard` her korumalı router'da (listede olmayan yol yalnız Yönetici); `/auth/me` yetki/açılış bildirir; `PUT /auth/me/start-screen` yalnız yetkili alana; `/users` (Yönetici) son etkin Yönetici ve kendini pasifleştirme korumalı; `/users/technicians`; `create_user.py --roles`, `set-roles`; `0022` mevcut kullanıcıları Yönetici yapar (bugünkü davranış korunur). | `0b4fa67` |
| 5 | TP-ROLE-002 (Flutter): Satış / Servis / Muhasebe / Yönetim ana sayfaları; giriş ve eski `/panel` kişinin açılış ekranına gider; yetkisiz ekran açılmaz; çekmece yalnız yetkili öğeleri çizer (gri/pasif yok), açılış alanının grubu önce; Profilim (yetkilerim + başlangıç ekranı); Kullanıcılar ve Yetkiler (yetki çipleri, etkin anahtarı, sunucu reddi gösterilir); Muhasebe servis formunu görür/yazdırır ama oluşturmaz, düzenlemez, silmez, mail atmaz. Yetki alanı göndermeyen eski sunucuda kişi Yönetici sayılır. | `483dd6f` |
| 6 | TP-SERVICE-CHAIN-001: her servis 7 sonuçtan biriyle kapanır (zorunlu; "Diğer" açıklama ister); "Parça gerekli"/"Tekrar ziyaret gerekli"de isteğe bağlı takip talebi aynı kayıtta açılır, eski servise bağlanır (neden, gereken parça, planlanan tarih), başka teknisyene atanabilir (varsayılan: servisi kapatan); kapanmış servisten sonradan "Bu servisten yeni takip talebi oluştur" (aynı servisten ikinci açık takip 409); talep detayında "Neden Tekrar Gidiliyor?" (önceki servis no, tarih, sonuç, yapılan işlem, parça); talepten "Servis Formu Aç" (`/visits/new?request=ID`, müşteri talepten, servis talebe bağlı); müşteri kartında "Servis Geçmişi" zinciri; katalog fiyatı kilitli (sunucu da katalogdan yazar, düzenlemede kayıt anı fiyatı korunur; fiyatsız katalog ürünü ve katalog dışı kalem serbest); katalog dışı kalem: ad, miktar, birim, fiyat, TL/USD/EUR, iskonto, sonradan düzenlenebilir; kalem notu "20 USD → 800 TL" (servis her zaman TL, kur snapshot); fotoğraf etiketi "Uygulamada çekildi" / "Galeriden eklendi"; düğme "SERVİSİ KAPAT"; Servis ana sayfasında bana atanan talepler önce; `0023`. | `adaa5ee` |

Form akışı (karar kaydıyla aynı): Firma → malzemeler → yapılan işlem → müşteri notu → fotoğraflar → servis sonucu → (gerekirse) takip talebi → ücretli/ücretsiz → servis ve malzeme iskontosu → TL toplam → SERVİSİ KAPAT.

## 2. Migration'lar ve yerel veritabanı
- `0020_invoice_identity_unique`, `0021_invoice_discount_withholding`, `0022_user_roles`, `0023_service_result_follow_up` — her biri yükselt/geri al testli; yalnız sütun/indeks ekler, veri silmez.
- `0023` takip bağlantısını (`follow_up_of_visit_id`) yabancı anahtar değil indeksli kimlik olarak tutar (talep ↔ servis döngüsü); bütünlük serviste denetlenir (aynı müşteri, kapanmış servis, etkin Servis yetkili atanan).
- Yerel `backend/dev_teklif_pro.db` her migration öncesi yedeklendi (`backend/backups/dev_teklif_pro_before_0015-0021_20261006_220634.db`, `…before_0022_*.db`, `…before_0023_20261006_232654.db`) ve `0023`'e yükseltildi; satır sayıları değişmedi (kullanıcı 1, müşteri 6, ürün 653, servis 2, kalem 2).

## 3. Testler (gerçek sonuçlar)
| Ölçüm | Sonuç |
|---|---|
| Backend, temiz dışa aktarım, roller (`0b4fa67` index) | 532 geçti, 11 atlandı |
| Flutter, temiz dışa aktarım, çalışma alanları (`483dd6f` index) | analyze 0 sorun, 331 geçti |
| Backend, temiz dışa aktarım, servis zinciri (F3 düzeltmesinden önceki index) | 539 geçti, 11 atlandı |
| Backend, temiz dışa aktarım, son index (F3 dahil) | 539 geçti, 11 atlandı |
| Flutter, temiz dışa aktarım, servis zinciri | analyze 0 sorun, 340 geçti |
| Backend, çalışma ağacı (yerel DB `0023`'te) | 550 geçti (F3 öncesi) |

Atlanan 11: yerel DB dosyası gerektiren 7, `.git` gerektiren 4 (temiz dışa aktarımda beklenen).

## 4. Bağımsız inceleme (Güneş, TP-G15)
- Tek çağrı, tekrar yok; sabitlenmiş eski CLI (`agy.exe.1791306554147370500.old`, sha512 resmî manifestle eşleşir), deny-all hook, yalnız dondurulmuş kod alıntısı; 65 sn, 21.539 token, araç çağrısı yok.
- Teslim: `changes_requested`, 6 bulgu, 5 kural farkı. Claude kararı (`outputs/TP_G15_ROLE_SERVICE_CHAIN_REVIEW/CLAUDE_VERDICT.md`): F3 daraltılarak kabul edildi ve düzeltildi (aynı servisten ikinci açık takip 409); F1, F5 ve `/devices`·`/notifications` farkı yanlış pozitif; F2, F4 ve `/products`·`/settings` farkları karar gereği; F6 (son yönetici yarışı) not edildi.

## 5. Denenemeyenler ve bilinen sınırlar
- Ekranlar widget testleri ve analyze ile doğrulandı; Android cihaz, Windows masaüstü ve web derlemesinde elle denenmedi.
- İskonto/tevkifat yalnız sentetik belgelerle sınandı; **gerçek tedarikçi PDF/XML ölçümü yapılmadı** (Cenk'in örnekleri bekleniyor; canlıya alma ön koşulu).
- Servis PDF'inde servis sonucu henüz görünmüyor.
- Talep düzenleme formunda "atanan kişi" ve "gereken parça" alanı yok (servis formundan ve sonradan takipten girilir).
- Yeni kullanıcı oluşturma ekranı yok: `backend/tools/create_user.py create --roles …`.
- Personel azami iskonto sınırı yok (karar turu 1: "sonra").
- Kapanan servis, bağlı olduğu talebin durumunu kendiliğinden değiştirmez (talep elle kapatılır) — karar gerekir.
- Bazı ekranların başlığında "Panel" geri bağlantısı duruyor; `/panel` kişinin açılış ekranına yönlenir.
- Muhasebe servis formunu mail atamaz (sunucu yazma kuralı); istenirse kural genişletilir.

## 6. Canlıya almadan önce (bu devirde yapılmadı; deploy ayrı onay)
1. Gerçek belgelerle iskonto, tevkifat ve farklı KDV oranı doğrulaması.
2. Sunucu DB yedeği → `alembic upgrade head` (`0020`…`0023`).
3. Göçte herkes Yönetici olur: canlıya geçince Yönetici, "Kullanıcılar ve Yetkiler" ekranından kişilere Satış/Servis/Muhasebe yetkisi vermeli.
4. Fotoğraf/belge arşiv klasörleri sunucu yedeğine dahil olmalı (önceki devirden).

## 7. Açık işler (dokunulmadı)
- OTP ile müşteri silme — bekletiliyor.
- Antigravity CLI yeniden sabitleme — yerinde güncellenen `agy.exe` resmî dağıtım manifestiyle doğrulanana kadar yeni hash kabul edilmedi; eski sabit ikili kullanıldı.
- UI-SHELL görsel geri bildirimi; Astra DEV-004/005 canlı odaya yayın.
- Production deploy.

## 8. Devam özeti
Roller, çalışma alanları ve servis zinciri `main`'de, testleri geçiyor, canlıya alınmadı. Sıradaki doğal adımlar: Polaris kabul incelemesi; Cenk'in gerçek belge örnekleriyle iskonto/tevkifat ölçümü; yerelde elle deneme (Android/Windows); servis PDF'ine sonuç satırı; ardından §6 ile ayrı onaylı deploy.

**Bağımsız Polaris kabulü yapılmadı.**

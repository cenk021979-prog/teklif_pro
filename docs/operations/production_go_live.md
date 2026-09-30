# Teklif Pro — Canlıya Alma Planı (Sunucu)

Başlangıç: 2026-09-30 · Durum: **CANLI (2026-09-30) — https://teklif.gudeteknoloji.com: web istemcisi kökte, API `/api/v1`; gerçek veri taşındı; tüm Flutter derlemeleri varsayılan olarak canlıya bağlanır. Açık: SSH şifreleri (siz), sunucu dışı yedek (O2), dış izleme (O3).**

Bu belge Teklif Pro API'sinin şirket sunucusunda gerçek kullanıma açılma
adımlarını ve her adımın durumunu tutar. Şifre, token, SECRET_KEY ve SSH
erişim ayrıntıları **bu belgeye yazılmaz**.

Durum işaretleri: ⬜ yapılmadı · 🔄 sürüyor · ✅ tamam · ⛔ engel · ⏭️ atlandı

---

## 1. Sunucu envanteri (salt-okunur keşif, 2026-09-30)

| Konu | Bulgu | Etkisi |
|---|---|---|
| İşletim sistemi | Ubuntu 22.04.5 LTS, kernel 5.15, 2 çekirdek, 1.9 GB RAM (+4 GB swap), diskte 22 GB boş | Yük açısından yeterli (servis ~60 MB) |
| Python | Yalnız **3.10.12** (`python3.10-venv` kurulu) | Uygulama 3.10'a uyarlandı (P1–P2) |
| Yetki | Bağlanılan hesapta sudo yok | Root isteyen komutları **sunucu yöneticisi** çalıştırır (K1) |
| Web sunucusu | nginx 1.18 + certbot (Let's Encrypt, yenileme timer'ı açık) | Yeni site dosyası + sertifika eklenecek |
| Mevcut siteler | `api.`, `dijitarla.`, `evotomasyon.`, `myai.`, `remotedesktop.`, `workflow.`, `teklif.gudeteknoloji.com.tr` | **Hiçbirine dokunulmaz** |
| `teklif.gudeteknoloji.com.tr` | nginx'te `127.0.0.1:8001`'e giden **başka bir teklif uygulaması** (`/opt/teklif_pro`, pm2). DNS kaydı yok. | Bizim değil; kullanılmaz |
| Port 8055 | Boş | Varsayılan port kullanılır |
| Diğer | docker, postgres, redis, mosquitto/emqx, php-fpm, fail2ban, unattended-upgrades | Dokunulmaz |
| Giden erişim | PyPI 200, TCMB 200 | pip kurulumu ve kur servisi çalışır |
| DNS | Alan adımız **`gudeteknoloji.com`** (NS: natrohost). `teklif.gudeteknoloji.com` → A `178.210.161.55` kaydı **açık**; Google, Cloudflare ve sunucu aynı adresi çözüyor. AAAA ve CAA kaydı yok. | Sertifika için engel yok |
| Ad çakışması | Etkin sitelerin tümü `.com.tr` altında; `teklif.gudeteknoloji.com` (`.tr`'siz) adını hiçbir site kullanmıyor, default_server yok | Karışmasın diye nginx dosyası ve sertifika adı **`teklifpro`** |

Ön durum kaydı (S1, root gerektirmeyen kısım) alındı:
- dinlenen portlar ve 7 etkin site;
- nginx dosyalarının toplu özeti;
- dışarıdan erişilebilen sitelerin durum kodları: `api` 200, `evotomasyon` 404 (kök).

Kapanışta aynı ölçüm tekrarlanır.

Root ile ön durum (2026-09-30 17:04 UTC, salt okunur) ve Faz 2 sonrası karşılaştırması:

| Konu | Durum |
|---|---|
| pm2 | `kapi-api` (→ `api.`, 8080), `ev-api` (→ `evotomasyon.`, 5000), eski `teklif-pro-api` (8001) |
| docker | ev_otomasyon (emqx, redis, postgres), dijitarla, my_ai, site_kapi_kontrol_postgres |
| Faz 2 etkisi | pm2, docker, portlar, `nginx -T` özeti (`2f4ce37b…`) ve site kodları aynı. Yalnız `teklifpro*` eklemeleri var. |

Gözlemler (bizim değil, **dokunulmadı**):
- `ev-api` pm2'de 26.888 kez yeniden başlamış.
- `certbot.service` başarısız. Süresi dolmuş sertifikalar: dijitarla, myai, remotedesktop, workflow. Bu adların DNS kaydı olmadığı için yenilenemiyorlar.
- `teklif.gudeteknoloji.com.tr` sertifikası 2026-10-19'da doluyor; o da yenilenemeyecek.

`teklif.gudeteknoloji.com` bu sunucuya geliyor (kanıt):
- Yerel makineden atılan benzersiz deneme istekleri bu sunucunun `/var/log/nginx/access.log` kaydında göründü.
- HTTPS'te şu an bu ada ait sertifika yok. nginx isteği kendiliğinden ilk sunucu bloğuna düşürüyor: `api.gudeteknoloji.com.tr` sertifikası sunuluyor ve istek kapı kontrol uygulamasına gidiyor. Bu, nginx'in varsayılan davranışı; Teklif Pro'nun kullandığı bir şey **değil**. Faz 3'te `teklif.gudeteknoloji.com`'un kendi 443 bloğu ve sertifikası eklenince bu düşme biter.
- Bu yüzden Faz 3'teki sertifika **zorunlu**.

## 2. Kararlar

| # | Karar | Seçim |
|---|---|---|
| **K1** | Root erişimi | Komutları **sunucu yöneticisi** çalıştırır; bu belgedeki bloklar ona göre yazıldı. |
| **K2** | Alan adı | **`teklif.gudeteknoloji.com`** (`.tr`'siz; DNS natrohost'ta). Eski uygulamanın `teklif.gudeteknoloji.com.tr` adına ve dosyasına dokunulmaz. |
| **K3** | Python | Uygulama **3.10**'a uyarlandı; sunucuya sistem paketi eklenmez. |
| **K4** | Veri | Windows'taki gerçek DB **geçiş gününde** taşınır (Faz 4). |
| **K5** | İstemciler | Windows uygulaması merkezi adrese bağlanan sürümle değişir (Faz 5). Kişi ve bilgisayar listesi gerekli. |
| **K6** | Kullanıcılar | Taşınan hesap: `cenk`. Ek hesaplar geçişten **sonra** açılır (taşıma DB'yi değiştirir). |

## 3. Sıra

```
Faz 1 yerel hazırlık ✅ → Faz 2 kurulum (boş DB) → Faz 3 alan adı + HTTPS
→ Faz 5a istemci sürümü (geçici test hesabıyla denenir)
→ GEÇİŞ GÜNÜ: Faz 4 veri taşıma + Faz 5b istemcileri değiştirme → Faz 6 işletim → Faz 7 kapanış
```

Veri, istemciler değiştirilmeden hemen önce taşınır. Daha önce taşınırsa
aradaki günlerde Windows'a girilen kayıtlar sunucuya geçmez.

## 4. Aşamalar

### Faz 1 — Yerel hazırlık ✅

| # | Adım | Sonuç | Durum |
|---|---|---|---|
| P1 | Backend testleri `python:3.10-slim` konteynerinde | 445 geçti, 11 atlandı. 2 başarısız test `G:\` katalog kaynağını arıyor (ortama özgü). Tek gerçek uyumsuzluk `hashlib.file_digest` idi, düzeltildi. | ✅ |
| P2 | Alt sınır Python 3.10; TEST/PILOT ifadeleri kaldırıldı; `import_db.sh`, `backup.sh now` eklendi | `93a8b00`, `3c36c77`, `d5aabc2` | ✅ |
| P3 | Ubuntu 22.04 + Python 3.10.12 + nginx 1.18 systemd konteynerinde prova | Hepsi geçti; ayrıntı aşağıda | ✅ |
| P4 | nginx örneği: yalnız `/api/`, 25 MB gövde, giriş hız sınırı, 1.18 uyumlu | `nginx -t` OK; 30 MB → 413; 6 hızlı denemeden sonra 429 | ✅ |
| P5 | Paket: `TeklifPro_Server_1.0.0_1-d5aabc2.zip` | sha256 `240707b47d16c3cd2fa1b549fc952c1968c618aa489051f04dbdf27349733524` | ✅ |

P3 provasında doğrulananlar:

| Konu | Sonuç |
|---|---|
| Ortam | production |
| Ayar dosyası izni | 0640 root:teklifpro |
| DB izni | 0640 |
| SECRET_KEY | 64 karakter üretildi; ne tanı çıktısında ne kayıtlarda geçiyor |
| `/docs`, `openapi.json` | 404 |
| Token'sız veri ucu | 401 |
| Kullanıcı yönetimi | Kısa şifre reddi, oluşturma, giriş, pasifleştirme (eski token 401) |
| Harici yedek uçları | 403 |
| Yedek | Timer açık |
| Güncelleme zinciri | `93a8b00` → `3c36c77` → `d5aabc2` |

İçe alma (gerçek Windows DB'sinin kopyasıyla):
- 18 tablonun sayıları birebir aynı; API'den de aynı sayılar dönüyor;
- onaysız ve bozuk kaynak reddedildi;
- içe alma sonrası yedek gerçek veriyi içeriyor.

Kopya konteyner silinerek imha edildi.

### Faz 2 — Kurulum (boş DB) · yönetici

Paket sunucuya yüklendi ve hash'i doğrulandı:
`/home/gudeteknoloji/teklifpro_deploy/TeklifPro_Server_1.0.0_1-d5aabc2.zip`.

```bash
# 2.1 Paketi aç ve ayarı hazırla (SECRET_KEY boş kalır; kurulum üretir, ekrana basmaz)
sudo install -d -m 0700 /root/teklifpro_kurulum
sudo sha256sum /home/gudeteknoloji/teklifpro_deploy/TeklifPro_Server_1.0.0_1-d5aabc2.zip
#   beklenen: 240707b47d16c3cd2fa1b549fc952c1968c618aa489051f04dbdf27349733524
sudo unzip -q /home/gudeteknoloji/teklifpro_deploy/TeklifPro_Server_1.0.0_1-d5aabc2.zip -d /root/teklifpro_kurulum
sudo cp /root/teklifpro_kurulum/TeklifPro_Server/.env.example /root/teklifpro_kurulum/TeklifPro_Server/.env
sudo sed -i 's/^ENVIRONMENT=.*/ENVIRONMENT=production/' /root/teklifpro_kurulum/TeklifPro_Server/.env
sudo grep -E '^(ENVIRONMENT|TEKLIFPRO_PORT|DATABASE_URL)=' /root/teklifpro_kurulum/TeklifPro_Server/.env

# 2.2 Kurulum (başka hiçbir servise, porta, siteye dokunmaz; port doluysa durur)
sudo /root/teklifpro_kurulum/TeklifPro_Server/install.sh
#   son satır: "KURULUM TAMAM"

# 2.3 Kontrol
curl -s http://127.0.0.1:8055/api/v1/health; echo                         # "environment":"production"
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8055/api/v1/customers/   # 401
sudo /opt/teklifpro/current/diagnose.sh | tail -40                          # gizli değer basmaz

# 2.4 Geçici test hesabı (Faz 5a denemesi için; geçiş günü DB değişince kendiliğinden gider)
sudo /opt/teklifpro/current/teklifpro-admin create --username kurulumtest \
     --email kurulumtest@gudeteknoloji.com --full-name "Kurulum Test"
#   şifre görünmeyen istemle sorulur (en az 10 karakter)
```

| # | Adım | Doğrulama | Durum |
|---|---|---|---|
| S1 | Ön durum kaydı | Alındı (bkz. §1) | ✅ |
| S2 | Paket yükleme + hash | Eşleşiyor | ✅ |
| S3–S4 | 2.1 + 2.2 | "KURULUM TAMAM" (2026-09-30, `1.0.0+1-d5aabc2`) | ✅ |
| S5 | 2.3 | production, 401, `/docs` 404, izinler 0640/0750, ~59 MB | ✅ |
| S6 | 2.4 geçici hesap `kurulumtest` (yönetici açtı) | API girişi 200 | ✅ |

Geri dönüş: `sudo /opt/teklifpro/current/uninstall.sh` servisi ve kodu kaldırır, veri kalır. Başka hiçbir şey değişmez.

### Faz 3 — Alan adı + HTTPS

**3.0 DNS:** `teklif.gudeteknoloji.com` → A → `178.210.161.55` kaydı natrohost'ta
zaten açık ve dünyadan çözülüyor (2026-09-30 doğrulandı).

**3.1 (yönetici):** Faz 2 bittikten sonra. Dosya ve sertifika adı
`teklifpro`'dur. Bu ad, eski uygulamanın `teklif.gudeteknoloji.com.tr`
dosyasıyla karışmasın diye seçildi.

```bash
sudo test -e /etc/nginx/sites-available/teklifpro && echo "VAR - DUR" || echo "yok, devam"
sudo sed 's/teklif\.example\.com/teklif.gudeteknoloji.com/g' \
     /opt/teklifpro/current/proxy/nginx.conf.example \
  | sudo tee /etc/nginx/sites-available/teklifpro > /dev/null
sudo grep -n server_name /etc/nginx/sites-available/teklifpro      # yalnız: teklif.gudeteknoloji.com
sudo ln -s /etc/nginx/sites-available/teklifpro /etc/nginx/sites-enabled/teklifpro
sudo nginx -t && sudo systemctl reload nginx          # nginx -t hata verirse reload YAPILMAZ
sudo certbot --nginx --cert-name teklifpro -d teklif.gudeteknoloji.com --redirect
sudo nginx -t && sudo certbot certificates --cert-name teklifpro
```

| # | Adım | Doğrulama | Durum |
|---|---|---|---|
| Y1 | DNS A kaydı | Google/Cloudflare/sunucu → `178.210.161.55` | ✅ |
| Y2 | Site dosyası `teklifpro` + `nginx -t` + reload (yönetici, 2026-09-30 17:24 UTC; önce `/etc/nginx` ve `/etc/letsencrypt` yedeği `/root/teklifpro_kurulum/`) | OK | ✅ |
| Y3 | certbot `--cert-name teklifpro` | Let's Encrypt, `CN=teklif.gudeteknoloji.com`, bitiş 2026-12-29, otomatik yenileme | ✅ |
| Y4 | Dış test (tam TLS doğrulamalı): health 200 `production`, veri ucu 401, `/docs` `/openapi.json` `/` 404, `http://` → 301 https, giriş 6 denemeden sonra 429. Sertifika `CN=teklif.gudeteknoloji.com`; `api.` kendi sertifikasını sunmaya devam ediyor | Hepsi beklenen | ✅ |
| Y5 | Diğer siteler ön durumla aynı, yeni dış port yok | pm2, docker, portlar, 7 sitenin kodları aynı; fark yalnız `teklifpro*` | ✅ |

Geri dönüş:

```bash
sudo rm /etc/nginx/sites-enabled/teklifpro
sudo nginx -t && sudo systemctl reload nginx
```

Diğer sitelerin dosyalarına yazılmaz.

### Faz 5a — İstemci sürümü (geçişten önce)

| # | Adım | Doğrulama | Durum |
|---|---|---|---|
| I1 | `prepare_release.ps1 -ApiBase <https>`: merkezi sürüm `dist\` altına, günlük kullanım yerel kalır; `-Install` geçiş günü içindir. Launcher merkezi derlemede yerel sunucu başlatmaz. Bağlantı ekranı merkezi modda internet kontrolünü söyler. | `a1a40e2`; analyze 0, 267 test | ✅ |
| I2 | `dist\TeklifPro_Windows_1.0.0_1_84bdd2b_dirty_central\teklif_pro.exe` derlendi (app.so yalnız merkezi adresi içeriyor; `build\` yerel kaldı). API duman testi sunucuda geçti: giriş, müşteri, 2 kalemli teklif, servis formu, EUR/USD kuru (TCMB), sistem durumu. Oluşturulan "KURULUM TESTİ" kayıtları geçiş günü içe almayla silinir. | Ağ doğrulaması I3'te yapıldı. Ekranda PDF ve kayıt denemesi kullanıcının ilk kullanımında yapılır. | ✅ |

Bilinen görsel konu: ana sayfadaki iletişim kartında "Web: 127.0.0.1:8055 (Local)" yazıyor. Bu yazı working tree'deki commit edilmemiş bir yerel geliştirme düzenlemesinden geliyor; HEAD'de `Branding.website` kullanılır. Yalnız yazı; bağlantı yapmaz. Düzeltme kullanıcı kararına bırakıldı.

Diğer bilgisayarlara dağıtım: `dist\TeklifPro_Windows_…_central\` klasörü olduğu
gibi kopyalanır, masaüstüne `teklif_pro.exe` kısayolu konur. Python, backend
ya da `TeklifPro.bat` gerekmez.

### GEÇİŞ GÜNÜ — Faz 4 (veri) + Faz 5b (istemciler)

Süre: ~30 dakika. Bu sürede Windows'ta veri girilmez.

| # | Kim | Adım | Doğrulama | Durum |
|---|---|---|---|---|
| V1 | siz | Windows'ta Teklif Pro kapalı (uygulama ve 8055 yok; açılışta başlatan görev yok) | 2026-09-30 20:40 | ✅ |
| V2 | ben | Tutarlı kopya `backups\cutover\teklif_pro_windows_final_20260930_204046.db` (arşiv, gitignored), integrity ok, sha256 `155a53d4…`; sunucuya 0600 yüklendi, hash eşleşti | 6 müşteri, 653 ürün, 17 teklif, 156 kalem, 2 fatura, 2 servis, 1 kullanıcı | ✅ |
| V3 | ben (root) | `import_db.sh` → 18 tablonun sayıları birebir; test DB'si `backups/pre_import/` altında; içe alma sonrası manual yedek | FARKLI satırı yok | ✅ |
| V4 | ben (root) | `cenk` şifresi değiştirildi (güçlü, rastgele; kullanıcıya iletildi). `test1234` → 401; `kurulumtest` içe almayla silindi → 401 | Yeni şifreyle giriş 200 | ✅ |
| V5 | ben | Yüklenen kopya sunucudan silindi; API sayımları Windows ile aynı; KURULUM TESTİ kayıtları yok; günlük/haftalık/aylık yedek alındı, verify ok | Birebir | ✅ |
| I3 | ben | Bu bilgisayar: `prepare_release.ps1 -ApiBase https://teklif.gudeteknoloji.com/api/v1 -Install -Shortcut` (b36bbdc; analyze 0, testler geçti). Masaüstünde yalnız "Teklif Pro" → `TeklifPro.bat` (merkezi). Eski "baslat - Kısayol" (yerel geliştirme) `backups\cutover\` altına taşındı. Diğer bilgisayarlar için: `dist\TeklifPro_Windows_1.0.0_1_b36bbdc_dirty_central\` | Uygulama açılışında sunucu nginx kaydında `Dart/3.11` `GET /api/v1/health 200` (aynı saniye); yerelde 8055 dinleyen/bağlanan yok, uvicorn süreci yok; launcher "yerel sunucu başlatılmadı" | ✅ |
| V6 | ben | `backend/dev_teklif_pro.db` yalnız geliştirme/arşiv; merkezi derleme onu hiç açmaz. Son hali `backups\cutover\` altında | — | ✅ |

Geri dönüş (acil): arşivdeki "baslat" kısayolu yerel sistemi açar ama geçişten
sonra girilen veriyi içermez; tercih edilen yol sunucuda `backup.sh restore`.

### Faz 6 — İşletim

| # | Adım | Doğrulama | Durum |
|---|---|---|---|
| O1 | Gerçek veriyle ilk yedek elle alındı (daily/weekly/monthly + manual), `verify` ok. Zamanlayıcı her gece ~03:15 | `backup.sh list` | ✅ |
| O2 | **Sunucu dışı yedek**: yedekler şu an yalnız sunucu diskinde. Hedef seçimi gerekiyor (bu bilgisayara SSH anahtarıyla günlük çekme ya da bulut) | Dışarıda güncel kopya | ⬜ açık |
| O3 | Dış izleme: `https://teklif.gudeteknoloji.com/api/v1/health` 5 dakikada bir (ör. UptimeRobot); hesap açılışı gerekiyor | Uyarı geliyor | ⬜ açık |
| O4 | Geri yükleme tatbikatı: günlük yedek geçici klasöre açıldı; integrity ok, 18 tablonun sayıları canlıyla aynı; geçici klasör silindi | Başarılı | ✅ |

### Faz 7 — Kapanış

| # | Adım | Durum |
|---|---|---|
| C1 | Sunucu: `/root/teklifpro_kurulum` (paket + certbot öncesi yedekler), `/home/gudeteknoloji/teklifpro_deploy`, `backups/pre_import` (test DB) ve görev betikleri silindi. Yerel: geçici betikler, prova paketleri, eski sürüm zip'leri ve deneme istemcisi silindi | ✅ |
| C2 | SSH şifreleri (`gudeteknoloji`, `salihceylan`) değiştirilir (**siz**) | ⬜ |
| C3 | Öneri: SSH'ta anahtar ile giriş. Şifreyle girişin kapatılması tüm hesapları etkiler; yöneticiyle birlikte karar verilir. | ⬜ |
| C4 | Bu belgede bütün durumlar güncellendi | ✅ |

### Faz 8 — Tüm Flutter projesi canlıda (web istemcisi dahil)

| # | Adım | Doğrulama | Durum |
|---|---|---|---|
| W1 | `lib/core/constants.dart`: varsayılan API canlı sunucu; web kendi kökenini (`/api/v1`) kullanır; yerel sunucu yalnız `--dart-define=API_BASE_URL=http://127.0.0.1:8055/api/v1` ile | `test/constants_test.dart` | ✅ |
| W2 | Sunucuda karşılığı olmayan özellikler gizlendi ve rotaları yönlendiriliyor: kayıt, cihaz oturumu / karekod girişi, web push (`AppConstants` bayrakları) | `router_redirect_test`; web girişinde düğmeler yok | ✅ |
| W3 | `web_dev_config.yaml`: `flutter run -d chrome` `/api/`'yi canlıya iletir (CORS değişmedi). **Geliştirmede yapılan kayıtlar canlı veriye yazılır.** | web-server oturumunda `/api/v1/health` → canlı 200 | ✅ |
| W4 | Sunucu `f32b62a`'ya güncellendi (`update.sh`, pre_update DB kopyası); `install_web.sh` ile web `/opt/teklifpro/web/releases/<sürüm>`, `current` bağlantısı | Veri sayıları aynı | ✅ |
| W5 | nginx `teklifpro` site dosyası: `location / { return 404; }` → web kökü (`try_files`, `no-cache`, nosniff, SAMEORIGIN, gzip, wasm türü). Önceki dosya kopyalanıp `nginx -t` sonrası reload edildi | Dışarıdan `/` 200 html, `main.dart.js` 200, `.wasm` `application/wasm`, API 200/401, `http` → 301; diğer projeler aynı | ✅ |
| W6 | Headless Chrome ile `https://teklif.gudeteknoloji.com/#/login` açıldı | Giriş ekranı çizildi; kayıt/karekod yok | ✅ |
| W7 | Windows istemcisi yeni kodla yeniden derlendi (`prepare_release.ps1 -Shortcut`, a70a8a4; analyze 0, testler geçti); dağıtım kopyası `dist\TeklifPro_Windows_1.0.0_1_a70a8a4_dirty_central\` | build_info central | ✅ |
| W8 | Temizlik: sunucuda yüklenen paketler ve site dosyası kopyası silindi; `pre_update` DB kopyası ve önceki API sürümü (geri dönüş için) duruyor | — | ✅ |

Web güncelleme: `backend\.venv\Scripts\python.exe deploy\build_web_bundle.py` →
`dist\TeklifPro_Web_<sürüm>.zip` → sunucuya kopyala →
`sudo /opt/teklifpro/current/install_web.sh <zip>`. API yeniden başlamaz.

## 5. Değişmez kurallar

- Mevcut sitelere, servislere, pm2 süreçlerine, docker'a, veritabanlarına ve
  `/opt/teklif_pro` klasörüne **dokunulmaz**, okunmaz.
- **`api.gudeteknoloji.com.tr` Teklif Pro için hiçbir şekilde kullanılmaz.**
  Adresi, sertifikası, nginx bloğu ve arkasındaki uygulama (kapı kontrol, 8080)
  kapsam dışıdır. Teklif Pro yalnız `teklif.gudeteknoloji.com` + kendi
  `teklifpro` site dosyası + kendi `teklifpro` sertifikası ile yayınlanır.
- Yalnız şu yollar oluşturulur:
  - `/opt/teklifpro`, `/etc/teklifpro`, `/var/lib/teklifpro`, `/var/log/teklifpro`;
  - `teklifpro*` systemd birimleri;
  - tek bir nginx site dosyası ve onun sertifikası.
- Her nginx değişikliğinden önce `nginx -t` çalışır; hata varsa reload yapılmaz.
- Uvicorn tek worker ile çalışır (SQLite).
- Yıkıcı geri yükleme canlı DB'de denenmez.
- Gerçek müşteri verisinin kopyaları iş bitince silinir.

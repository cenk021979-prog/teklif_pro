# Teklif Pro — Canlıya Alma Planı (Sunucu)

Tarih: 2026-09-30 · Durum: **Faz 0 — kararlar bekleniyor**

Bu belge Teklif Pro API'sinin şirket sunucusunda gerçek kullanıma açılma
adımlarını ve her adımın durumunu tutar. Şifre, token, SECRET_KEY ve SSH
erişim ayrıntıları **bu belgeye yazılmaz**.

Durum işaretleri: ⬜ yapılmadı · 🔄 sürüyor · ✅ tamam · ⛔ engel · ⏭️ atlandı

---

## 1. Sunucu envanteri (salt-okunur keşif, 2026-09-30)

| Konu | Bulgu | Etkisi |
|---|---|---|
| İşletim sistemi | Ubuntu 22.04.5 LTS, kernel 5.15, 2 çekirdek, 1.9 GB RAM (+4 GB swap), diskte 22 GB boş | Yük açısından yeterli (servis ~80 MB) |
| Python | Yalnız **3.10.12** (`python3.10-venv` kurulu) | Paket şu an 3.11+ istiyor → **K3** |
| Yetki | Bağlanılan hesapta **sudo yok**; sudo yalnız başka bir yönetici hesabında | Kurulum, nginx ve sertifika root ister → **K1** |
| Web sunucusu | nginx + certbot (Let's Encrypt, otomatik yenileme timer'ı açık) | Yeni site dosyası + sertifika eklenecek |
| Mevcut siteler | `api.`, `dijitarla.`, `evotomasyon.`, `myai.`, `remotedesktop.`, `workflow.`, `teklif.gudeteknoloji.com.tr` | **Hiçbirine dokunulmayacak** |
| `teklif.gudeteknoloji.com.tr` | nginx'te `127.0.0.1:8001`'e giden **başka bir teklif uygulaması** (`/opt/teklif_pro`, pm2). DNS kaydı yok, yani dışarıdan erişilemiyor. | Bu ad ve klasör bizim değil → **K2** |
| Port 8055 | Boş | Varsayılan port kullanılabilir |
| Diğer | docker, postgres, redis, mosquitto/emqx, php-fpm, fail2ban, unattended-upgrades çalışıyor | Dokunulmaz |
| Giden erişim | PyPI 200, TCMB 200 | pip kurulumu ve kur servisi çalışır |
| DNS | `gudeteknoloji.com.tr` NS: trdns.com; joker (*) kayıt yok | Yeni alt alan adı için A kaydı elle açılmalı |

## 2. Kararlar (Faz 0)

| # | Karar | Seçenekler | Öneri |
|---|---|---|---|
| **K1** | Root erişimi | (a) Sunucu yöneticisi kurulum süresince bu hesabı `sudo` grubuna ekler, iş bitince çıkarır. (b) Komutları yönetici kendisi çalıştırır. | **(a)**: Süre sınırlı ve iz bırakır. Kapanışta geri alınır. |
| **K2** | Alan adı | (a) Yeni ad: `teklifpro.gudeteknoloji.com.tr`. (b) Eski `teklif.` adını devralmak, bu da eski uygulamanın nginx kaydını değiştirmek demek. | **(a)**: Eski sisteme hiç dokunulmaz. |
| **K3** | Python sürümü | (a) Uygulamayı Python 3.10'da doğrulamak: tüm testler + Ubuntu 22.04 kurulum provası. Geçerse alt sınır 3.10'a iner. (b) deadsnakes PPA ile sistem geneline python3.11 kurmak. | **(a)**: Paylaşılan sunucuda sistem paketi değişmez. |
| **K4** | Veri | (a) Boş başlanır; ürün kataloğu Excel'den yüklenir. (b) Windows'taki gerçek DB bir kerelik taşınır (Faz 4). | Gerçek kullanım için **(b)**. Taşıma anında Windows'ta veri girişi durur. |
| **K5** | İstemciler | Windows uygulaması merkezi adrese bağlanan sürümle yeniden derlenir. Launcher yerel backend'i başlatmaz. | Kişi ve bilgisayar listesi gerekli. |
| **K6** | Kullanıcılar | Açılacak hesaplar (kullanıcı adı, e-posta, ad) | Şifreyi her kişi kendisi, görünmeyen istemde girer. |

## 3. Aşamalar

### Faz 1 — Yerel hazırlık (sunucuya dokunmaz)

| # | Adım | Doğrulama | Durum |
|---|---|---|---|
| P1 | Backend testlerini Python 3.10 konteynerinde çalıştır (K3-a) | pytest tamamı yeşil | ⬜ |
| P2 | Paketin Python alt sınırını 3.10'a indir. Metinlerdeki "TEST / PILOT" ifadesini ortama göre (test/production) yaz. | `test_server_package` yeşil | ⬜ |
| P3 | Ubuntu 22.04 systemd konteynerinde kurulum provası: install, create_user, login, 401, yedek, update ve geri dönüş | Hepsi geçer; konteyner silinir | ⬜ |
| P4 | nginx site dosyası taslağı: yalnız `/api/`, 25 MB gövde, `/api/v1/auth/login` için hız sınırı, `X-Forwarded-*` | `nginx -t` (provada) | ⬜ |
| P5 | Paketi temiz HEAD'den üret (`deploy/build_server_zip.py`), sha256 al | zip taraması temiz | ⬜ |

### Faz 2 — Sunucuya kurulum (K1 gerekli)

| # | Adım | Doğrulama | Durum |
|---|---|---|---|
| S1 | Ön durum kaydı: dinlenen portlar, `nginx -T` özeti, çalışan servisler, mevcut sitelerin HTTP kodları | Çıktı saklanır; sonda karşılaştırılır | ⬜ |
| S2 | ZIP + sha256 kullanıcı evine yüklenir, hash doğrulanır | sha256 eşleşir | ⬜ |
| S3 | `.env`: `ENVIRONMENT=production`, `TEKLIFPRO_PORT=8055`, `SECRET_KEY` boş (kurulumda üretilir) | — | ⬜ |
| S4 | `sudo ./install.sh` | "KURULUM TAMAM" | ⬜ |
| S5 | Yerel kontrol: `/api/v1/health` → `environment: production`; `/customers/` → 401; `/docs` → 404; `diagnose.sh` | Hepsi beklenen | ⬜ |
| S6 | Kullanıcılar (K6): `teklifpro-admin create …`, şifreyi kişi girer | `teklifpro-admin list` | ⬜ |

Geri dönüş: `sudo /opt/teklifpro/current/uninstall.sh` servisi ve kodu kaldırır, veri kalır. Başka hiçbir şey değişmemiş olur.

### Faz 3 — Dışarıya açma (K2 gerekli)

| # | Adım | Doğrulama | Durum |
|---|---|---|---|
| Y1 | DNS: `teklifpro` A kaydı → `178.210.161.55` (trdns paneli, **sizin adımınız**) | Dışarıdan çözülür | ⬜ |
| Y2 | `/etc/nginx/sites-available/teklifpro.gudeteknoloji.com.tr` + `sites-enabled` bağlantısı (önce yalnız 80) | `nginx -t` OK, sonra `systemctl reload nginx` | ⬜ |
| Y3 | `certbot --nginx -d teklifpro.gudeteknoloji.com.tr` (yalnız bu ad; HTTP→HTTPS yönlendirmesi) | Sertifika listede, yenileme timer'ı kapsıyor | ⬜ |
| Y4 | Dış test: health 200, veri ucu 401, `/docs` 404, `http://` → 301, giriş hız sınırı devrede | curl çıktıları | ⬜ |
| Y5 | Diğer siteler S1'deki kodlarla aynı; başka port açılmadı | Karşılaştırma farksız | ⬜ |

Geri dönüş: site bağlantısı silinir, `nginx -t && systemctl reload nginx`. Diğer sitelerin dosyalarına hiç yazılmaz.

### Faz 4 — Gerçek veri (K4-b seçilirse)

| # | Adım | Doğrulama | Durum |
|---|---|---|---|
| V1 | Taşıma saati belirlenir; Windows'ta veri girişi durur ve uygulama kapatılır | — | ⬜ |
| V2 | Windows'ta son yedek + `integrity_check`; kayıt sayıları not edilir | ok + sayılar | ⬜ |
| V3 | Sunucuda servis durur, boş DB `pre_update` klasörüne alınır, taşınan DB yerleşir (0640 teklifpro), `alembic upgrade head`, servis başlar | health OK | ⬜ |
| V4 | Sayım karşılaştırması: müşteri, ürün, teklif, kalem, servis formu, kullanıcı. Örnek bir teklifin toplamı iki tarafta aynı. | Birebir | ⬜ |
| V5 | Taşınan kullanıcıların şifreleri gerekirse `teklifpro-admin set-password` ile yenilenir | Giriş başarılı | ⬜ |
| V6 | Windows'taki yerel DB salt-okunur arşiv olarak saklanır; yerel backend artık başlatılmaz | — | ⬜ |

Geri dönüş: Windows DB'si değişmeden durur. Sunucuda `backup.sh restore` ile önceki kopyaya dönülür.

### Faz 5 — İstemciler (K5)

| # | Adım | Doğrulama | Durum |
|---|---|---|---|
| I1 | `prepare_release.ps1`'e merkezi adres parametresi; launcher'a "merkezi mod" (yerel backend başlatmaz, yalnız uygulamayı açar) | Flutter testleri + analyze 0 | ⬜ |
| I2 | `API_BASE_URL=https://teklifpro.gudeteknoloji.com.tr/api/v1` ile Windows sürümü | Uygulama sunucuya bağlanır | ⬜ |
| I3 | Kullanıcı bilgisayarlarına dağıtım + duman testi: giriş, müşteri, teklif, PDF, servis formu, oturum süresi dolunca girişe dönüş | Kontrol listesi | ⬜ |

### Faz 6 — İşletim

| # | Adım | Doğrulama | Durum |
|---|---|---|---|
| O1 | Günlük yedek timer'ı ilk gece çalıştı mı: `backup.sh list`, `verify` | Yedek var, bütünlük ok | ⬜ |
| O2 | **Sunucu dışı yedek**: Windows bilgisayar her gün son yedeği SSH ile çeker (yalnız okuma yetkili anahtar), ya da bulut hedefi | Dışarıda en az 1 güncel kopya | ⬜ |
| O3 | Dış izleme: health ucunu 5 dakikada bir yoklayan servis (ör. UptimeRobot) | Uyarı e-postası geliyor | ⬜ |
| O4 | Geri yükleme tatbikatı: yedeği ayrı bir klasöre açıp sayım kontrolü (**canlı DB'ye değil**) | Başarılı | ⬜ |

### Faz 7 — Kapanış

| # | Adım | Durum |
|---|---|---|
| C1 | Geçici sudo yetkisi kaldırılır (K1-a) | ⬜ |
| C2 | SSH şifresi değiştirilir (**siz**) | ⬜ |
| C3 | Öneri: SSH'ta anahtar ile giriş. Şifreyle girişin kapatılması tüm hesapları etkiler, bu yüzden sunucu yöneticisiyle birlikte karar verilir. | ⬜ |
| C4 | Bu belgede bütün durumlar güncellenir; sürüm ve tarih işlenir | ⬜ |

## 4. Değişmez kurallar

- Mevcut sitelere, servislere, pm2 süreçlerine, docker'a, veritabanlarına ve
  `/opt/teklif_pro` klasörüne **dokunulmaz**, okunmaz.
- Yalnız şu yollar oluşturulur: `/opt/teklifpro`, `/etc/teklifpro`,
  `/var/lib/teklifpro`, `/var/log/teklifpro`, `teklifpro*` systemd birimleri
  ve tek bir nginx site dosyası.
- Her nginx değişikliğinden önce `nginx -t` çalışır; hata varsa reload yapılmaz.
- Uvicorn tek worker ile çalışır (SQLite).
- Yıkıcı geri yükleme canlı DB'de denenmez.

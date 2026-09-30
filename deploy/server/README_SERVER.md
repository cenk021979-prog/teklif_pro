# Teklif Pro API — Sunucu Kurulumu

> Aynı paket test ve production için kullanılır; fark `.env` içindeki
> `ENVIRONMENT` değeridir. Gerçek verinin taşınması ayrı bir adımdır
> (bkz. `docs/operations/production_go_live.md`, Faz 4).

## 1. Sistem nedir?

Teklif Pro, küçük bir güvenlik/bina teknolojileri firmasının teklif, servis
formu ve cari takibini yapan uygulamanın arka ucudur. Windows (ileride Android)
istemcisi bu API'ye HTTPS üzerinden bağlanır.

- FastAPI + Uvicorn, **tek süreç**, SQLite (tek dosya).
- Kimlik: kullanıcı adı/şifre ile giriş → imzalı Bearer token. `/health` ve
  `/auth/login` dışındaki tüm uçlar token ister.
- Kayıt ucu yoktur; kullanıcıları siz `teklifpro-admin` ile açarsınız.
- Dışarıya bağımlılığı: günlük TCMB kur isteği (tcmb.gov.tr, giden HTTPS).

## 2. Mimari

```
İstemci ──HTTPS──> Nginx/Caddy (sizin) ──> 127.0.0.1:8055 uvicorn (teklifpro kullanıcısı)
                                                    └──> /var/lib/teklifpro/teklif_pro.db
```

| Yer | İçerik | Sahip |
|---|---|---|
| `/opt/teklifpro/releases/<sürüm>/` | kod, betikler, sürüme özel `venv/` | root, salt okunur |
| `/opt/teklifpro/current` | çalışan sürüme symlink | root |
| `/etc/teklifpro/teklifpro.env` | ayar (SECRET_KEY dahil) | root:teklifpro 0640 |
| `/var/lib/teklifpro/` | `teklif_pro.db`, `backups/`, `cache/`, `config/` | teklifpro 0750 |
| `/var/log/teklifpro/` | uygulama yan kayıtları (ana kayıt journald) | teklifpro |
| `/etc/systemd/system/teklifpro*.{service,timer}` | servis + günlük yedek | root |

Servis sandbox'lıdır (`ProtectSystem=strict`); yalnız `/var/lib/teklifpro` ve
`/var/log/teklifpro`'ya yazabilir. Başka servis, port, sistem Python paketi ya
da web sunucusu ayarına dokunulmaz.

## 3. Kurulum

Gereken: Python 3.10+ (Ubuntu 22.04 / Debian 12), `python3-venv`, systemd, `iproute2` (`ss`), pip için
giden internet (PyPI).

```bash
unzip TeklifPro_Server_<sürüm>.zip
cd TeklifPro_Server
cp .env.example .env
nano .env                      # en azından ENVIRONMENT ve port; SECRET_KEY boş kalabilir
sudo ./install.sh
```

`install.sh`:
- ön koşulları ve portu kontrol eder; port doluysa **hiçbir şeyi durdurmadan** çıkar;
- `teklifpro` sistem kullanıcısını, klasörleri, sürüm klasörü + kendi venv'ini kurar;
- `.env`'i `/etc/teklifpro/teklifpro.env`'e kopyalar (**varsa üzerine yazmaz**),
  SECRET_KEY boşsa rastgele üretir (ekrana basmaz);
- veritabanını oluşturur/yükseltir (`alembic upgrade head`; DB varsa önce yedek);
- `teklifpro.service` ve `teklifpro-backup.timer`'ı etkinleştirir, `/health`'i bekler.

İlk kullanıcı:

```bash
sudo /opt/teklifpro/current/teklifpro-admin create --username cenk \
     --email cenk@example.com --full-name "Cenk" --company "Güde Teknoloji"
# şifre görünmeyen istemle sorulur (en az 10 karakter)
```

Kontrol: `/opt/teklifpro/current/healthcheck.sh` → `OK`.

Veritabanı **boş** başlar (ürün kataloğu, müşteri yok). Gerçek Windows
verisi kurulumla taşınmaz; taşıma planlı bir kesinti adımıdır.

## 4. `.env`

| Anahtar | Varsayılan | Not |
|---|---|---|
| `ENVIRONMENT` | `test` | `test` / `production`. `development` yazmayın: güvenlik kontrollerini kapatır. |
| `SECRET_KEY` | boş → üretilir | ≥ 32 karakter. Değişirse tüm oturumlar düşer. |
| `DATABASE_URL` | `sqlite+aiosqlite:////var/lib/teklifpro/teklif_pro.db` | `/var/lib/teklifpro` altında olmalı. |
| `TEKLIFPRO_HOST` / `TEKLIFPRO_PORT` | `127.0.0.1` / `8055` | Port çakışırsa değiştirin; proxy'yi de güncelleyin. |
| `ACCESS_TOKEN_EXPIRE_MINUTES` | `10080` (7 gün) | Süre dolunca istemci girişe döner. |
| `CORS_ORIGINS` | boş (kapalı) | Yalnız tarayıcı istemcisi olursa kökeni yazın. Windows/Android için gerekmez. |
| `TEKLIFPRO_*_DIR` | `/var/lib/teklifpro/...`, `/var/log/teklifpro` | Değiştirirseniz systemd `ReadWritePaths`'i de güncelleyin. |

Kurulumdan sonra ayar: `/etc/teklifpro/teklifpro.env` → `sudo systemctl restart teklifpro`.

## 5. Subdomain / reverse proxy

`/opt/teklifpro/current/proxy/` içinde `nginx.conf.example` ve
`Caddyfile.example` var. Kurulum bunları **uygulamaz**; kendi düzeninize ekleyin.
Nginx örneği `/api/`'yi uygulamaya iletir, kök adresten web istemcisini
(`/opt/teklifpro/web/current`, bkz. 8b) sunar; gövde sınırı 25 MB (Excel içe
aktarma); giriş ucunda IP başına hız sınırı vardır. Örnek yalnız 80'i dinler,
443 ve yönlendirmeyi `certbot --nginx` ekler.
HTTPS proxy'de sonlanır; uygulama `X-Forwarded-*` başlıklarına yalnız
127.0.0.1'den güvenir.

Test: `curl -s https://<alan-adı>/api/v1/health` →
`{"status":"ok",...,"environment":"production"}`; `.../api/v1/customers/` → **401**.

## 6. Servis yönetimi

```bash
sudo systemctl status|restart|stop|start teklifpro
sudo journalctl -u teklifpro -f            # canlı kayıt
sudo systemctl list-timers teklifpro-backup.timer
```

Kayıtlarda token, şifre veya SECRET_KEY yazılmaz; access log yalnız yol ve
durum kodunu içerir. `/docs` ve `/openapi.json` bu ortamda kapalıdır.

## 7. Güncelleme ve geri dönüş

```bash
cd /tmp && unzip -q TeklifPro_Server_<yeni>.zip
sudo /tmp/TeklifPro_Server/update.sh /tmp/TeklifPro_Server_<yeni>.zip
```

Yeni paketin **kendi** `update.sh`'ini çalıştırın: güncelleme mantığındaki
düzeltmeler böylece hemen geçerli olur. (`/opt/teklifpro/current/update.sh`
de çalışır ama çalışan sürümün, yani bir önceki paketin betiğidir.)

Sıra: yeni sürüm klasörü + venv (eski sürüm çalışırken) → servis durur →
DB kopyası (`backups/pre_update/`) + yedek → symlink → migration → başlat →
sağlık. Migration veya sağlık başarısızsa betik **otomatik** olarak eski sürüme
döner ve DB'yi güncelleme öncesi kopyadan geri koyar. Son 3 sürüm tutulur.
Birim dosyası yeni pakette değiştiyse otomatik değiştirilmez, uyarı verilir.

Elle geri dönüş (gerekirse):

```bash
sudo systemctl stop teklifpro
sudo ln -sfn /opt/teklifpro/releases/<eski-sürüm> /opt/teklifpro/current
sudo /opt/teklifpro/current/backup.sh restore /var/lib/teklifpro/backups/pre_update/<dosya>.db
```

## 8. Yedek

- `teklifpro-backup.timer` her gün ~03:15: SQLite online backup →
  `integrity_check` → gzip → `/var/lib/teklifpro/backups/{daily,weekly,monthly}`
  (7 / 5 / 12 adet). Güncelleme öncesi kopyalar `pre_update/`.
- Elle: `sudo .../backup.sh` (günde bir) · hemen ek kopya: `backup.sh now` ·
  liste: `backup.sh list` · doğrula: `backup.sh verify <dosya>`.
- Geri yükle: `sudo .../backup.sh restore <dosya>` (onay ister, önce mevcut
  DB'nin güvenlik kopyasını alır, servisi durdurup başlatır).
- Budama yalnız aracın kendi adlandırdığı dosyalarda yapılır. Kendi
  snapshot/yedek sisteminiz varsa `/var/lib/teklifpro`'yu kapsaması yeterli;
  çakışma olmaz (SQLite dosyasını çalışırken kopyalamak yerine
  `backups/daily/` altındaki tutarlı kopyaları almanız önerilir).

## 8a. Başka kurulumdan veri alma (bir kez)

Windows'taki (ya da başka bir sunucudaki) Teklif Pro veritabanını taşımak için:

```bash
sudo /opt/teklifpro/current/import_db.sh /home/<kullanıcı>/teklif_pro_kaynak.db
```

Kaynak salt okunur açılır, bütünlük kontrolünden geçer ve tablo sayımları
gösterilir. `EVET` onayından sonra servis durur, mevcut DB
`backups/pre_import/` altına kopyalanır, kaynak yerleşir, migration çalışır ve
servis başlar. Sonunda sayımlar karşılaştırılır. Hata olursa önceki DB geri
konur. Taşınan hesapların şifreleri kaynaktakiyle aynıdır; dışarı açmadan önce
hepsi `teklifpro-admin set-password` ile değiştirilmelidir.

## 8b. Web istemcisi

Tarayıcıdan kullanım için Flutter web sürümü aynı alan adının kökünden
sunulur; API ile aynı köken olduğundan CORS gerekmez. Paket geliştirme
bilgisayarında üretilir (`deploy/build_web_bundle.py` →
`TeklifPro_Web_<sürüm>.zip`) ve sunucuda kurulur:

```bash
sudo /opt/teklifpro/current/install_web.sh /yol/TeklifPro_Web_<sürüm>.zip
```

Dosyalar `/opt/teklifpro/web/releases/<sürüm>/` altına açılır,
`/opt/teklifpro/web/current` tek adımda yeni sürüme döner (son 3 sürüm
kalır). API servisi yeniden başlamaz. Geri dönüş:
`sudo ln -sfn /opt/teklifpro/web/releases/<eski> /opt/teklifpro/web/current`.

## 9. Tanı

```bash
sudo /opt/teklifpro/current/diagnose.sh
```

Sürüm, Python, servis durumu, port, ayar (değerler gizli; SECRET_KEY yalnız
"tanımlı/uzunluk"), DB yolu, bütünlük, migration sürümü, tablo sayıları,
yedekler, disk ve son kayıtlar. Çıktı `./diagnose.txt`'e de yazılır; bir sorun
olursa bize bu dosyayı göndermeniz yeterli.

## 10. Kaldırma

```bash
sudo /opt/teklifpro/current/uninstall.sh              # servis + kod gider, veri/ayar kalır
sudo /opt/teklifpro/current/uninstall.sh --purge-data  # + veri, ayar, kayıt, kullanıcı (SIL onayı)
```

## Bilinen sınırlar (bilinçli)

- SQLite tek yazar kabul eder; küçük ekip yükü (1–5 kullanıcı) için yeterli.
  Uvicorn'u **birden çok worker ile çalıştırmayın**.
- Rol/yetki yok: her kullanıcı her şeyi görür ve düzenler.
- Oturum kapatma sunucu tarafında token'ı iptal etmez; token süresi dolana
  kadar geçerlidir. Acil durumda SECRET_KEY değiştirip servisi yeniden
  başlatmak tüm oturumları düşürür.
- Giriş denemelerinde hız sınırı uygulamada yok; proxy'de uygulanır
  (Nginx örneğindeki `limit_req`; Caddy için eklenti gerekir).

Değerlendirmeniz bizim için önemli: `SERVER_OWNER_FEEDBACK.md`.

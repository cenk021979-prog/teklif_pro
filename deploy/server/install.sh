#!/usr/bin/env bash
# Teklif Pro — ilk kurulum (ortam .env içindeki ENVIRONMENT ile: test / production).
#   cp .env.example .env && nano .env && sudo ./install.sh
#
# Yapar: teklifpro sistem kullanıcısı, /opt/teklifpro (kod + kendi venv),
# /etc/teklifpro (ayar), /var/lib/teklifpro (veri), /var/log/teklifpro (kayıt),
# DB migration, teklifpro.service + günlük yedek zamanlayıcısı.
# Yapmaz: sistem Python paketlerine dokunmak, başka servisi/portu durdurmak,
# mevcut ayar/veri/birim dosyasının üzerine yazmak, web sunucusu ayarı.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/common.sh
. "$HERE/lib/common.sh"
require_root "$@"

VERSION="$(cat "$HERE/VERSION" 2>/dev/null | head -n 1)"
[ -n "$VERSION" ] || die "VERSION dosyası yok; paket eksik."
log "Teklif Pro $VERSION kuruluyor."

# ---------------------------------------------------------------- ön koşullar
[ -e "$CURRENT_LINK" ] && die "Teklif Pro zaten kurulu ($(head -n 1 "$CURRENT_LINK/VERSION" 2>/dev/null)). Güncelleme için: sudo $CURRENT_LINK/update.sh <yeni.zip>"
command -v systemctl >/dev/null || die "systemd gerekli (systemctl bulunamadı)."
command -v runuser >/dev/null || die "runuser gerekli (util-linux)."
command -v ss >/dev/null || die "ss komutu gerekli (iproute2)."
command -v python3 >/dev/null || die "python3 gerekli (3.10+)."
python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)' \
  || die "Python 3.10+ gerekli; bulunan: $(python3 -V 2>&1)"
python3 -c 'import venv, ensurepip' 2>/dev/null \
  || die "python3 venv modülü eksik (Debian/Ubuntu: apt install python3-venv)."

SRC_ENV="$HERE/.env"
if [ -f "$ENV_FILE" ]; then
  log "Mevcut ayar korunuyor: $ENV_FILE (paketteki .env kullanılmayacak)."
else
  [ -f "$SRC_ENV" ] || die "Önce ayar dosyasını hazırlayın: cp .env.example .env && nano .env"
fi
CHECK_ENV="$ENV_FILE"; [ -f "$CHECK_ENV" ] || CHECK_ENV="$SRC_ENV"

ENVIRONMENT="$(env_value "$CHECK_ENV" ENVIRONMENT)"
case "${ENVIRONMENT:-}" in
  test|production) ;;
  *) die "ENVIRONMENT test ya da production olmalı (bulunan: '${ENVIRONMENT:-boş}')." ;;
esac
log "Ortam: $ENVIRONMENT"
HOST="$(env_value "$CHECK_ENV" TEKLIFPRO_HOST)"; HOST="${HOST:-127.0.0.1}"
PORT="$(env_value "$CHECK_ENV" TEKLIFPRO_PORT)"; PORT="${PORT:-8055}"
case "$HOST" in
  127.0.0.1|::1|localhost) ;;
  *) warn "TEKLIFPRO_HOST=$HOST: API doğrudan ağa açılır. Önerilen 127.0.0.1 + reverse proxy." ;;
esac
DB_URL="$(env_value "$CHECK_ENV" DATABASE_URL)"
case "$DB_URL" in
  "sqlite+aiosqlite:////var/lib/teklifpro/"*) ;;
  *) die "DATABASE_URL /var/lib/teklifpro altında bir SQLite dosyası olmalı (ör. sqlite+aiosqlite:////var/lib/teklifpro/teklif_pro.db)." ;;
esac
if port_in_use "$PORT"; then
  die "Port $PORT kullanımda (başka bir servis). Hiçbir şey durdurulmadı; .env içinde TEKLIFPRO_PORT'u değiştirin."
fi
for unit in "${UNITS[@]}"; do
  [ -e "$UNIT_DIR/$unit" ] && die "$UNIT_DIR/$unit zaten var; üzerine yazılmadı. Önceki kurulum kalıntısıysa: sudo ./uninstall.sh"
done

# ---------------------------------------------------------------- kullanıcı ve klasörler
if ! id "$SERVICE_USER" >/dev/null 2>&1; then
  useradd --system --home-dir "$DATA_DIR" --no-create-home --shell /usr/sbin/nologin "$SERVICE_USER"
  log "Sistem kullanıcısı oluşturuldu: $SERVICE_USER"
fi
install -d -m 0755 -o root -g root "$OPT_DIR" "$RELEASES_DIR"
install -d -m 0750 -o root -g "$SERVICE_USER" "$ETC_DIR"
install -d -m 0750 -o "$SERVICE_USER" -g "$SERVICE_USER" \
  "$DATA_DIR" "$BACKUP_DIR" "$DATA_DIR/cache" "$DATA_DIR/config" "$LOG_DIR"

# ---------------------------------------------------------------- ayar dosyası
if [ ! -f "$ENV_FILE" ]; then
  install -m 0640 -o root -g "$SERVICE_USER" "$SRC_ENV" "$ENV_FILE"
  if [ -z "$(env_value "$ENV_FILE" SECRET_KEY)" ]; then
    KEY="$(python3 -c 'import secrets; print(secrets.token_hex(32))')"
    if grep -qE '^[[:space:]]*SECRET_KEY=' "$ENV_FILE"; then
      sed -i -E "s|^[[:space:]]*SECRET_KEY=.*$|SECRET_KEY=$KEY|" "$ENV_FILE"
    else
      printf 'SECRET_KEY=%s\n' "$KEY" >> "$ENV_FILE"
    fi
    unset KEY
    log "SECRET_KEY üretildi ve $ENV_FILE içine yazıldı (ekrana basılmadı)."
  fi
  log "Ayar kuruldu: $ENV_FILE (0640 root:$SERVICE_USER)."
fi

# ---------------------------------------------------------------- kod + venv
RELEASE="$RELEASES_DIR/$VERSION"
[ -e "$RELEASE" ] && die "$RELEASE zaten var; üzerine yazılmadı."
log "Kod kopyalanıyor: $RELEASE"
install -d -m 0755 "$RELEASE"
cp -a "$HERE/backend" "$HERE/lib" "$HERE/systemd" "$HERE/proxy" "$RELEASE/"
cp -a "$HERE"/VERSION "$HERE"/VERSION.env "$HERE"/*.sh "$HERE"/teklifpro-admin \
      "$HERE"/README_SERVER.md "$HERE"/SERVER_OWNER_FEEDBACK.md "$HERE"/.env.example "$RELEASE/"
chown -R root:root "$RELEASE"
chmod -R go-w "$RELEASE"
chmod 0755 "$RELEASE"/*.sh "$RELEASE"/teklifpro-admin
log "Python ortamı hazırlanıyor (yalnız $RELEASE/venv; sistem paketlerine dokunulmaz)."
python3 -m venv "$RELEASE/venv"
"$RELEASE/venv/bin/pip" install --quiet --disable-pip-version-check --no-cache-dir \
  -r "$RELEASE/backend/requirements-server.txt"
ln -sfn "$RELEASE" "$CURRENT_LINK"

# ---------------------------------------------------------------- veritabanı
DB_PATH="$(db_path_from_env)"
if [ -f "$DB_PATH" ]; then
  log "Mevcut veritabanı bulundu ($DB_PATH); migration öncesi yedek alınıyor."
  run_as_service "$RELEASE" tools/backup.py run --no-external >/dev/null
else
  log "Yeni boş veritabanı oluşturulacak: $DB_PATH"
fi
run_as_service "$RELEASE" -m alembic upgrade head
chmod 0640 "$DB_PATH"
log "Veritabanı şeması güncel."

# ---------------------------------------------------------------- servisler
for unit in "${UNITS[@]}"; do
  install -m 0644 -o root -g root "$RELEASE/systemd/$unit" "$UNIT_DIR/$unit"
done
systemctl daemon-reload
systemctl enable --now teklifpro.service teklifpro-backup.timer >/dev/null

if wait_health "$PORT"; then
  log "KURULUM TAMAM. Sağlık: http://127.0.0.1:$PORT/api/v1/health"
else
  warn "Servis başladı ama sağlık kontrolü geçmedi. Tanı için: sudo ./diagnose.sh"
  exit 1
fi
cat <<EOF

Sonraki adımlar:
  1) İlk kullanıcı:
     sudo $CURRENT_LINK/teklifpro-admin create --username <ad> --email <e-posta> --full-name "<Ad Soyad>"
  2) Reverse proxy: $CURRENT_LINK/proxy/ altındaki örneği kendi Nginx/Caddy düzeninize ekleyin.
  3) Durum: sudo $CURRENT_LINK/diagnose.sh
EOF

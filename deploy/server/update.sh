#!/usr/bin/env bash
# Teklif Pro — güncelleme.
#   sudo /opt/teklifpro/current/update.sh /yol/TeklifPro_Server_<surum>.zip
#
# Akış: paketi aç → sürüm kontrolü → yeni sürüm klasörü + kendi venv →
# servisi durdur → DB kopyası (pre_update) + yedek → sürümü değiştir →
# migration → başlat → sağlık kontrolü.
# Migration veya sağlık kontrolü başarısızsa: eski sürüme döner, DB'yi
# güncelleme öncesi kopyadan geri koyar (servis durduğu için arada yazılan
# veri yoktur) ve eski sürümü başlatır. Ayar ve veri klasörlerine başka dokunmaz.
set -euo pipefail
ZIP="${1:-}"
FORCE="${2:-}"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/common.sh
. "$HERE/lib/common.sh"
require_root "$@"
[ -n "$ZIP" ] && [ -f "$ZIP" ] || die "Kullanım: sudo $0 TeklifPro_Server_<surum>.zip [--force]"
[ -L "$CURRENT_LINK" ] || die "Kurulu Teklif Pro bulunamadı; önce install.sh."

OLD_RELEASE="$(readlink -f "$CURRENT_LINK")"
OLD_VERSION="$(head -n 1 "$OLD_RELEASE/VERSION")"
PORT="$(service_port)"
DB_PATH="$(db_path_from_env)"
[ -n "$DB_PATH" ] || die "DATABASE_URL okunamadı ($ENV_FILE)."

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
python3 -m zipfile -e "$ZIP" "$WORK" || die "Paket açılamadı: $ZIP"
PKG="$WORK/TeklifPro_Server"
[ -f "$PKG/VERSION" ] && [ -d "$PKG/backend" ] || die "Paket yapısı beklenenden farklı (TeklifPro_Server/VERSION yok)."
NEW_VERSION="$(head -n 1 "$PKG/VERSION")"
log "Kurulu: $OLD_VERSION   Yeni: $NEW_VERSION"
if [ "$NEW_VERSION" = "$OLD_VERSION" ] && [ "$FORCE" != "--force" ]; then
  die "Bu sürüm zaten kurulu. Yine de yeniden kurmak için: --force"
fi

NEW_RELEASE="$RELEASES_DIR/$NEW_VERSION"
if [ -e "$NEW_RELEASE" ]; then
  [ "$NEW_RELEASE" = "$OLD_RELEASE" ] && [ "$FORCE" != "--force" ] && die "Çalışan sürüm klasörü: $NEW_RELEASE"
  NEW_RELEASE="$RELEASES_DIR/$NEW_VERSION.$(date +%Y%m%d%H%M%S)"
fi

# ---------------------------------------------------------------- hazırlık (servis çalışırken)
log "Yeni sürüm hazırlanıyor: $NEW_RELEASE"
install -d -m 0755 "$NEW_RELEASE"
cp -a "$PKG/backend" "$PKG/lib" "$PKG/systemd" "$PKG/proxy" "$NEW_RELEASE/"
cp -a "$PKG"/VERSION "$PKG"/VERSION.env "$PKG"/*.sh "$PKG"/teklifpro-admin \
      "$PKG"/README_SERVER.md "$PKG"/SERVER_OWNER_FEEDBACK.md "$PKG"/.env.example "$NEW_RELEASE/"
chown -R root:root "$NEW_RELEASE"; chmod -R go-w "$NEW_RELEASE"
# Python zipfile çalıştırma iznini korumaz.
chmod 0755 "$NEW_RELEASE"/*.sh "$NEW_RELEASE"/teklifpro-admin
python3 -m venv "$NEW_RELEASE/venv"
"$NEW_RELEASE/venv/bin/pip" install --quiet --disable-pip-version-check --no-cache-dir \
  -r "$NEW_RELEASE/backend/requirements-server.txt" || { rm -rf "$NEW_RELEASE"; die "Bağımlılıklar kurulamadı; çalışan sürüme dokunulmadı."; }

for unit in "${UNITS[@]}"; do
  if ! cmp -s "$NEW_RELEASE/systemd/$unit" "$UNIT_DIR/$unit"; then
    warn "$unit yeni pakette farklı. Otomatik değiştirilmedi; farkı inceleyin: diff $UNIT_DIR/$unit $NEW_RELEASE/systemd/$unit"
  fi
done

# ---------------------------------------------------------------- geçiş (servis durur)
STAMP="$(date +%Y%m%d_%H%M%S)"
PRE_DIR="$BACKUP_DIR/pre_update"
install -d -m 0750 -o "$SERVICE_USER" -g "$SERVICE_USER" "$PRE_DIR"
PRE_COPY="$PRE_DIR/teklif_pro_${OLD_VERSION}_${STAMP}.db"

log "Servis durduruluyor."
systemctl stop teklifpro.service
if [ -f "$DB_PATH" ]; then
  snapshot_db "$DB_PATH" "$PRE_COPY" || { systemctl start teklifpro.service; die "Güncelleme öncesi DB kopyası alınamadı; güncelleme iptal, eski sürüm çalışıyor."; }
  chown "$SERVICE_USER:$SERVICE_USER" "$PRE_COPY"; chmod 0640 "$PRE_COPY"
  log "DB kopyası: $PRE_COPY"
  run_as_service "$OLD_RELEASE" tools/backup.py run --no-external >/dev/null || warn "Günlük yedek adımı başarısız; pre_update kopyası mevcut."
fi

rollback() {
  warn "$1 — eski sürüme dönülüyor ($OLD_VERSION)."
  systemctl stop teklifpro.service 2>/dev/null || true
  ln -sfn "$OLD_RELEASE" "$CURRENT_LINK"
  if [ -f "$PRE_COPY" ]; then
    install -m 0640 -o "$SERVICE_USER" -g "$SERVICE_USER" "$PRE_COPY" "$DB_PATH.restore"
    mv -f "$DB_PATH.restore" "$DB_PATH"
    rm -f "$DB_PATH-wal" "$DB_PATH-shm"
    log "DB güncelleme öncesi kopyadan geri kondu."
  fi
  systemctl start teklifpro.service
  if wait_health "$PORT"; then
    log "Eski sürüm ($OLD_VERSION) yeniden çalışıyor. Başarısız sürüm klasörü inceleme için bırakıldı: $NEW_RELEASE"
  else
    warn "Eski sürüm de sağlık kontrolünü geçmedi. sudo $CURRENT_LINK/diagnose.sh çıktısını gönderin."
  fi
  exit 1
}

ln -sfn "$NEW_RELEASE" "$CURRENT_LINK"
log "Migration çalışıyor."
run_as_service "$NEW_RELEASE" -m alembic upgrade head || rollback "Migration başarısız"
[ -f "$DB_PATH" ] && chmod 0640 "$DB_PATH"
systemctl start teklifpro.service
wait_health "$PORT" || rollback "Yeni sürüm sağlık kontrolünü geçmedi"
log "GÜNCELLEME TAMAM: $OLD_VERSION → $NEW_VERSION"

# ---------------------------------------------------------------- eski sürümler (son $KEEP_RELEASES)
mapfile -t OLD < <(ls -1dt "$RELEASES_DIR"/*/ 2>/dev/null | sed 's:/$::' | tail -n +$((KEEP_RELEASES + 1)))
for dir in "${OLD[@]}"; do
  [ "$(readlink -f "$dir")" = "$(readlink -f "$CURRENT_LINK")" ] && continue
  [ -f "$dir/VERSION" ] || continue   # yalnız Teklif Pro sürüm klasörleri
  rm -rf "$dir"
  log "Eski sürüm klasörü kaldırıldı: $dir"
done
log "Geri dönüş gerekirse: README_SERVER.md → 'Güncelleme ve geri dönüş'."

#!/usr/bin/env bash
# Teklif Pro — başka bir kurulumun (ör. Windows) SQLite veritabanını BİR KEZ içe alır.
#   sudo /opt/teklifpro/current/import_db.sh /yol/teklif_pro_kaynak.db
#
# Akış: kaynağın tutarlı kopyası + integrity_check (kaynak salt okunur açılır)
# → tablo sayımları → onay (EVET) → servis durur → mevcut DB'nin kopyası
# (backups/pre_import/) → kaynak yerleşir (0640 teklifpro) → alembic upgrade
# head → servis başlar → sağlık → sayım karşılaştırması → kullanıcı listesi.
# Migration veya sağlık başarısızsa mevcut DB geri konur ve servis başlatılır.
set -euo pipefail
SRC="${1:-}"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/common.sh
. "$HERE/lib/common.sh"
require_root "$@"
[ -n "$SRC" ] && [ -f "$SRC" ] || die "Kullanım: sudo $0 <kaynak.db>"
[ -L "$CURRENT_LINK" ] || die "Kurulu Teklif Pro bulunamadı; önce install.sh."
RELEASE="$(readlink -f "$CURRENT_LINK")"
PORT="$(service_port)"
DB_PATH="$(db_path_from_env)"
[ -n "$DB_PATH" ] || die "DATABASE_URL okunamadı ($ENV_FILE)."
SRC="$(readlink -f "$SRC")"
[ "$SRC" != "$DB_PATH" ] || die "Kaynak, canlı veritabanının kendisi olamaz."

counts() {
  python3 - "$1" <<'PY'
import contextlib, sqlite3, sys
with contextlib.closing(sqlite3.connect(f"file:{sys.argv[1]}?mode=ro", uri=True)) as c:
    names = [r[0] for r in c.execute(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name")]
    for n in names:
        if n == "alembic_version":
            value = c.execute("SELECT group_concat(version_num) FROM alembic_version").fetchone()[0]
        else:
            value = c.execute('SELECT COUNT(*) FROM "%s"' % n.replace('"', '""')).fetchone()[0]
        print("%s\t%s" % (n, value))
PY
}

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
log "Kaynak doğrulanıyor: $SRC"
snapshot_db "$SRC" "$WORK/import.db" || die "Kaynak veritabanı okunamadı ya da bütünlük kontrolünden geçmedi; hiçbir şey değişmedi."
counts "$WORK/import.db" > "$WORK/before.tsv"
python3 - "$WORK/import.db" <<'PY' || die "Kaynakta alembic_version yok; Teklif Pro veritabanı değil. Hiçbir şey değişmedi."
import contextlib, sqlite3, sys
with contextlib.closing(sqlite3.connect(sys.argv[1])) as c:
    c.execute("SELECT version_num FROM alembic_version").fetchone()
PY
log "Kaynak tabloları:"
awk -F'\t' '{printf "    %-28s %12s\n", $1, $2}' "$WORK/before.tsv"

echo
read -r -p "Canlı veritabanı ($DB_PATH) bu kaynakla DEĞİŞTİRİLECEK. Onay için EVET yazın: " answer
[ "$answer" = "EVET" ] || die "Onay verilmedi; hiçbir şey değişmedi."

STAMP="$(date +%Y%m%d_%H%M%S)"
PRE_DIR="$BACKUP_DIR/pre_import"
install -d -m 0750 -o "$SERVICE_USER" -g "$SERVICE_USER" "$PRE_DIR"
PRE_COPY=""

log "Servis durduruluyor."
systemctl stop teklifpro.service
if [ -f "$DB_PATH" ]; then
  PRE_COPY="$PRE_DIR/teklif_pro_before_import_${STAMP}.db"
  snapshot_db "$DB_PATH" "$PRE_COPY" || { systemctl start teklifpro.service; die "Mevcut DB'nin kopyası alınamadı; içe alma iptal, servis yeniden başlatıldı."; }
  chown "$SERVICE_USER:$SERVICE_USER" "$PRE_COPY"; chmod 0640 "$PRE_COPY"
  log "Mevcut DB kopyası: $PRE_COPY"
fi

rollback() {
  warn "$1 — önceki veritabanına dönülüyor."
  systemctl stop teklifpro.service 2>/dev/null || true
  if [ -n "$PRE_COPY" ]; then
    install -m 0640 -o "$SERVICE_USER" -g "$SERVICE_USER" "$PRE_COPY" "$DB_PATH.restore"
    mv -f "$DB_PATH.restore" "$DB_PATH"
  else
    rm -f "$DB_PATH"
  fi
  rm -f "$DB_PATH-wal" "$DB_PATH-shm"
  systemctl start teklifpro.service
  wait_health "$PORT" && log "Önceki veritabanıyla servis çalışıyor." || warn "Servis sağlıklı değil: sudo $CURRENT_LINK/diagnose.sh"
  exit 1
}

install -m 0640 -o "$SERVICE_USER" -g "$SERVICE_USER" "$WORK/import.db" "$DB_PATH.import"
mv -f "$DB_PATH.import" "$DB_PATH"
rm -f "$DB_PATH-wal" "$DB_PATH-shm"
log "Migration çalışıyor."
run_as_service "$RELEASE" -m alembic upgrade head || rollback "Migration başarısız"
chmod 0640 "$DB_PATH"
systemctl start teklifpro.service
wait_health "$PORT" || rollback "Servis sağlık kontrolünü geçmedi"

counts "$DB_PATH" > "$WORK/after.tsv"
log "Sayım karşılaştırması (kaynak → canlı):"
join -t $'\t' -a 1 -a 2 -e '-' -o 0,1.2,2.2 <(sort "$WORK/before.tsv") <(sort "$WORK/after.tsv") \
  | awk -F'\t' '{flag = ($1 == "alembic_version" || $2 == $3) ? "" : "  <-- FARKLI"; printf "    %-28s %12s %12s%s\n", $1, $2, $3, flag}'
log "Kullanıcılar:"
run_as_service "$RELEASE" tools/create_user.py list | sed 's/^/    /'
# Günlük yedek günde bir alınır; bugünkü kopya içe alma öncesine ait olabilir.
if run_as_service "$RELEASE" tools/backup.py now >/dev/null; then
  log "İçe alınan verinin yedeği alındı: $BACKUP_DIR/manual/"
else
  warn "İçe alma sonrası yedek alınamadı; elle: sudo $CURRENT_LINK/backup.sh now"
fi
log "İÇE ALMA TAMAM."
warn "Taşınan hesapların şifreleri kaynaktakiyle aynıdır. Dışarı açmadan önce her hesabın şifresini değiştirin:"
warn "  sudo $CURRENT_LINK/teklifpro-admin set-password --username <ad>   (kullanılmayanlar: deactivate)"

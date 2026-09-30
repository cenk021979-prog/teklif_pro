#!/usr/bin/env bash
# Teklif Pro — tanı raporu. Çıktı ekrana ve ./diagnose.txt dosyasına yazılır.
#   sudo /opt/teklifpro/current/diagnose.sh
# Sır yazdırmaz: SECRET_KEY yalnız "tanımlı/uzunluk" olarak gösterilir,
# kayıt satırlarındaki olası Bearer değerleri maskelenir.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/common.sh
. "$HERE/lib/common.sh"
require_root "$@"
OUT="${DIAGNOSE_OUT:-$PWD/diagnose.txt}"

section() { printf '\n== %s\n' "$1"; }
{
  echo "Teklif Pro tanı raporu — $(date -Is) — $(hostname)"

  section "Sürüm"
  if [ -L "$CURRENT_LINK" ]; then
    echo "Çalışan sürüm: $(head -n 1 "$CURRENT_LINK/VERSION" 2>/dev/null) ($(readlink -f "$CURRENT_LINK"))"
    grep -v '^#' "$CURRENT_LINK/VERSION" 2>/dev/null | sed -n '2,6p'
    echo "Python (venv): $("$CURRENT_LINK/venv/bin/python" -V 2>&1)"
  else
    echo "Kurulu değil ($CURRENT_LINK yok)."
  fi
  echo "Sistem python3: $(python3 -V 2>&1)"
  echo "Sürüm klasörleri: $(ls -1 "$RELEASES_DIR" 2>/dev/null | tr '\n' ' ')"

  section "Servis"
  systemctl is-active teklifpro.service 2>&1 | sed 's/^/teklifpro.service: /'
  systemctl show teklifpro.service -p ActiveEnterTimestamp -p NRestarts -p MainPID 2>/dev/null
  systemctl list-timers teklifpro-backup.timer --no-pager 2>/dev/null | sed -n '1,2p'

  section "Ayar (değerler gizli)"
  if [ -f "$ENV_FILE" ]; then
    ls -l "$ENV_FILE"
    for key in ENVIRONMENT TEKLIFPRO_HOST TEKLIFPRO_PORT ACCESS_TOKEN_EXPIRE_MINUTES CORS_ORIGINS \
               TEKLIFPRO_BACKUP_DIR TEKLIFPRO_CONFIG_DIR TEKLIFPRO_CACHE_DIR TEKLIFPRO_LOG_DIR; do
      echo "$key=$(env_value "$ENV_FILE" "$key")"
    done
    SK="$(env_value "$ENV_FILE" SECRET_KEY)"
    echo "SECRET_KEY: $([ -n "$SK" ] && echo "tanımlı (${#SK} karakter)" || echo "EKSİK")"
    unset SK
  else
    echo "$ENV_FILE yok."
  fi

  section "Ağ"
  PORT="$(service_port)"
  ss -ltnp "( sport = :$PORT )" 2>/dev/null
  if health_ok "$PORT"; then
    echo "Sağlık: OK"
    python3 -c "import urllib.request;print(urllib.request.urlopen('http://127.0.0.1:$PORT/api/v1/health',timeout=3).read().decode())"
  else
    echo "Sağlık: YANIT YOK (http://127.0.0.1:$PORT/api/v1/health)"
  fi

  section "Veritabanı"
  DB="$(db_path_from_env)"
  echo "Yol: ${DB:-bilinmiyor}"
  if [ -n "$DB" ] && [ -f "$DB" ]; then
    ls -l "$DB"
    python3 - "$DB" <<'PY'
import contextlib, sqlite3, sys
with contextlib.closing(sqlite3.connect(f"file:{sys.argv[1]}?mode=ro", uri=True)) as db:
    print("Bütünlük:", db.execute("PRAGMA quick_check").fetchone()[0])
    try:
        print("Migration:", db.execute("SELECT version_num FROM alembic_version").fetchone()[0])
    except sqlite3.Error as exc:
        print("Migration: okunamadı", exc)
    for table in ("users", "customers", "products", "quotes", "service_visits"):
        try:
            print(f"{table}: {db.execute(f'SELECT COUNT(*) FROM {table}').fetchone()[0]}")
        except sqlite3.Error:
            pass
PY
  fi

  section "Yedekler"
  for sub in daily weekly monthly manual pre_update; do
    last="$(ls -1t "$BACKUP_DIR/$sub" 2>/dev/null | head -n 1)"
    echo "$sub: ${last:-yok} ($(ls -1 "$BACKUP_DIR/$sub" 2>/dev/null | wc -l) dosya)"
  done

  section "Disk"
  df -h "$DATA_DIR" "$OPT_DIR" 2>/dev/null
  du -sh "$DATA_DIR" "$OPT_DIR" 2>/dev/null

  section "Son 60 kayıt satırı (teklifpro.service)"
  journalctl -u teklifpro.service -n 60 --no-pager 2>/dev/null \
    | sed -E 's/(Bearer )[A-Za-z0-9:._-]+/\1***/g; s/(SECRET_KEY=)[^ ]+/\1***/g'

  section "Son yedek çalışması"
  journalctl -u teklifpro-backup.service -n 15 --no-pager 2>/dev/null
} 2>&1 | tee "$OUT"

echo
echo "Rapor kaydedildi: $OUT  (bu dosyayı gönderebilirsiniz; sır içermez)"

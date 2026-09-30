# Teklif Pro sunucu betiklerinin ortak parçası. Kaynaklanır, doğrudan çalıştırılmaz.
# Yalnız Teklif Pro'ya ait yollara dokunur; başka servis/port/paket değiştirilmez.

APP_NAME="teklifpro"
SERVICE_USER="teklifpro"
OPT_DIR="/opt/teklifpro"
RELEASES_DIR="$OPT_DIR/releases"
CURRENT_LINK="$OPT_DIR/current"
ETC_DIR="/etc/teklifpro"
ENV_FILE="$ETC_DIR/teklifpro.env"
DATA_DIR="/var/lib/teklifpro"
BACKUP_DIR="$DATA_DIR/backups"
LOG_DIR="/var/log/teklifpro"
UNIT_DIR="/etc/systemd/system"
UNITS=("teklifpro.service" "teklifpro-backup.service" "teklifpro-backup.timer")
KEEP_RELEASES=3

log()  { printf '[teklifpro] %s\n' "$*"; }
warn() { printf '[teklifpro] UYARI: %s\n' "$*" >&2; }
die()  { printf '[teklifpro] HATA: %s\n' "$*" >&2; exit 1; }

require_root() {
  [ "$(id -u)" -eq 0 ] || die "Bu betik root yetkisi ister: sudo $0 $*"
}

# KEY=VALUE dosyasından tek değer okur (dosya kabukta ÇALIŞTIRILMAZ).
env_value() {
  local file="$1" key="$2"
  [ -f "$file" ] || return 0
  grep -E "^[[:space:]]*${key}=" "$file" | tail -n 1 | sed -E "s/^[[:space:]]*${key}=//; s/^['\"]//; s/['\"]$//"
}

service_port() { local p; p="$(env_value "$ENV_FILE" TEKLIFPRO_PORT)"; echo "${p:-8055}"; }

port_in_use() {
  ss -ltnH "( sport = :$1 )" 2>/dev/null | grep -q .
}

# Servisle aynı kullanıcı, aynı ortam dosyası ve aynı sürüm klasöründe çalıştırır.
# runuser (util-linux) + run_with_env.py: D-Bus gerekmez, ortam dosyası kabukta
# çalıştırılmaz; ortam temiz başlar. TTY varsa korunur (şifre istemi için).
run_as_service() {
  local release="$1"; shift
  runuser -u "$SERVICE_USER" -- /usr/bin/python3 "$release/lib/run_with_env.py" \
    "$ENV_FILE" "$release/backend" -- "$release/venv/bin/python" "$@"
}

health_ok() {
  local port="${1:-$(service_port)}"
  python3 - "$port" <<'PY' >/dev/null 2>&1
import json, sys, urllib.request
with urllib.request.urlopen(f"http://127.0.0.1:{sys.argv[1]}/api/v1/health", timeout=3) as r:
    sys.exit(0 if r.status == 200 and json.load(r).get("status") == "ok" else 1)
PY
}

wait_health() {
  local port="${1:-$(service_port)}" i
  for i in $(seq 1 30); do
    health_ok "$port" && return 0
    sleep 1
  done
  return 1
}

# Çalışan sürümün DB'sinin tutarlı kopyası (SQLite online backup API).
snapshot_db() {
  local db="$1" dest="$2"
  python3 - "$db" "$dest" <<'PY'
import contextlib, sqlite3, sys
src, dst = sys.argv[1], sys.argv[2]
with contextlib.closing(sqlite3.connect(f"file:{src}?mode=ro", uri=True)) as s, \
     contextlib.closing(sqlite3.connect(dst)) as d:
    s.backup(d)
with contextlib.closing(sqlite3.connect(dst)) as d:
    r = d.execute("PRAGMA integrity_check").fetchone()[0]
    sys.exit(0 if r == "ok" else f"integrity: {r}")
PY
}

db_path_from_env() {
  local url; url="$(env_value "$ENV_FILE" DATABASE_URL)"
  case "$url" in
    sqlite*:////*) echo "/${url#*:////}" ;;
    *) echo "" ;;
  esac
}

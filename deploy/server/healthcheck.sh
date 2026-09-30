#!/usr/bin/env bash
# Teklif Pro — sağlık kontrolü (root gerekmez). Çıkış kodu 0 = sağlıklı.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/common.sh
. "$HERE/lib/common.sh"
PORT="${1:-$(service_port 2>/dev/null || echo 8055)}"
if health_ok "$PORT"; then
  echo "OK  http://127.0.0.1:$PORT/api/v1/health"
else
  echo "HATA  http://127.0.0.1:$PORT/api/v1/health yanıt vermiyor. Tanı: sudo ./diagnose.sh" >&2
  exit 1
fi

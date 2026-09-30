#!/usr/bin/env bash
# Teklif Pro — kaldırma.
#   sudo ./uninstall.sh                 # servisleri ve kodu kaldırır; VERİ ve AYAR KALIR
#   sudo ./uninstall.sh --purge-data    # + /var/lib/teklifpro, /etc/teklifpro, /var/log/teklifpro
#                                       #   ve teklifpro kullanıcısı (onay ister)
# Yalnız Teklif Pro'nun kendi birim dosyalarına ve klasörlerine dokunur.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/common.sh
. "$HERE/lib/common.sh"
require_root "$@"

systemctl disable --now teklifpro.service teklifpro-backup.timer 2>/dev/null || true
systemctl stop teklifpro-backup.service 2>/dev/null || true
for unit in "${UNITS[@]}"; do
  rm -f "$UNIT_DIR/$unit"
done
systemctl daemon-reload
rm -rf "$OPT_DIR"
log "Servisler ve kod kaldırıldı. Veri: $DATA_DIR  Ayar: $ETC_DIR  Kayıt: $LOG_DIR (duruyor)."

if [ "${1:-}" = "--purge-data" ]; then
  echo "DİKKAT: $DATA_DIR (veritabanı ve TÜM yedekler), $ETC_DIR ve $LOG_DIR kalıcı olarak silinecek."
  read -r -p "Onay için büyük harfle SIL yazın: " answer
  if [ "$answer" = "SIL" ]; then
    rm -rf "$DATA_DIR" "$ETC_DIR" "$LOG_DIR"
    id "$SERVICE_USER" >/dev/null 2>&1 && userdel "$SERVICE_USER"
    log "Veri, ayar, kayıt ve $SERVICE_USER kullanıcısı silindi."
  else
    log "Onay verilmedi; veri korunuyor."
  fi
fi

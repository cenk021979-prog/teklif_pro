#!/usr/bin/env bash
# Teklif Pro — elle yedek (zamanlayıcı her gün 03:15'te zaten alır).
#   sudo /opt/teklifpro/current/backup.sh          # günlük yedek (günde bir kez; bugünkü varsa atlar)
#   sudo /opt/teklifpro/current/backup.sh now      # hemen ek kopya (manual/, son 5)
#   sudo /opt/teklifpro/current/backup.sh list     # yedekleri listele
#   sudo /opt/teklifpro/current/backup.sh verify <dosya.db.gz>
#   sudo /opt/teklifpro/current/backup.sh restore <dosya.db.gz>
#       servisi durdurur, mevcut DB'nin güvenlik kopyasını alır (pre_restore/),
#       yedeği doğrulayıp geri yükler, servisi başlatır ve sağlığı kontrol eder.
# Politika: 7 günlük, 5 haftalık, 12 aylık (+ güncelleme öncesi kopyalar,
# pre_update/). Her kopya SQLite integrity_check'ten geçmeden sayılmaz.
# Silme yalnız /var/lib/teklifpro/backups içindeki, aracın kendi adlandırdığı
# dosyalarda yapılır. Sunucunun kendi snapshot/yedek sistemiyle çakışmaz;
# o sistem /var/lib/teklifpro klasörünü de kapsarsa yeterlidir.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/common.sh
. "$HERE/lib/common.sh"
require_root "$@"
RELEASE="$(readlink -f "$CURRENT_LINK")"
case "${1:-run}" in
  run)    run_as_service "$RELEASE" tools/backup.py run --no-external ;;
  now)    run_as_service "$RELEASE" tools/backup.py now ;;
  list)   run_as_service "$RELEASE" tools/backup.py list ;;
  verify) [ -n "${2:-}" ] || die "Kullanım: $0 verify <dosya>"; run_as_service "$RELEASE" tools/backup.py verify "$2" ;;
  restore)
    [ -n "${2:-}" ] && [ -e "$2" ] || die "Kullanım: $0 restore <dosya.db.gz | pre_update/*.db>"
    SRC="$(readlink -f "$2")"
    case "$SRC" in "$BACKUP_DIR"/*) ;; *) die "Yalnız $BACKUP_DIR altındaki yedekler geri yüklenebilir." ;; esac
    read -r -p "Canlı veritabanı $SRC ile değiştirilecek. Onay için EVET yazın: " answer
    [ "$answer" = "EVET" ] || die "Onay verilmedi; hiçbir şey değişmedi."
    systemctl stop teklifpro.service
    if run_as_service "$RELEASE" tools/backup.py restore "$SRC"; then
      log "Geri yükleme tamam."
    else
      warn "Geri yükleme başarısız; canlı veritabanı değişmedi."
    fi
    systemctl start teklifpro.service
    wait_health && log "Servis sağlıklı." || warn "Sağlık kontrolü geçmedi: sudo $CURRENT_LINK/diagnose.sh"
    ;;
  *) die "Kullanım: $0 [run|now|list|verify <dosya>|restore <dosya>]" ;;
esac

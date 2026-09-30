#!/usr/bin/env bash
# Teklif Pro — web istemcisini kurar / günceller.
#   sudo /opt/teklifpro/current/install_web.sh /yol/TeklifPro_Web_<sürüm>.zip
#
# Paket /opt/teklifpro/web/releases/<sürüm>/ altına açılır, ardından
# /opt/teklifpro/web/current bağlantısı tek adımda yeni sürüme çevrilir (nginx
# bu klasörü sunar; bkz. proxy/nginx.conf.example). Son 3 sürüm tutulur.
# API servisine, veritabanına ve nginx ayarına dokunmaz.
#
# Geri dönüş: sudo ln -sfn /opt/teklifpro/web/releases/<eski> /opt/teklifpro/web/current
set -euo pipefail
ZIP="${1:-}"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/common.sh
. "$HERE/lib/common.sh"
require_root "$@"
[ -n "$ZIP" ] && [ -f "$ZIP" ] || die "Kullanım: sudo $0 TeklifPro_Web_<sürüm>.zip"

WEB_DIR="$OPT_DIR/web"
WEB_RELEASES="$WEB_DIR/releases"
WEB_CURRENT="$WEB_DIR/current"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
python3 -m zipfile -e "$ZIP" "$WORK" || die "Paket açılamadı: $ZIP"
PKG="$WORK/TeklifPro_Web"
for f in index.html flutter_bootstrap.js main.dart.js WEB_VERSION; do
  [ -f "$PKG/$f" ] || die "Paket eksik: TeklifPro_Web/$f"
done
VERSION="$(head -n 1 "$PKG/WEB_VERSION")"
[ -n "$VERSION" ] || die "WEB_VERSION boş."
case "$VERSION" in */*|*..*) die "Geçersiz sürüm adı: $VERSION" ;; esac

DEST="$WEB_RELEASES/$VERSION"
[ -e "$DEST" ] && DEST="$DEST.$(date +%Y%m%d%H%M%S)"
install -d -m 0755 -o root -g root "$WEB_DIR" "$WEB_RELEASES"
cp -r "$PKG" "$DEST"
chown -R root:root "$DEST"
find "$DEST" -type d -exec chmod 0755 {} +
find "$DEST" -type f -exec chmod 0644 {} +

OLD=""
[ -L "$WEB_CURRENT" ] && OLD="$(readlink -f "$WEB_CURRENT")"
ln -sfn "$DEST" "$WEB_CURRENT.new"
mv -Tf "$WEB_CURRENT.new" "$WEB_CURRENT"
log "Web istemcisi: $VERSION → $WEB_CURRENT"
[ -n "$OLD" ] && log "Önceki sürüm: $OLD (geri dönüş: sudo ln -sfn $OLD $WEB_CURRENT)"

# ---------------------------------------------------------------- eski sürümler (son 3)
mapfile -t OLDS < <(ls -1dt "$WEB_RELEASES"/*/ 2>/dev/null | sed 's:/$::' | tail -n +4)
for dir in "${OLDS[@]}"; do
  [ "$(readlink -f "$dir")" = "$(readlink -f "$WEB_CURRENT")" ] && continue
  [ -f "$dir/WEB_VERSION" ] || continue   # yalnız Teklif Pro web sürümleri
  rm -rf "$dir"
  log "Eski web sürümü kaldırıldı: $dir"
done

if ! nginx -T 2>/dev/null | grep -q "root $WEB_CURRENT"; then
  warn "nginx bu klasörü henüz sunmuyor. Site dosyasına ekleyin: $CURRENT_LINK/proxy/nginx.conf.example ('Web istemcisi' bölümü)."
fi

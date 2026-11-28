#!/bin/bash
set -euo pipefail
umask 077

BASE="${INFRA_BACKUP_BASE:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
source "$BASE/config/backup.conf"

[[ -n "${OFFLINE_MIRROR_HOST:-}" && -n "${OFFLINE_MIRROR_DIR:-}" ]] || {
  echo "offline recovery mirror is not configured" >&2
  exit 1
}

LABEL="${1:-manually verified working state}"
case "$LABEL" in
  *$'\n'*|*$'\r'*|*"'"*) echo "label must be one line without apostrophes" >&2; exit 1 ;;
esac

ssh "$OFFLINE_MIRROR_HOST" "cd '$OFFLINE_MIRROR_DIR' && test -s openwrt-latest.tar.gz && test -s openwrt-sysupgrade-latest.tar.gz && tar -tzf openwrt-latest.tar.gz >/dev/null && tar -tzf openwrt-sysupgrade-latest.tar.gz >/dev/null && cp openwrt-latest.tar.gz openwrt-known-good.tar.gz && cp openwrt-sysupgrade-latest.tar.gz openwrt-sysupgrade-known-good.tar.gz && { printf 'Promoted: '; date '+%Y-%m-%d %H:%M:%S %Z'; printf 'Label: %s\\n' '$LABEL'; printf 'Source: openwrt-latest.tar.gz\\n'; } > KNOWN-GOOD.txt && shasum -a 256 openwrt-latest.tar.gz openwrt-sysupgrade-latest.tar.gz openwrt-known-good.tar.gz openwrt-sysupgrade-known-good.tar.gz > SHA256SUMS && chmod 600 openwrt-latest.tar.gz openwrt-sysupgrade-latest.tar.gz openwrt-known-good.tar.gz openwrt-sysupgrade-known-good.tar.gz RECOVERY.md KNOWN-GOOD.txt SHA256SUMS"

echo "OpenWrt known-good recovery package promoted on $OFFLINE_MIRROR_HOST:$OFFLINE_MIRROR_DIR"

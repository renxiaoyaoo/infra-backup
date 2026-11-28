#!/bin/bash
set -euo pipefail
umask 077

BASE="${INFRA_BACKUP_BASE:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
CONF="$BASE/config/backup.conf"
source "$CONF"

TS="$(date +%F-%H%M%S)"
LOG="$LOG_DIR/openwrt-backup-$TS.log"

mkdir -p "$OPENWRT_LOCAL_DIR" "$LOG_DIR"
chmod 700 "$LOCAL_BACKUP_DIR" "$OPENWRT_LOCAL_DIR" "$LOG_DIR" 2>/dev/null || true

{
  echo "===== OpenWrt backup start: $TS ====="

  echo "--- ensure remote backup helper ---"
  if ! ssh -F /dev/null "$OPENWRT_HOST" "test -x '$OPENWRT_REMOTE_DIR/backup-openwrt.sh'"; then
    "$BASE/scripts/openwrt/upload-openwrt.sh"
  fi

  echo "--- run remote backup script ---"
  REMOTE_RESULT="$(ssh -F /dev/null "$OPENWRT_HOST" "$OPENWRT_REMOTE_DIR/backup-openwrt.sh")"
  printf '%s\n' "$REMOTE_RESULT"
  REMOTE_FILE="$(printf '%s\n' "$REMOTE_RESULT" | sed -n 's/^BACKUP_FILE=//p' | tail -1)"
  [[ "$REMOTE_FILE" == /tmp/openwrt-infra-backup-*.tar.gz ]] || { echo "invalid remote backup path" >&2; exit 1; }
  LOCAL_FILE="$OPENWRT_LOCAL_DIR/openwrt-infra-backup-openwrt-$TS.tar.gz"
  scp -O -F /dev/null "$OPENWRT_HOST:$REMOTE_FILE" "$LOCAL_FILE"
  chmod 600 "$LOCAL_FILE"
  ssh -F /dev/null "$OPENWRT_HOST" "rm -f '$REMOTE_FILE'"

  echo "--- local result ---"
  find "$OPENWRT_LOCAL_DIR" -maxdepth 1 -type f -name "openwrt-infra-backup-*.tar.gz" 2>/dev/null | sort | tail -5
  ls -lh "$OPENWRT_LOCAL_DIR" | tail -20

  LATEST_OPENWRT="$(find "$OPENWRT_LOCAL_DIR" -maxdepth 1 -type f -name 'openwrt-infra-backup-*.tar.gz' 2>/dev/null | sort | tail -1)"
  if [[ -n "${OFFLINE_MIRROR_HOST:-}" && -n "${OFFLINE_MIRROR_DIR:-}" && -n "$LATEST_OPENWRT" ]]; then
    echo "--- refresh optional offline recovery copy ---"
    if ssh "$OFFLINE_MIRROR_HOST" "mkdir -p '$OFFLINE_MIRROR_DIR' && chmod 700 '$OFFLINE_MIRROR_DIR'" &&
       scp "$LATEST_OPENWRT" "$OFFLINE_MIRROR_HOST:$OFFLINE_MIRROR_DIR/openwrt-latest.tar.gz"; then
      if [[ -n "${OFFLINE_RECOVERY_GUIDE:-}" && -f "$OFFLINE_RECOVERY_GUIDE" ]]; then
        scp "$OFFLINE_RECOVERY_GUIDE" "$OFFLINE_MIRROR_HOST:$OFFLINE_MIRROR_DIR/RECOVERY.md"
      fi
      ssh "$OFFLINE_MIRROR_HOST" "cd '$OFFLINE_MIRROR_DIR' && inner=\$(tar -tzf openwrt-latest.tar.gz | sed -n '/^\.\/sysupgrade-.*\.tar\.gz$/p' | head -1) && test -n \"\$inner\" && tar -xzf openwrt-latest.tar.gz \"\$inner\" && mv \"\$inner\" openwrt-sysupgrade-latest.tar.gz && chmod 600 openwrt-latest.tar.gz openwrt-sysupgrade-latest.tar.gz RECOVERY.md 2>/dev/null || true; set -- openwrt-latest.tar.gz openwrt-sysupgrade-latest.tar.gz; test ! -f openwrt-known-good.tar.gz || set -- \"\$@\" openwrt-known-good.tar.gz; test ! -f openwrt-sysupgrade-known-good.tar.gz || set -- \"\$@\" openwrt-sysupgrade-known-good.tar.gz; shasum -a 256 \"\$@\" > SHA256SUMS; chmod 600 SHA256SUMS KNOWN-GOOD.txt 2>/dev/null || true"
      echo "offline recovery copy refreshed"
    else
      echo "offline recovery copy unavailable; primary backup remains valid"
    fi
  fi

  echo "OpenWrt backup OK"
} >> "$LOG" 2>&1

echo "$LOG"

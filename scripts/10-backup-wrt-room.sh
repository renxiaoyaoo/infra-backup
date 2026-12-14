#!/bin/bash
set -euo pipefail
umask 077

BASE="${INFRA_BACKUP_BASE:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
CONF="$BASE/config/backup.conf"
source "$CONF"

TS="$(date +%F-%H%M%S)"
LOG="$LOG_DIR/wrt-room-backup-$TS.log"

mkdir -p "$WRT_ROOM_LOCAL_DIR" "$LOG_DIR"
chmod 700 "$LOCAL_BACKUP_DIR" "$WRT_ROOM_LOCAL_DIR" "$LOG_DIR" 2>/dev/null || true

{
  echo "===== WRT Room backup start: $TS ====="

  echo "--- ensure remote backup helper ---"
  if ! ssh -F /dev/null "$WRT_ROOM_HOST" "test -x '$WRT_ROOM_REMOTE_DIR/backup-openwrt.sh'"; then
    ssh -F /dev/null "$WRT_ROOM_HOST" "mkdir -p '$WRT_ROOM_REMOTE_DIR' '$WRT_ROOM_REMOTE_DIR/logs'"
    scp -O -F /dev/null "$BASE/scripts/openwrt/backup-openwrt.sh" "$WRT_ROOM_HOST:$WRT_ROOM_REMOTE_DIR/"
    ssh -F /dev/null "$WRT_ROOM_HOST" "chmod 700 '$WRT_ROOM_REMOTE_DIR/backup-openwrt.sh'"
  fi

  echo "--- run remote backup script ---"
  REMOTE_RESULT="$(ssh -F /dev/null "$WRT_ROOM_HOST" "$WRT_ROOM_REMOTE_DIR/backup-openwrt.sh")"
  printf '%s\n' "$REMOTE_RESULT"
  REMOTE_FILE="$(printf '%s\n' "$REMOTE_RESULT" | sed -n 's/^BACKUP_FILE=//p' | tail -1)"
  [[ "$REMOTE_FILE" == /tmp/openwrt-infra-backup-*.tar.gz ]] || { echo "invalid remote backup path" >&2; exit 1; }
  LOCAL_FILE="$WRT_ROOM_LOCAL_DIR/wrt-room-infra-backup-$TS.tar.gz"
  scp -O -F /dev/null "$WRT_ROOM_HOST:$REMOTE_FILE" "$LOCAL_FILE"
  chmod 600 "$LOCAL_FILE"
  ssh -F /dev/null "$WRT_ROOM_HOST" "rm -f '$REMOTE_FILE'"

  echo "--- local result ---"
  ls -lh "$LOCAL_FILE"

  echo "WRT Room backup OK"
} >> "$LOG" 2>&1

echo "$LOG"

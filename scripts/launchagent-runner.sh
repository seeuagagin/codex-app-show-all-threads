#!/usr/bin/env bash
set -euo pipefail

LOG_DIR="${HOME}/.codex/log"
LOG_FILE="$LOG_DIR/codex-app-show-all-threads.launchagent.log"
LOCK_DIR="/tmp/codex-app-show-all-threads.launchagent.lock"
SCRIPT="${HOME}/.codex/skills/codex-app-show-all-threads/scripts/patch-codex-app-show-all-threads.sh"

mkdir -p "$LOG_DIR"

{
  echo "===== $(date -u +%Y-%m-%dT%H:%M:%SZ) ====="
  if [ ! -x "$SCRIPT" ]; then
    echo "patch script not executable: $SCRIPT"
    exit 1
  fi
  if ! mkdir "$LOCK_DIR" 2>/dev/null; then
    echo "another patch run is active; skipping"
    exit 0
  fi
  trap 'rmdir "$LOCK_DIR" 2>/dev/null || true' EXIT
  "$SCRIPT" --apply --restart
} >>"$LOG_FILE" 2>&1

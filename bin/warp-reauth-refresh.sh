#!/usr/bin/env bash
set -u

APP_WARP_CLI="/Applications/Cloudflare WARP.app/Contents/Resources/warp-cli"
WARP_CLI="${WARP_CLI:-/usr/local/bin/warp-cli}"
MIN_INTERVAL_SECONDS="${WARP_REAUTH_MIN_INTERVAL_SECONDS:-21600}"
STATE_DIR="${WARP_REAUTH_STATE_DIR:-$HOME/Library/Application Support/warp-reauth}"
STATE_FILE="$STATE_DIR/last-run-epoch"
LOG_FILE="${WARP_REAUTH_LOG:-$HOME/Library/Logs/warp-reauth.log}"
LOCK_DIR="${TMPDIR:-/tmp}/warp-reauth-refresh.lock"
STALE_LOCK_SECONDS="${WARP_REAUTH_STALE_LOCK_SECONDS:-900}"

force=false
dry_run=false

usage() {
  cat <<'EOF'
Usage: warp-reauth-refresh.sh [--force] [--dry-run]

Refreshes the Cloudflare One/WARP Access identity by invoking:
  warp-cli debug access-reauth

Environment:
  WARP_CLI                         Path to warp-cli.
  WARP_REAUTH_MIN_INTERVAL_SECONDS Minimum seconds between attempts.
  WARP_REAUTH_STATE_DIR            State directory.
  WARP_REAUTH_LOG                  Log file path.
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --force)
      force=true
      ;;
    --dry-run)
      dry_run=true
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "unknown argument: $1" >&2
      usage >&2
      exit 64
      ;;
  esac
  shift
done

mkdir -p "$STATE_DIR" "$(dirname "$LOG_FILE")"

log() {
  printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S%z')" "$*" >> "$LOG_FILE"
}

one_line_redacted() {
  printf '%s' "$1" \
    | sed -E 's#https://[^[:space:]]+\.cloudflareaccess\.com/cdn-cgi/access/refresh-identity#https://<team-name>.cloudflareaccess.com/cdn-cgi/access/refresh-identity#g' \
    | tr '\n' ' '
}

now_epoch="$(date +%s)"

if ! mkdir "$LOCK_DIR" 2>/dev/null; then
  lock_mtime="$(stat -f %m "$LOCK_DIR" 2>/dev/null || printf '0')"
  lock_age=$((now_epoch - lock_mtime))
  if [ "$lock_age" -gt "$STALE_LOCK_SECONDS" ]; then
    rmdir "$LOCK_DIR" 2>/dev/null || true
  fi

  if ! mkdir "$LOCK_DIR" 2>/dev/null; then
    log "skip: another refresh process is running"
    exit 0
  fi
fi
trap 'rmdir "$LOCK_DIR"' EXIT

if [ ! -x "$WARP_CLI" ] && [ -x "$APP_WARP_CLI" ]; then
  WARP_CLI="$APP_WARP_CLI"
fi

if [ ! -x "$WARP_CLI" ]; then
  log "error: warp-cli not found"
  exit 127
fi

last_epoch=0
if [ -f "$STATE_FILE" ]; then
  read -r last_epoch < "$STATE_FILE" || last_epoch=0
  case "$last_epoch" in
    ''|*[!0-9]*)
      last_epoch=0
      ;;
  esac
fi

elapsed=$((now_epoch - last_epoch))
if [ "$force" != "true" ] && [ "$elapsed" -lt "$MIN_INTERVAL_SECONDS" ]; then
  log "skip: last refresh was ${elapsed}s ago; minimum is ${MIN_INTERVAL_SECONDS}s"
  exit 0
fi

status_output="$("$WARP_CLI" --json status 2>&1)"
status_code=$?
log "warp status exit=${status_code}: $(one_line_redacted "$status_output")"

if [ "$dry_run" = "true" ]; then
  log "dry-run: would run access reauth"
  exit 0
fi

reauth_output="$("$WARP_CLI" debug access-reauth 2>&1)"
reauth_code=$?
log "reauth exit=${reauth_code}: $(one_line_redacted "$reauth_output")"

if [ "$reauth_code" -eq 0 ]; then
  printf '%s\n' "$now_epoch" > "$STATE_FILE"
fi

exit "$reauth_code"

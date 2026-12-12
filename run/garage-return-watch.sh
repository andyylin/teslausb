#!/bin/bash
# While archiveloop is waiting for the garage network, detect park, force the
# saved Wi-Fi back, and poke the car so it does not sleep before the copy starts.
# A running copy is left alone while the archive stays reachable (archiveloop stops it if not). After the copy, this does not keep poking.

set -u

LOG=/mutable/archiveloop.log
HOLD_PID=/tmp/garage_watch_hold_pid
HOLD_SINCE=/tmp/garage_watch_hold_since
MAX_HOLD_WITHOUT_WIFI=600
POLL=15

log() {
  echo "$(date): garage-watch: $*" >> "$LOG"
}

export -f log

load_env() {
  local pid line
  pid=""
  for pid in $(pgrep -f '/root/bin/archiveloop' || true); do
    if tr '\0' '\n' < "/proc/${pid}/environ" 2>/dev/null | grep -q '^SSID='; then
      break
    fi
    pid=""
  done
  if [ -z "$pid" ]; then
    return 1
  fi
  while IFS= read -r line; do
    case "$line" in
      SSID=*)
        export SSID="${line#SSID=}"
        ;;
      ARCHIVE_SERVER=*)
        export ARCHIVE_SERVER="${line#ARCHIVE_SERVER=}"
        ;;
      TESLA_BLE_VIN=*)
        export TESLA_BLE_VIN="${line#TESLA_BLE_VIN=}"
        ;;
      SENTRY_CASE=*)
        export SENTRY_CASE="${line#SENTRY_CASE=}"
        ;;
      TESSIE_API_TOKEN=*)
        export TESSIE_API_TOKEN="${line#TESSIE_API_TOKEN=}"
        ;;
      TESSIE_VIN=*)
        export TESSIE_VIN="${line#TESSIE_VIN=}"
        ;;
      TESLAFI_API_TOKEN=*)
        export TESLAFI_API_TOKEN="${line#TESLAFI_API_TOKEN=}"
        ;;
      KEEP_AWAKE_WEBHOOK_URL=*)
        export KEEP_AWAKE_WEBHOOK_URL="${line#KEEP_AWAKE_WEBHOOK_URL=}"
        ;;
    esac
  done < <(tr '\0' '\n' < "/proc/${pid}/environ")
  [ -n "${SSID:-}" ] && [ -n "${ARCHIVE_SERVER:-}" ]
}

on_saved_wifi() {
  local current
  current=$(iwgetid -r 2>/dev/null || true)
  [ -n "${SSID:-}" ] && [ "$current" = "$SSID" ]
}

archive_ping_ok() {
  /root/bin/archive-is-reachable.sh "$ARCHIVE_SERVER" >/dev/null 2>&1
}

archiving() {
  pgrep -x rclone >/dev/null 2>&1
}

last_mark() {
  tr -d '\0' < "$LOG" | grep -E 'Waiting for archive to be reachable|Waiting for archive to be unreachable|Archiving\.\.\.|Finished archiving|Starting archiveloop' | tail -1
}

waiting_reachable() {
  last_mark | grep -q 'Waiting for archive to be reachable'
}

waiting_unreachable() {
  last_mark | grep -q 'Waiting for archive to be unreachable'
}

shift_is_park() {
  local out
  out=$(timeout 18 /root/bin/tesla-control -ble -key-file /root/.ble/key_private.pem -command-timeout 8s state drive 2>/dev/null || true)
  printf '%s' "$out" | python3 -c '
import json,sys
raw=sys.stdin.read().strip()
start=raw.find("{")
if start < 0:
    sys.exit(1)
try:
    data=json.loads(raw[start:])
except Exception:
    sys.exit(1)
shift=data.get("driveState",{}).get("shiftState",{})
sys.exit(0 if "P" in shift else 1)
'
}

our_hold_running() {
  [ -f "$HOLD_PID" ] && kill -0 "$(cat "$HOLD_PID")" 2>/dev/null
}

start_hold() {
  if our_hold_running; then
    return 0
  fi
  if [ -f /tmp/keep_awake_task_pid ] && kill -0 "$(cat /tmp/keep_awake_task_pid)" 2>/dev/null; then
    return 0
  fi
  log "Parked and not on the saved Wi-Fi. Starting keep-awake until the network is back."
  /root/bin/awake_start || true
  if [ -f /tmp/keep_awake_task_pid ]; then
    cat /tmp/keep_awake_task_pid > "$HOLD_PID"
    date +%s > "$HOLD_SINCE"
  fi
}

stop_our_hold() {
  if ! our_hold_running; then
    rm -f "$HOLD_PID" "$HOLD_SINCE"
    return 0
  fi
  local ours main
  ours=$(cat "$HOLD_PID")
  main=""
  if [ -f /tmp/keep_awake_task_pid ]; then
    main=$(cat /tmp/keep_awake_task_pid)
  fi
  # The archive loop owns the pid file once a copy starts. Kill only our extra poke.
  if [ "$ours" != "$main" ]; then
    kill "$ours" 2>/dev/null || true
  fi
  rm -f "$HOLD_PID" "$HOLD_SINCE"
}

force_wifi() {
  if on_saved_wifi; then
    return 0
  fi
  wpa_cli -i wlan0 reconnect >/dev/null 2>&1 || true
  wpa_cli -i wlan0 reassociate >/dev/null 2>&1 || true
}

reload_wifi() {
  if archiving || on_saved_wifi; then
    return 0
  fi
  log "Saved Wi-Fi still down. Reloading the Wi-Fi chip."
  modprobe -r brcmfmac cfg80211 brcmutil >/dev/null 2>&1 || true
  modprobe brcmfmac >/dev/null 2>&1 || true
  sleep 3
  wpa_cli -i wlan0 reconfigure >/dev/null 2>&1 || true
  wpa_cli -i wlan0 reconnect >/dev/null 2>&1 || true
}

released=0
down_since=0
log "Watching for park or the saved Wi-Fi."

while true; do
  if ! load_env; then
    sleep "$POLL"
    continue
  fi

  if archiving; then
    stop_our_hold
    released=0
    down_since=0
    sleep "$POLL"
    continue
  fi

  if waiting_unreachable; then
    stop_our_hold
    released=0
    sleep "$POLL"
    continue
  fi

  if ! waiting_reachable; then
    sleep "$POLL"
    continue
  fi

  if ! on_saved_wifi; then
    if [ "$down_since" -eq 0 ]; then
      down_since=$(date +%s)
    fi
    if shift_is_park; then
      start_hold
      force_wifi
      now=$(date +%s)
      held=0
      if [ -f "$HOLD_SINCE" ]; then
        held=$((now - $(cat "$HOLD_SINCE")))
      fi
      if [ "$held" -ge "$MAX_HOLD_WITHOUT_WIFI" ]; then
        log "Saved Wi-Fi did not return. Releasing the car."
        stop_our_hold
      fi
      if [ $((now - down_since)) -ge 180 ]; then
        reload_wifi
        down_since=$(date +%s)
      fi
    else
      stop_our_hold
    fi
    sleep "$POLL"
    continue
  fi

  down_since=0
  if [ "$released" -eq 0 ] && archive_ping_ok && waiting_reachable; then
    log "Saved Wi-Fi is up. Releasing the wait so the sync can start."
    touch /tmp/archive_is_reachable
    released=1
  fi
  sleep "$POLL"
done
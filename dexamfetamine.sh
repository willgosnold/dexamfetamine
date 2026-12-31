#!/bin/bash
# dexamfetamine: decides when this Mac may sleep. Runs as root from launchd.
# The menu bar app edits settings.conf; this re-reads it every few seconds.
# The screen still turns off and locks as usual: only system sleep is affected.
PATH=/usr/bin:/bin:/usr/sbin:/sbin

DIR="/Library/Application Support/dexamfetamine"
SETTINGS_FILE="$DIR/settings.conf"
WEBHOOK_FILE="$DIR/slack-webhook"
STATUS_FILE="$DIR/status"
POLL=5          # seconds between checks
FLOOR_PCT=5     # below this, sleep is always allowed on battery

# Settings. Switches are 0 or 1.
default_settings() {
  enabled=1       # everything
  ac_awake=1      # stay awake when plugged in
  open_awake=1    # stay awake unplugged with the lid open
  lid_awake=1     # stay awake unplugged with the lid closed, for lid_minutes
  lid_minutes=10
  warn=1          # Slack message at or below warn_pct
  warn_pct=20
  low_sleep=1     # allow sleep below sleep_pct
  sleep_pct=15
}
default_settings

# Prints a setting's lowest and highest value. Fails if there's no such setting.
setting_range() {
  case "$1" in
    enabled|ac_awake|open_awake|lid_awake|warn|low_sleep) echo "0 1" ;;
    lid_minutes) echo "1 1440" ;;
    warn_pct|sleep_pct) echo "5 95" ;;
    *) return 1 ;;
  esac
}

in_range() { [[ "$1" =~ ^(0|[1-9][0-9]{0,3})$ ]] && [ "$1" -ge "$2" ] && [ "$1" -le "$3" ]; }

closed_since="" # when the Mac became both unplugged and closed
warned=0        # already notified during this discharge
next_try=0      # earliest time to retry a failed notification
last_lid=""
last_want=""
last_status=""
status_at=0
bad_reads=0

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*"; }
now() { date +%s; }

# The settings file is user-writable and this runs as root, so it is parsed,
# never executed. Anything unknown or out of range is ignored.
load_settings() {
  local key value range
  [ -r "$SETTINGS_FILE" ] || return 0
  while IFS='=' read -r key value; do
    range=$(setting_range "$key") || continue
    # shellcheck disable=SC2086
    if in_range "$value" $range; then printf -v "$key" '%s' "$value"; fi
  done < "$SETTINGS_FILE"
}

# Sets: power (ac|battery), pct, lid (open|closed), display (on|off).
# Fails if anything is unreadable.
read_state() {
  local batt clam
  batt=$(pmset -g batt) || return 1
  case "$batt" in
    *"'AC Power'"*) power=ac ;;
    *"'Battery Power'"*) power=battery ;;
    *) return 1 ;;
  esac
  pct=$(echo "$batt" | grep -oE '[0-9]+%' | head -1 | tr -d '%')
  [ -n "$pct" ] || return 1
  clam=$(ioreg -r -k AppleClamshellState | grep '"AppleClamshellState"' | head -1)
  case "$clam" in
    *Yes*) lid=closed ;;
    *No*) lid=open ;;
    *) return 1 ;;
  esac
  if pmset -g assertions | grep -q 'Prevent sleep while display is on'; then
    display=on
  else
    display=off
  fi
}

sleep_disabled() { pmset -g | grep -qE 'SleepDisabled[[:space:]]+1'; }
set_sleep_disabled() { pmset -a disablesleep "$1"; }
sleep_now() { pmset sleepnow; }
lock_screen() { pmset displaysleepnow; }

has_external_display() {
  local info total internal
  info=$(system_profiler SPDisplaysDataType 2>/dev/null)
  total=$(echo "$info" | grep -c 'Online: Yes')
  internal=$(echo "$info" | grep -c 'Connection Type: Internal')
  [ "$total" -gt "$internal" ]
}

valid_webhook() { [[ "$1" =~ ^https://hooks\.slack\.com/[A-Za-z0-9/_-]+$ ]]; }

# Sends $1 to the saved webhook. Fails if it can't.
send_slack() {
  local url
  url=$(head -c 500 "$WEBHOOK_FILE" 2>/dev/null | tr -d '[:space:]')
  valid_webhook "$url" || return 1
  # The URL is a secret, so it goes in on stdin rather than the command line.
  printf 'url = "%s"\n' "$url" | curl -q -fsS --max-time 10 -K - \
    -H 'Content-Type: application/json' --data "{\"text\":\"$1\"}" >/dev/null
}

notify() {
  [ -s "$WEBHOOK_FILE" ] || { log "no Slack webhook set"; return 0; }
  send_slack "$1"
}

write_status() {
  local body="want=$want
reason=$reason
power=$power
battery=$pct
lid=$lid
closed_since=${closed_since:-0}"
  # Refreshed once a minute even if unchanged, so the app can tell this is alive.
  if [ "$body" != "$last_status" ] || [ $(($1 - status_at)) -ge 60 ]; then
    printf '%s\ntime=%s\n' "$body" "$1" > "$STATUS_FILE.new" &&
      chmod 644 "$STATUS_FILE.new" && mv -f "$STATUS_FILE.new" "$STATUS_FILE"
    last_status=$body
    status_at=$1
  fi
}

# Uses the state and the time in $1. Sets want (1 = stay awake) and reason.
decide() {
  if [ "$power" = battery ] && [ "$lid" = closed ]; then
    [ -n "$closed_since" ] || closed_since=$1
  else
    closed_since=""
  fi

  if [ "$enabled" = 0 ]; then want=0; reason=off
  elif [ "$power" = ac ]; then
    if [ "$ac_awake" = 1 ]; then want=1; reason=ac; else want=0; reason=ac_off; fi
  elif [ "$pct" -lt "$FLOOR_PCT" ]; then want=0; reason=low
  elif [ "$low_sleep" = 1 ] && [ "$pct" -lt "$sleep_pct" ]; then want=0; reason=low
  elif [ "$lid" = closed ]; then
    if [ "$lid_awake" = 0 ]; then want=0; reason=closed_off
    elif [ $(($1 - closed_since)) -ge $((lid_minutes * 60)) ]; then want=0; reason=closed_done
    else want=1; reason=closed
    fi
  elif [ "$open_awake" = 1 ]; then want=1; reason=open
  # Sleep must already be held off when the lid closes, or macOS sleeps before
  # the lid timer can start. The Mac is awake while its display is on anyway.
  elif [ "$lid_awake" = 1 ] && [ "$display" = on ]; then want=1; reason=in_use
  else want=0; reason=open_off
  fi
}

warn_if_low() {
  if [ "$power" = ac ]; then
    warned=0
    next_try=0
    return
  fi
  [ "$enabled" = 1 ] && [ "$warn" = 1 ] && [ "$pct" -le "$warn_pct" ] || return
  [ "$warned" = 0 ] && [ "$1" -ge "$next_try" ] || return
  local text="Mac battery is at $pct%."
  if [ "$low_sleep" = 1 ] && [ "$pct" -ge "$sleep_pct" ]; then text="$text It can go to sleep below $sleep_pct%."; fi
  if notify "$text Plug it in to keep T3 Code reachable."; then
    warned=1
    log "low battery notice handled at $pct%"
  else
    next_try=$(($1 + 60))
    log "Slack notification failed; retrying in a minute"
  fi
}

tick() {
  local t
  t=$(now)
  load_settings
  if ! read_state; then
    bad_reads=$((bad_reads + 1))
    if [ "$bad_reads" -eq 6 ]; then
      log "cannot read power state; allowing sleep"
      set_sleep_disabled 0
      last_want=""
    fi
    return
  fi
  bad_reads=0
  decide "$t"

  # Closing the lid must always lock. With an external display, leave normal
  # closed-lid desktop use alone.
  if [ "$lid" = closed ] && [ "$last_lid" = open ] && ! has_external_display; then
    lock_screen
  fi
  last_lid=$lid

  if [ "$want" = 1 ]; then
    sleep_disabled || set_sleep_disabled 1
  elif sleep_disabled; then
    set_sleep_disabled 0
  fi
  write_status "$t"
  warn_if_low "$t"
  if [ "$want" != "$last_want" ]; then
    log "want_awake=$want reason=$reason power=$power battery=$pct% lid=$lid"
    last_want=$want
    # macOS may not notice an already closed lid, so sleep explicitly, once.
    if [ "$want" = 0 ] && [ "$lid" = closed ] && ! has_external_display; then sleep_now; fi
  fi
}

main() {
  trap 'set_sleep_disabled 0; rm -f "$STATUS_FILE"; log "stopped; normal sleep restored"; exit 0' TERM INT
  log "started"
  while true; do
    tick
    sleep "$POLL" &
    wait $!
  done
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then main; fi

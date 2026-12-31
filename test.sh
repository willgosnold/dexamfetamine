#!/bin/bash
# Simulates power, lid, battery and settings changes. Touches no real settings.
cd "$(dirname "$0")" || exit 1
source ./dexamfetamine.sh
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
SETTINGS_FILE=$tmp/settings.conf; WEBHOOK_FILE=$tmp/webhook; STATUS_FILE=$tmp/status
T=1000; flag=0; sleeps=0; locks=0; notes=0; notify_ok=1; external=0; readable=1; fails=0
display=on
now() { echo "$T"; }
log() { :; }
read_state() { [ "$readable" = 1 ]; }
sleep_disabled() { [ "$flag" = 1 ]; }
set_sleep_disabled() { flag=$1; }
sleep_now() { sleeps=$((sleeps + 1)); }
lock_screen() { locks=$((locks + 1)); }
has_external_display() { [ "$external" = 1 ]; }
notify() { [ "$notify_ok" = 1 ] && notes=$((notes + 1)); }

step() { power=$1; lid=$2; pct=$3; T=$((T + $4)); tick; }
conf() { printf '%s\n' "$@" > "$SETTINGS_FILE"; }
check() {
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (got $2, want $3)"; fails=1; fi
}

echo "# defaults"
step ac open 80 5;            check "plugged in, open: awake" $flag 1
step ac closed 80 5;          check "plugged in, closed: awake" $flag 1
                              check "closing the lid locks" $locks 1
step ac closed 80 90000;      check "plugged in, closed for a day: awake" $flag 1
step battery closed 80 5;     check "unplugged while closed: awake" $flag 1
step battery closed 79 595;   check "closed 9m55s: awake" $flag 1
step battery closed 79 5;     check "closed 10m: may sleep" $flag 0
                              check "sleeps once" $sleeps 1
step battery closed 79 60;    check "does not force sleep again" $sleeps 1
step battery open 79 5;       check "reopened: awake" $flag 1
step battery open 60 7200;    check "open 2h on battery: awake" $flag 1
step battery closed 60 5
step battery closed 60 300;   check "10m starts when lid closes" $flag 1
step ac closed 60 5
step battery closed 60 5
step battery closed 60 500;   check "plugging in resets the timer" $flag 1
step battery open 21 5;       check "21%: no message" $notes 0
notify_ok=0
step battery open 20 5;       check "failed message not counted" $notes 0
notify_ok=1
step battery open 20 60;      check "message retried at 20%" $notes 1
step battery open 18 60;      check "only one message" $notes 1
step battery open 15 60;      check "15%: still awake" $flag 1
step battery open 14 60;      check "14%: may sleep" $flag 0
                              check "open lid is not forced to sleep" $sleeps 1
step ac open 14 5;            check "plugged in at 14%: awake" $flag 1
step battery open 19 5;       check "new discharge: new message" $notes 2
external=1; before=$locks
step ac closed 50 5;          check "external display: no forced lock" $locks $before
readable=0
for _ in 1 2 3 4 5; do step ac closed 50 5; done
                              check "brief read errors ignored" $flag 1
step ac closed 50 5;          check "lasting read errors allow sleep" $flag 0
readable=1; external=0
step ac closed 50 5;          check "recovers" $flag 1

echo "# settings"
step ac open 80 5
conf enabled=0;               step ac open 80 5;      check "switched off: may sleep" $flag 0
before=$locks;                step ac closed 80 5;    check "switched off: lid still locks" $locks $((before + 1))
step ac open 80 5
conf enabled=1 ac_awake=0;    step ac open 80 5;      check "plugged-in rule off" $flag 0
external=1; conf ac_awake=1;  step ac closed 80 5
before=$sleeps; conf ac_awake=0; step ac closed 80 5; check "external display: no forced sleep" $sleeps $before
external=0
conf ac_awake=1 lid_minutes=30
step battery open 80 5; step battery closed 80 5
step battery closed 80 1795;  check "custom 30m: awake at 29m55s" $flag 1
step battery closed 80 5;     check "custom 30m: may sleep at 30m" $flag 0
conf lid_awake=0; step battery open 80 5; step battery closed 80 5
                              check "lid rule off: may sleep" $flag 0
conf lid_awake=1 open_awake=0 lid_minutes=10
display=on;  step battery open 80 5;   check "open rule off, in use: lid timer ready" $flag 1
display=off; step battery closed 80 5; check "open rule off, then closed: awake" $flag 1
display=off; step battery open 80 5;   check "open rule off, screen off: may sleep" $flag 0
display=on; step ac open 80 5; before=$notes
conf open_awake=1 warn=0;     step battery open 18 5; check "message off" $notes $before
conf warn=1 warn_pct=40;      step battery open 39 5; check "custom message level" $notes $((before + 1))
conf sleep_pct=30;            step battery open 29 5; check "custom sleep level" $flag 0
conf low_sleep=0;             step battery open 10 5; check "sleep level off: awake at 10%" $flag 1
                              step battery open 4 5;  check "always may sleep under 5%" $flag 0
conf low_sleep=1 sleep_pct=15 'lid_minutes=$(touch '"$tmp"'/pwned)' lid_minutes=99999 lid_minutes=0 enabled=2 enabled=010 PATH=/tmp 'enabled=x'
step battery open 80 5;       check "bad values ignored" "$lid_minutes/$enabled" "10/1"
                              check "PATH untouched" "$PATH" /usr/bin:/bin:/usr/sbin:/sbin
                              check "nothing executed" "$([ -e "$tmp/pwned" ] && echo yes || echo no)" no
check "status written" "$(grep -c . "$STATUS_FILE")" 7
exit $fails

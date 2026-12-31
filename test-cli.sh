#!/bin/bash
# Tests the command line tool against temporary files. Touches no real settings.
cd "$(dirname "$0")" || exit 1
DEXAMFETAMINE_LIB=./dexamfetamine.sh
source ./dexamfetamine
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
SETTINGS_FILE=$tmp/settings.conf; WEBHOOK_FILE=$tmp/webhook; STATUS_FILE=$tmp/status
fails=0; T=5000; external=0
now() { echo "$T"; }
has_external_display() { [ "$external" = 1 ]; }
state() { # power lid battery reason closed_since
  power_now=$1; lid_now=$2; pct_now=$3
  printf 'want=1\nreason=%s\npower=%s\nbattery=%s\nlid=%s\nclosed_since=%s\ntime=%s\n' "$4" "$1" "$3" "$2" "$5" "$T" > "$STATUS_FILE"
}
read_state() { power=$power_now; lid=$lid_now; pct=$pct_now; display=on; }
run() { out=$(main "$@" 2>&1 </dev/null); code=$?; }
check() {
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (got $2, want $3)"; fails=1; fi
}
has() { case "$out" in *"$2"*) echo "ok   $1" ;; *) echo "FAIL $1 (got: $out)"; fails=1 ;; esac; }

state ac open 80 ac 0
run;                               check "no arguments shows help" $code 0; has "help lists settings" "lid-closed-minutes"
run set --help;                    has "help works after a command" "USAGE"
run get lid-closed-minutes;        check "default value" "$out" 10
run set lid-closed-minutes 60;     check "set works" "$code/$out" "0/lid-closed-minutes: 10 -> 60"
run get lid-closed-minutes;        check "value saved" "$out" 60
run set slack-alert-percent 30 low-battery-percent 10; check "sets several" $code 0
run get lid-closed-minutes;        check "other settings kept" "$out" 60
before=$(cat "$SETTINGS_FILE")
run set lid-open off lid-closed-minutes 0;  check "bad number refused" $code 2; has "says the range" "1 to 1440"
run set lid-closed-minutes 1h;     check "units refused" $code 2
run set lid-closed-minutes 010;    check "leading zero refused" $code 2
run set lid-open maybe;            check "bad switch refused" $code 2
run set lid-open;                  check "missing value refused" $code 2
run set nope on;                   check "unknown setting refused" $code 2; has "lists settings" "plugged-in"
check "failed commands change nothing" "$(cat "$SETTINGS_FILE")" "$before"
run set slack-alert-percent 8;     has "warns about a late alert" "asleep before"
run off;                           check "off with lid open" $code 0
run get enabled;                   check "off saved" "$out" off
run on;                            check "on" $code 0
run reset;                         check "reset" $code 0
run get slack-alert-percent;       check "reset restores defaults" "$out" 20

state battery closed 80 closed 4700
run off;                           check "off refused when lid closed" $code 1; has "explains why" "Nothing was changed"
run get enabled;                   check "refusal changes nothing" "$out" on
: > "$SETTINGS_FILE"; run off;       check "off refused with an empty settings file" $code 1
run set lid-closed-minutes 5;      check "shorter timer refused if already passed" $code 1
run set lid-closed-minutes 30;     check "longer timer allowed" $code 0
run set low-battery-percent 90;    check "raising low battery level refused" $code 1
external=1; run off;               check "allowed with external display" $code 0; run on; external=0
run off --force;                   check "--force allows it" $code 0
run on;                            check "back on" $code 0

run status;                        has "status explains" "timer running"; has "status shows countdown" "25:00"
main status --json | plutil -convert xml1 -o /dev/null - 2>/dev/null; check "status --json is valid" "${PIPESTATUS[1]}" 0
T=9000; run status;                has "notices a stopped service" "isn't running"
main status --json 2>/dev/null | plutil -convert xml1 -o /dev/null - 2>/dev/null; check "json valid when stopped" "${PIPESTATUS[1]}" 0
T=5000

run slack status;                  check "no webhook" "$out" "not set up"
run slack test;                    check "test without webhook fails" $code 1
run slack set https://hooks.slack.com/services/A/B/C; check "webhook on command line refused" $code 2
echo 'https://example.com/x' | main slack set >/dev/null 2>&1; check "wrong URL refused" "$?" 1
printf 'https://hooks.slack.com/services/A/B/C' | main slack set >/dev/null 2>&1; check "webhook saved from stdin" "$?" 0
run status;                        case "$out" in *hooks.slack*) echo "FAIL webhook leaked"; fails=1 ;; *) echo "ok   webhook not shown" ;; esac
run frobnicate;                    check "unknown command refused" $code 2
exit $fails

#!/bin/bash
# PC tests for Auto Seat 3.3.4's app helper (seat-action.sh) under real mksh with
# the head unit's toolbox-style tools. Written with Claude.
H=/home/claude/as340/source/package/scripts/seat-action.sh
ST=/data/nemesis/state/coldstart.heat; RUN=/dev/seat-comfort; F=/tmp/autoseat-fake
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "PASS  $1"; }
bad() { FAIL=$((FAIL+1)); echo "FAIL  $1"; [ -n "$2" ] && echo "  $2"; }
act() { env -i /system/bin/sh "$H" "$@" 2>&1; }
reset() { python3 -I /home/claude/scripts/clear_dir.py "$ST" "$RUN"; mkdir -p "$ST" "$RUN" "$F"; : > "$F/calls.log"; }
BASE="1 59 1 3 0 0 1 67 3 0 0"
STEPS="1 55 40 20 1 2 3 0 1 2 0 1 1 1 72 82 92 1 2 3 0 0 1"

echo "== Save"
reset; out=$(act save $BASE)
[ "$out" = COMMANDS_ACCEPTED ] && [ "$(cat $ST/threshold_f)" = 59 ] && [ ! -e $ST/heat_mode ] && ok "3.1.3-style save (11 values) still works, writes no step files" || bad "11-value save" "$out"
reset; out=$(act save $BASE $STEPS 0)
[ "$out" = COMMANDS_ACCEPTED ] && [ "$(cat $ST/pass_mode)" = 0 ] && ok "35-value save writes the passenger setting" || bad "35-value save" "$out"
reset; out=$(act save $BASE $STEPS 2)
[ "$out" != COMMANDS_ACCEPTED ] && [ ! -e $ST/pass_mode ] && ok "bad passenger setting refused, nothing written" || bad "pass_mode 2" "$out"
reset; out=$(act save $BASE $STEPS 1); act read | grep -q '^pass_mode=1$' && ok "read returns the passenger setting" || bad "read pass_mode" "$out"
reset; out=$(act save $BASE $STEPS)
[ "$out" = COMMANDS_ACCEPTED ] && [ "$(cat $ST/heat_mode)" = 1 ] && [ "$(cat $ST/heat_t2)" = 40 ] && [ "$(cat $ST/vent_pas3)" = 1 ] && [ "$(cat $ST/threshold_f)" = 59 ] && ok "full save (34 values) writes one-level and step settings" || bad "34-value save" "$out"
[ ! -s "$F/calls.log" ] && ok "saving sends no seat command" || bad "save sent commands"
[ ! -e "$RUN/manual.override" ] && ok "saving does not count as a manual seat command" || bad "save set manual override"

echo "== Read"
echo 47 > "$RUN/last.temp"; out=$(act read)
echo "$out" | grep -qx 'heat_t1=55' && echo "$out" | grep -qx 'vent_drv2=2' && echo "$out" | grep -qx 'last_temp_f=47' && echo "$out" | grep -qx CONFIG_READ && ok "read returns step settings and the last start's temperature" || bad "read" "$out"
[ "$(echo "$out" | grep -c '=')" = 37 ] && ok "read returns 37 values" || bad "read count $(echo "$out" | grep -c '=')"
reset; out=$(act read); echo "$out" | grep -qx 'heat_mode=' && echo "$out" | grep -qx 'last_temp_f=' && ok "read on a 3.1.3 install: step values blank (app uses defaults)" || bad "read blank" "$out"

echo "== Temperature unit (read from the service's saved file)"
u() { act read | grep '^car_unit='; }
reset; [ "$(u)" = "car_unit=" ] && ok "unit unknown: blank (app uses its setting)" || bad "unknown unit" "$(u)"
reset; echo 1 > $ST/car_unit; [ "$(u)" = "car_unit=1" ] && ok "C car: 1" || bad "C car" "$(u)"
echo 2 > $ST/car_unit; [ "$(u)" = "car_unit=2" ] && ok "F car: 2" || bad "F car" "$(u)"
grep -v '^ *#' /home/claude/as340/source/package/scripts/seat-action.sh | grep -q logcat && bad "helper still searches the log" || ok "loading settings does not search the car's log"
[ ! -s "$F/calls.log" ] && ok "reading the unit sends no command" || bad "unit read sent commands"
reset
echo "== Refused saves (nothing written)"
refuse() {   # name, args...
    n=$1; shift; reset; out=$(act save "$@")
    case "$out" in ERR*) [ ! -e "$ST/threshold_f" ] && ok "$n" || bad "$n: files written";; *) bad "$n" "$out";; esac
}
refuse "33 values" $BASE 1 55 40 20 1 2 3 0 1 2 0 1 1 1 72 82 92 1 2 3 0 0
refuse "heating steps not getting colder" $BASE 1 40 55 20 1 2 3 0 1 2 0 1 1 1 72 82 92 1 2 3 0 0 1
refuse "two heating steps the same" $BASE 1 40 40 20 1 2 3 0 1 2 0 1 1 1 72 82 92 1 2 3 0 0 1
refuse "ventilation steps not getting hotter" $BASE 1 55 40 20 1 2 3 0 1 2 0 1 1 1 82 72 92 1 2 3 0 0 1
refuse "vent step 1 not above heat step 1" $BASE 1 55 40 20 1 2 3 0 1 2 0 1 1 1 55 82 92 1 2 3 0 0 1
refuse "vent one-level 67 below heat step 70" 1 59 1 3 0 0 1 67 3 0 0 1 70 40 20 1 2 3 0 1 2 0 1 1 0 72 82 92 1 2 3 0 0 1
refuse "level 4" $BASE 1 55 40 20 4 2 3 0 1 2 0 1 1 1 72 82 92 1 2 3 0 0 1
refuse "wheel value 2" $BASE 1 55 40 20 1 2 3 0 1 2 0 1 2 1 72 82 92 1 2 3 0 0 1
refuse "heating step over 80F" $BASE 1 85 40 20 1 2 3 0 1 2 0 1 1 1 90 95 99 1 2 3 0 0 1
refuse "negative number" $BASE 1 55 40 -5 1 2 3 0 1 2 0 1 1 1 72 82 92 1 2 3 0 0 1
reset; out=$(act save 1 59 1 3 0 0 1 67 3 0 0 0 70 40 20 1 2 3 0 1 2 0 1 1 1 72 82 92 1 2 3 0 0 1)
[ "$out" = COMMANDS_ACCEPTED ] && ok "steps stored but heat in One level: overlap judged on the one-level threshold" || bad "one-level overlap" "$out"

echo "== Seat commands unchanged from 3.1.3"
reset; act heat 1 2 1 >/dev/null; [ "$(cat $F/calls.log)" = "call com.hkmc.vr 16 i32 1
call com.hkmc.micom.usm 213 i32 7
call com.hkmc.micom.usm 214 i32 6" ] && ok "heat 1 2 1" || bad "heat" "$(cat $F/calls.log)"
reset; act vent 3 0 >/dev/null; [ "$(cat $F/calls.log)" = "call com.hkmc.micom.usm 213 i32 5" ] && ok "vent 3 0" || bad "vent"
reset; act off >/dev/null; [ "$(cat $F/calls.log)" = "call com.hkmc.vr 16 i32 0
call com.hkmc.micom.usm 213 i32 2
call com.hkmc.micom.usm 214 i32 2" ] && ok "off" || bad "off"
[ -e "$RUN/manual.override" ] && ok "manual command marks this drive as manual" || bad "manual override"

echo "== Passenger choice marker"
for c in "heat 1 2 1" "vent 1 1" "off" "passenger 2" "passenger_heat 2"; do
    reset; act $c >/dev/null; [ -e "$RUN/manual.passenger" ] && ok "$c remembers the passenger choice" || bad "$c: no passenger marker"
done
for c in "driver 2" "driver_heat 2"; do
    reset; act $c >/dev/null; [ ! -e "$RUN/manual.passenger" ] && ok "$c leaves the passenger alone" || bad "$c: passenger marker set"
done
reset; act passenger_heat 0 >/dev/null; act driver_heat 2 >/dev/null; [ -e "$RUN/manual.passenger" ] && ok "driver button after passenger Off keeps the choice" || bad "marker lost"
echo "RESULT: $PASS passed, $FAIL failed"

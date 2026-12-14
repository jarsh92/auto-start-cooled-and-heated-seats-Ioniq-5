#!/bin/bash
# PC tests for Auto Seat 3.0's background service, run under real mksh with only
# the toolbox-equivalent tools the head unit has (no printf, tail, wc, awk).
# Event and temperature lines are copied from Josh's car logs of 2026-11-28.
# Written with Claude.
F=/tmp/autoseat-fake
SVC=/data/nemesis/apps/autoseat.heat/svc/auto-seat.sh
ST=/data/nemesis/state/coldstart.heat
RUN=/dev/seat-comfort
PASS=0; FAIL=0; PID=

stop_svc() {
    [ -n "$PID" ] && kill "$PID" 2>/dev/null
    sleep 0.5
    pkill -f "tail -n \+1 -f $F/events.txt" 2>/dev/null
    PID=
}
reboot() {   # a head-unit reboot clears /dev
    stop_svc
    mkdir -p "$RUN"; rmdir "$RUN"/actuation.lock 2>/dev/null; python3 -I /home/claude/scripts/clear_dir.py "$RUN"
}
fresh() {    # new test: rebooted head unit, empty logs, default settings
    reboot
    mkdir -p "$F"; : > "$F/events.txt"; : > "$F/main.txt"; : > "$F/calls.log"
    python3 -I /home/claude/scripts/clear_dir.py "$ST"
    echo 1 > "$ST/enabled"; echo 50 > "$ST/threshold_f"; echo 1 > "$ST/wheel"
    echo 2 > "$ST/seat_drv"; echo 3 > "$ST/seat_pass"; echo 1 > "$ST/cool_enabled"
    echo 75 > "$ST/cool_above_f"; echo 1 > "$ST/vent_drv"; echo 0 > "$ST/vent_pass"; echo 20 > "$ST/max_wait"
}
start_svc() { env -i /system/bin/sh "$SVC" >> "$F/svc.out" 2>&1 & PID=$!; sleep 1; }
ign()  { echo "$1 I/ivi_welcome_ign_on( 1133): $2" >> "$F/events.txt"; }
acc()  { echo "$1 I/ivi_welcome_acc_status( 1133): $2" >> "$F/events.txt"; }
door() { echo "$1 I/ivi_welcome_driver_door_opened( 1133): $2" >> "$F/events.txt"; }
temp() { echo "$1 D/SplitScreenClimateView( 1343): setOutsideTempUIAdvanced::temp = $2 / tempunit = $3" >> "$F/main.txt"; }
seat_calls() { grep -c '^call' "$F/calls.log"; }
check() {    # name, expected calls file content (call lines only)
    got=$(grep '^call' "$F/calls.log")
    if [ "$got" = "$2" ]; then PASS=$((PASS+1)); echo "PASS  $1"
    else FAIL=$((FAIL+1)); echo "FAIL  $1"; echo "  expected: [$2]"; echo "  got:      [$got]"; echo "  decisions:"; sed 's/^/    /' "$ST/decisions.log" 2>/dev/null; fi
}
HEAT="call com.hkmc.vr 16 i32 1
call com.hkmc.micom.usm 213 i32 7
call com.hkmc.micom.usm 214 i32 8"

echo "== 1. Car started, then head unit booted (ignition already on at service start)"
fresh
ign "01-01 03:30:09.400" 0; acc "01-01 03:30:09.470" 5; ign "01-01 03:30:10.890" 1
start_svc
temp "11-28 23:10:33.000" 54.0 2; temp "11-28 23:10:33.100" 54.0 2  # 54F: between 50 and 75
sleep 4
check "boot with ignition on, 54F -> no seat command" ""
fresh; echo 60 > "$ST/threshold_f"
ign "01-01 03:30:09.400" 0; ign "01-01 03:30:10.890" 1
start_svc; temp "11-28 23:10:33.000" 54.0 2; sleep 4
check "boot with ignition on, 54F below 60 -> heat once" "$HEAT"

echo "== 2. Four starts on one boot, head unit never rebooted (2.0 missed 3 of these)"
fresh; echo 60 > "$ST/threshold_f"
ign "01-01 03:30:09.060" 0; acc "01-01 03:30:10.610" 6
start_svc
for t in "19:20:51.090" "19:25:57.460" "19:31:56.570" "19:37:08.410"; do
    door "11-28 ${t%.*}.000" 1; sleep 0.3
    ign "11-28 $t" 1; acc "11-28 $t" 0; sleep 0.5
    temp "11-28 ${t%.*}.900" 53.0 2; sleep 3
    acc "11-28 ${t%.*}.990" 2; ign "11-28 ${t%.*}.991" 0; sleep 0.5
done
check "4 real starts -> 4 decisions" "$HEAT
$HEAT
$HEAT
$HEAT"

echo "== 3. Door, screen wake and head-unit boot with no ignition -> nothing"
fresh; echo 60 > "$ST/threshold_f"
ign "01-01 03:30:09.710" 0; acc "01-01 03:30:09.770" 5; ign "01-01 03:30:10.770" 0
start_svc
acc "11-28 23:31:34.010" 6; temp "11-28 23:31:37.000" 54.0 2
door "11-28 23:34:27.300" 1; door "11-28 23:34:31.090" 0; acc "11-28 23:34:31.500" 2
sleep 4
check "no ignition -> no seat command" ""
echo "   then the real start at 23:34:37"
ign "11-28 23:34:37.130" 1; acc "11-28 23:34:37.680" 0; temp "11-28 23:34:37.900" 54.0 2
sleep 4
check "real start after a boot-only wake -> heat once" "$HEAT"

echo "== 4. Old temperature from before the start is not used"
fresh; echo 60 > "$ST/threshold_f"
start_svc
temp "11-28 23:31:37.000" 40.0 2        # stale, before the start
ign "11-28 23:34:37.130" 1; sleep 4
check "only a stale temperature -> wait, nothing yet" ""
temp "11-28 23:34:40.000" 54.0 2; sleep 4
check "fresh temperature arrives -> heat" "$HEAT"

echo "== 5. Not-ready sentinel (-1 / tempunit -1) is ignored"
fresh; echo 60 > "$ST/threshold_f"; echo 6 > "$ST/max_wait"
start_svc
ign "11-28 07:00:00.000" 1
temp "11-28 07:00:01.000" -1.0 -1; temp "11-28 07:00:01.100" -1.0 2; temp "11-28 07:00:01.200" 0.0 0
sleep 9
check "sentinel only -> no command, gives up after max_wait" ""

echo "== 6. Warm start -> ventilation"
fresh
start_svc
ign "06-15 15:00:00.000" 1; temp "06-15 15:00:01.000" 88.0 2; sleep 4
check "88F above 75 -> driver vent low only" "call com.hkmc.micom.usm 213 i32 3"

echo "== 7. Celsius dashboard"
fresh; echo 60 > "$ST/threshold_f"
start_svc
ign "11-28 07:00:00.000" 1; temp "11-28 07:00:01.000" 5.0 1; sleep 4
check "5C = 41F -> heat" "$HEAT"

echo "== 8. Manual button pressed during the wait wins this drive"
fresh; echo 60 > "$ST/threshold_f"
start_svc
ign "11-28 07:00:00.000" 1; sleep 1
: > "$RUN/manual.override"                  # what seat-action.sh writes on a manual command
temp "11-28 07:00:03.000" 40.0 2; sleep 4
check "manual during wait -> no automatic command" ""
echo "   next start: last drive's manual choice no longer applies"
ign "11-28 07:30:00.000" 0; sleep 0.5; ign "11-28 08:00:00.000" 1; temp "11-28 08:00:01.000" 40.0 2; sleep 4
check "next start -> heat" "$HEAT"

echo "== 9. Service restart mid-boot never repeats a decision"
fresh; echo 60 > "$ST/threshold_f"
start_svc
ign "11-28 07:00:00.000" 1; temp "11-28 07:00:01.000" 40.0 2; sleep 4
stop_svc; start_svc; sleep 3
check "restart with ignition still on -> still one decision" "$HEAT"
ign "11-28 07:10:00.000" 0; ign "11-28 07:20:00.000" 1; temp "11-28 07:20:01.000" 40.0 2; sleep 4
check "start after the restart -> second decision" "$HEAT
$HEAT"

echo "== 10. Start that happened while the service was down"
fresh; echo 60 > "$ST/threshold_f"
start_svc; ign "11-28 07:00:00.000" 0; sleep 1
stop_svc
ign "11-28 07:05:00.000" 1; temp "11-28 07:05:01.000" 40.0 2
start_svc; sleep 4
check "missed start, ignition still on -> acts once" "$HEAT"

echo "== 11. Installed with the car on and older starts still in the log"
fresh; echo 60 > "$ST/threshold_f"
ign "11-28 19:20:51.090" 1; ign "11-28 19:25:07.260" 0; ign "11-28 19:25:57.460" 1; ign "11-28 19:31:38.770" 0; ign "11-28 19:37:08.410" 1
temp "11-28 19:37:09.000" 40.0 2
start_svc; sleep 4
check "only the current start is acted on" "$HEAT"

echo "== 12. Quick off/on during the temperature wait"
fresh; echo 60 > "$ST/threshold_f"
start_svc
ign "11-28 07:00:00.000" 1; sleep 1; ign "11-28 07:00:02.000" 0; sleep 0.5; ign "11-28 07:00:04.000" 1
sleep 0.5; temp "11-28 07:00:05.000" 40.0 2; sleep 5
check "two starts, first still waiting -> one command set" "$HEAT"

echo "== 13. Disabled"
fresh; echo 0 > "$ST/enabled"
start_svc; ign "11-28 07:00:00.000" 1; temp "11-28 07:00:01.000" 20.0 2; sleep 4
check "disabled -> nothing" ""

echo "== 14. Repeated ON line with no OFF between is the same start"
fresh; echo 60 > "$ST/threshold_f"
start_svc; ign "11-28 07:00:00.000" 1; temp "11-28 07:00:01.000" 40.0 2; sleep 4
ign "11-28 07:00:30.000" 1; temp "11-28 07:00:31.000" 40.0 2; sleep 4
check "duplicate ON -> one decision" "$HEAT"

echo "== 16. The -40 not-ready reading right after a start (seen 2026-11-29 16:22 and 18:48)"
fresh; echo 60 > "$ST/threshold_f"
start_svc
ign "11-29 16:22:05.070" 1
temp "11-29 16:22:06.690" -40.0 3; temp "11-29 16:22:06.990" -40.0 2
sleep 3
temp "11-29 16:22:08.690" 52.0 2; sleep 4
check "real 16:22 sequence: -40 ignored, 52F < 60 -> heat" "$HEAT"
grep -q "outside 52F" "$ST/decisions.log" && { PASS=$((PASS+1)); echo "PASS  decision used 52F, not -40"; } || { FAIL=$((FAIL+1)); echo "FAIL  decision did not use 52F"; sed 's/^/    /' "$ST/decisions.log"; }

echo "== 17. Same -40 glitch on a hot day must not heat"
fresh
start_svc
ign "07-15 16:00:00.000" 1
temp "07-15 16:00:01.000" -1.0 3; temp "07-15 16:00:01.300" -40.0 3; temp "07-15 16:00:01.600" -40.0 2
sleep 3
temp "07-15 16:00:03.000" 85.0 2; sleep 4
check "-40 then 85F -> driver vent low, no heat" "call com.hkmc.micom.usm 213 i32 3"

echo "== 18. -40 in the car's eco data is ignored too"
fresh
start_svc
ign "07-15 16:00:00.000" 1
echo '07-15 16:00:01.000 I/CoNA    ( 1477): [NEngTMS][S] SetElectricVehicleInfo: {"ECO":{"x":1,"outTemperature":-40}}' >> "$F/main.txt"
sleep 3
temp "07-15 16:00:03.000" 85.0 2; sleep 4
check "eco -40C then dash 85F -> vent" "call com.hkmc.micom.usm 213 i32 3"

echo "== 15. Stopping the service stops its log reader"
fresh; start_svc; sleep 1
kill "$PID"; sleep 1     # NEMESIS stop sends TERM to the main process only
left=$(pgrep -f "tail -n \+1 -f $F/events.txt" | head -1)
PID=
if [ -z "$left" ]; then PASS=$((PASS+1)); echo "PASS  log reader stopped with the service"; else FAIL=$((FAIL+1)); echo "FAIL  log reader still running"; fi

stop_svc
echo
grep -E "not found|inaccessible|syntax|unexpected" "$F/svc.out" && { FAIL=$((FAIL+1)); echo "FAIL  shell errors in service output"; } || echo "PASS  no 'not found' or syntax errors in service output"
echo "RESULT: $PASS passed, $FAIL failed"

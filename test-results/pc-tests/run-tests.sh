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
    pkill -f "tail -n \+1 -f $F/main.txt" 2>/dev/null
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
    echo 75 > "$ST/cool_above_f"; echo 0 > "$ST/pass_mode"; python3 -I -c "import os;[os.remove(f) for f in ('/tmp/autoseat-fake/pass_state','/tmp/autoseat-fake/pass_stuck') if os.path.exists(f)]"; echo 1 > "$ST/vent_drv"; echo 0 > "$ST/vent_pass"; echo 20 > "$ST/max_wait"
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
tas() { echo "$1 V/TAS_HS  ( 1849): iBox|OccupancyDr:1|OccupancyPa:$2|SeatBeltDr:0|SeatBeltPs:$3|SeatBeltRrCtr:1" >> "$F/main.txt"; }
sets() { grep "^call com.hkmc.micom.usm 214|^call com.hkmc.micom.usm 213|^call com.hkmc.vr" "$F/calls.log"; }
checkp() { got=$(grep "^call com.hkmc.micom.usm 214" "$F/calls.log"); if [ "$got" = "$2" ]; then PASS=$((PASS+1)); echo "PASS  $1"; else FAIL=$((FAIL+1)); echo "FAIL  $1"; echo "  expected: [$2]"; echo "  got: [$got]"; sed "s/^/    /" "$ST/decisions.log"; fi; }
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

### 3.2.0 temperature steps (written with Claude). Default steps: heat <50/<38/<25,
### driver Low/Med/High, passenger Off/Low/Med, wheel Off/On/On; vent >75/>85/>95,
### driver Low/Med/High, passenger Off/Off/Low.
W=call\ com.hkmc.vr\ 16\ i32\ 1
D() { echo "call com.hkmc.micom.usm 213 i32 $1"; }
P() { echo "call com.hkmc.micom.usm 214 i32 $1"; }
steps_start() {   # $1 = temperature F
    start_svc; ign "12-21 07:00:00.000" 1; temp "12-21 07:00:01.000" "$1.0" 2; sleep 4
}
echo "== 19. Heating steps"
fresh; echo 1 > "$ST/heat_mode"; steps_start 45
check "45F -> Cool step: driver Low only" "$(D 6)"
grep -q "45F < heat step 1 (50F) -> heat" "$ST/decisions.log" && { PASS=$((PASS+1)); echo "PASS  decision log names the step"; } || { FAIL=$((FAIL+1)); echo "FAIL  decision log names the step"; sed 's/^/    /' "$ST/decisions.log"; }
fresh; echo 1 > "$ST/heat_mode"; steps_start 31
check "31F -> Cold step: wheel, driver Med, passenger Low" "$W
$(D 7)
$(P 6)"
[ "$(cat $RUN/last.temp)" = 31 ] && { PASS=$((PASS+1)); echo "PASS  last start's temperature saved for the app"; } || { FAIL=$((FAIL+1)); echo "FAIL  last.temp"; }
fresh; echo 1 > "$ST/heat_mode"; steps_start 20
check "20F -> Freezing step: wheel, driver High, passenger Med" "$W
$(D 8)
$(P 7)"
fresh; echo 1 > "$ST/heat_mode"; steps_start 25
check "exactly 25F -> still Cold step (below 25 is Freezing)" "$W
$(D 7)
$(P 6)"
fresh; echo 1 > "$ST/heat_mode"; steps_start 55
check "55F with heat steps, vent one level >75 -> nothing" ""
fresh; echo 1 > "$ST/heat_mode"; echo 60 > "$ST/heat_t1"; echo 40 > "$ST/heat_t2"; echo 20 > "$ST/heat_t3"; steps_start 59
check "your own step temperatures: 59F < 60 -> Cool step" "$(D 6)"
fresh; echo 1 > "$ST/heat_mode"; echo 0 > "$ST/heat_drv1"; steps_start 45
check "a step set to all Off -> nothing" ""
grep -q "all Off, no action" "$ST/decisions.log" && { PASS=$((PASS+1)); echo "PASS  all-Off step logged"; } || { FAIL=$((FAIL+1)); echo "FAIL  all-Off step logged"; }
fresh; echo 1 > "$ST/heat_mode"; echo 30 > "$ST/heat_t1"; echo 40 > "$ST/heat_t2"; steps_start 20
check "steps out of order (hand-edited files) -> nothing" ""
fresh; echo 1 > "$ST/heat_mode"; echo 1 > "$ST/cool_enabled"; echo 45 > "$ST/cool_above_f"; steps_start 47
check "vent starts at or below the first heat step -> nothing" ""
echo "== 20. Ventilation steps"
fresh; echo 1 > "$ST/vent_mode"; steps_start 80
check "80F -> Warm step: driver vent Low" "$(D 3)"
fresh; echo 1 > "$ST/vent_mode"; steps_start 88
check "88F -> Hot step: driver vent Med" "$(D 4)"
fresh; echo 1 > "$ST/vent_mode"; steps_start 97
check "97F -> Very hot step: driver High, passenger Low" "$(D 5)
$(P 3)"
fresh; echo 1 > "$ST/vent_mode"; echo 0 > "$ST/cool_enabled"; steps_start 97
check "vent steps work without the one-level Automatic switch" "$(D 5)
$(P 3)"
fresh; echo 1 > "$ST/heat_mode"; echo 1 > "$ST/vent_mode"; steps_start 60
check "both sides in steps, 60F -> between steps, nothing" ""
echo "== 21. -40 not-ready reading with heat steps"
fresh; echo 1 > "$ST/heat_mode"
start_svc; ign "11-29 16:22:05.070" 1
temp "11-29 16:22:06.690" -40.0 3; temp "11-29 16:22:06.990" -40.0 2; sleep 3
temp "11-29 16:22:08.690" 30.0 2; sleep 4
check "-40 ignored, real 30F -> Cold step, not Freezing" "$W
$(D 7)
$(P 6)"
echo "== 22. One level is unchanged when step files exist but the mode is One level"
fresh; echo 60 > "$ST/threshold_f"; echo 0 > "$ST/heat_mode"; echo 3 > "$ST/heat_drv1"; steps_start 45
check "heat_mode 0 -> 3.1.3 behaviour (driver Med, passenger High, wheel)" "$HEAT"

echo "== 23. Passenger: only when seated AND buckled (signals as recorded 2026-12-21)"
P6="call com.hkmc.micom.usm 214 i32 8"; P2="call com.hkmc.micom.usm 214 i32 2"
pstart() { fresh; echo 60 > "$ST/threshold_f"; echo 1 > "$ST/pass_mode"; start_svc; ign "12-21 07:00:00.000" 1; temp "12-21 07:00:01.000" 40.0 2; sleep 3; n=10; }
smp() { n=$((n + 5)); tas "$(printf '12-21 07:%02d:%02d.000' $((n / 60)) $((n % 60)))" "$1" "$2"; sleep 5; }
pstart
checkp "nobody there -> passenger not commanded" ""
smp 0 1; smp 1 1
checkp "seated, not buckled (or an object) -> still nothing" ""
smp 1 0
checkp "seated and buckled -> passenger heat High" "$P6"
smp 1 1; smp 1 0
checkp "quick unbuckle -> stays on, no repeat" "$P6"
smp 0 1; smp 0 1; smp 0 1
checkp "empty for 15 s -> still on" "$P6"
smp 0 1; smp 0 1; smp 0 1; smp 0 1
checkp "empty for 30 s -> off" "$P6
$P2"
smp 1 1; smp 1 0
checkp "someone else sits and buckles -> on again" "$P6
$P2
$P6"
smp 1 0   # one reading shows the level that was sent before the hand change
echo 7 > "$F/pass_state"; smp 1 0; smp 0 1; smp 0 1; smp 0 1; smp 0 1; smp 0 1; smp 0 1; smp 0 1
checkp "level changed by hand -> never touched again" "$P6
$P2
$P6"
pstart; smp 0 0; smp 0 0; smp 1 0
checkp "belt fastened behind an empty seat does not count" ""
smp 1 1; smp 1 0
checkp "unbuckle and buckle again -> counts" "$P6"
pstart; echo 6 > "$F/pass_state"; smp 1 0
checkp "passenger already set their seat -> left alone" ""
pstart; : > "$RUN/manual.override"; echo passenger_heat > "$RUN/manual.override"; smp 1 0
checkp "passenger button used in the app -> left alone" ""
pstart; echo driver_heat > "$RUN/manual.override"; smp 1 0
checkp "driver button does not cancel passenger detection" "$P6"
pstart; ign "12-21 07:00:12.000" 0; sleep 5; smp 1 0
checkp "ignition off -> watching stops" ""
fresh; echo 60 > "$ST/threshold_f"; echo 1 > "$ST/pass_mode"
tas "12-21 06:00:00.000" 1 0; start_svc; ign "12-21 07:00:00.000" 1; temp "12-21 07:00:01.000" 40.0 2; sleep 6
checkp "old sample from before this start is ignored" ""
fresh; echo 60 > "$ST/threshold_f"; echo 1 > "$ST/pass_mode"; echo 0 > "$ST/seat_pass"
start_svc; ign "12-21 07:00:00.000" 1; temp "12-21 07:00:01.000" 40.0 2; sleep 3; tas "12-21 07:00:15.000" 1 0; sleep 5
checkp "passenger set to Off -> never commanded" ""
fresh; echo 1 > "$ST/pass_mode"; echo 3 > "$ST/vent_pass"
start_svc; ign "12-21 15:00:00.000" 1; temp "12-21 15:00:01.000" 90.0 2; sleep 3; tas "12-21 15:00:15.000" 1 0; sleep 5
checkp "hot day: passenger ventilation once buckled" "call com.hkmc.micom.usm 214 i32 5"
sleep 1

echo "== 24. Passenger after a real boot: the car reports ignition 0 before 1"
fresh; echo 60 > "$ST/threshold_f"; echo 1 > "$ST/pass_mode"; start_svc
ign "01-01 03:30:10.000" 0; ign "01-01 03:30:11.000" 1; temp "01-01 03:30:12.000" 40.0 2; sleep 3
tas "01-01 03:30:20.000" 1 0; sleep 6
checkp "seated and buckled after a 0-then-1 boot -> passenger heat High" "call com.hkmc.micom.usm 214 i32 8"
sleep 1

# a second drive without a reboot: car off, then on again
ign "01-01 03:31:00.000" 0; sleep 2; echo "2" > $F/pass_state; : > "$F/calls.log"
ign "01-01 03:32:00.000" 1; temp "01-01 03:32:01.000" 40.0 2; sleep 3
tas "01-01 03:32:10.000" 1 0; sleep 6
checkp "second drive: car off then on -> passenger heat High again" "call com.hkmc.micom.usm 214 i32 8"
sleep 1

echo "== 25. Service restarted after a boot-time start and a later start (December): nothing repeats"
fresh; echo 60 > "$ST/threshold_f"; echo 1 > "$ST/pass_mode"; start_svc
ign "01-01 03:30:10.000" 0; ign "01-01 03:30:11.000" 1; temp "01-01 03:30:12.000" 40.0 2; sleep 3
ign "12-22 00:21:00.000" 0; sleep 1; ign "12-22 00:22:28.000" 1; temp "12-22 00:22:30.000" 40.0 2; sleep 3
stop_svc; : > "$F/calls.log"; start_svc; sleep 4
check "restart sends no seat command again" ""

echo "== 26. Installed with the car on, only OFF lines from boot, in December"
fresh; echo 60 > "$ST/threshold_f"; echo 1 > "$ST/pass_mode"
ign "01-01 03:30:10.000" 0; ign "01-01 03:30:11.000" 0; ign "12-22 00:22:28.000" 1
start_svc; temp "12-22 00:22:30.000" 40.0 2; sleep 3
tas "12-22 00:22:40.000" 1 0; sleep 6
checkp "old OFF lines are not replayed; passenger heat High" "call com.hkmc.micom.usm 214 i32 8"
sleep 1

echo "== 27. Boot clock dated 11-01, real date February: the whole drive still works"
fresh; echo 60 > "$ST/threshold_f"; echo 1 > "$ST/pass_mode"; start_svc
ign "11-01 14:00:30.000" 0; ign "11-01 14:00:34.000" 1; sleep 3; temp "02-15 08:00:20.000" 40.0 2; sleep 4
checkp "temperature dated before the boot stamp is used; passenger still waits" ""
check27() { grep -q "driver heat" "$ST/decisions.log" && { PASS=$((PASS+1)); echo "PASS  driver heat sent"; } || { FAIL=$((FAIL+1)); echo "FAIL  driver heat not sent"; }; }
check27
: > "$F/calls.log"; tas "02-15 08:00:40.000" 1 0; sleep 6
checkp "passenger heat High after seated and buckled" "call com.hkmc.micom.usm 214 i32 8"
ign "02-15 08:30:00.000" 0; sleep 2; echo "2" > $F/pass_state; : > "$F/calls.log"
ign "02-15 09:00:00.000" 1; sleep 3; temp "02-15 09:00:02.000" 40.0 2; sleep 3; tas "02-15 09:00:10.000" 1 0; sleep 6
checkp "next start the same boot is acted on" "call com.hkmc.micom.usm 214 i32 8"
sleep 1

echo "== 28. Passenger choice is kept when a driver button follows it"
pstart; echo driver_heat > "$RUN/manual.override"; : > "$RUN/manual.passenger"; smp 1 0
checkp "passenger button then driver button -> passenger left alone" ""

echo "== 29. Car turned off while still waiting for a temperature"
fresh; start_svc; ign "12-21 07:00:00.000" 1; sleep 3; ign "12-21 07:00:05.000" 0; sleep 2; temp "12-21 07:00:08.000" 40.0 2; sleep 5
check "no seat command after the car is off" ""

echo "== 30. Command lock left behind by a stopped service"
fresh; mkdir -p "$RUN/actuation.lock"; echo 60 > "$ST/threshold_f"; start_svc; sleep 3; ign "12-21 07:00:00.000" 1; temp "12-21 07:00:01.000" 40.0 2; sleep 5
grep -q "driver heat" "$ST/decisions.log" && { PASS=$((PASS+1)); echo "PASS  leftover lock cleared; driver heat sent"; } || { FAIL=$((FAIL+1)); echo "FAIL  still blocked by the leftover lock"; }

echo "== 31. Passenger seat changed by hand right after automatic heat"
pstart; echo 2 > "$F/pass_stuck"; smp 1 0; echo 7 > "$F/pass_state"
smp 1 0; smp 1 0; smp 0 1; smp 0 1; smp 0 1; smp 0 1; smp 0 1; smp 0 1; smp 0 1
checkp "never touched again after the hand change" "$P6"

echo "== 32. Ventilation readback that never matches: seat still turns off when empty"
fresh; echo 1 > "$ST/pass_mode"; echo 3 > "$ST/vent_pass"; start_svc; ign "12-21 15:00:00.000" 1; temp "12-21 15:00:01.000" 90.0 2; sleep 3; n=10; echo 2 > "$F/pass_stuck"
smp 1 0; smp 1 0; smp 1 0; smp 0 1; smp 0 1; smp 0 1; smp 0 1; smp 0 1; smp 0 1; smp 0 1
checkp "vent on, then off once the seat is empty" "call com.hkmc.micom.usm 214 i32 5
$P2"

echo "== 33. Temperature unit (3.4.0): C car, outTemperature source"
ufresh() { fresh; rm -f "$ST/car_unit" 2>/dev/null || python3 -I -c "import os;os.path.exists('$ST/car_unit') and os.remove('$ST/car_unit')"; }
isunit() { [ "$(cat $ST/car_unit 2>/dev/null)" = "$2" ] && { PASS=$((PASS+1)); echo "PASS  $1"; } || { FAIL=$((FAIL+1)); echo "FAIL  $1: car_unit=[$(cat $ST/car_unit 2>/dev/null)] expected [$2]"; }; }
ufresh; start_svc; ign "12-29 07:00:00.000" 1; temp "12-29 07:00:00.500" 4.0 1; echo '12-29 07:00:01.000 D/Eco( 1): {"outTemperature":4}' >> "$F/main.txt"; sleep 5
isunit "C saved when the temperature came from outTemperature" 1
grep -q "outside 39F (eco 4C)" "$ST/decisions.log" && { PASS=$((PASS+1)); echo "PASS  temperature still converted to F"; } || { FAIL=$((FAIL+1)); echo "FAIL  conversion"; }
ufresh; start_svc; ign "12-29 07:00:00.000" 1; echo '12-29 07:00:01.000 D/Eco( 1): {"outTemperature":4}' >> "$F/main.txt"; sleep 4
isunit "outTemperature alone: unit stays unknown" ""
ufresh; start_svc; ign "12-29 07:00:00.000" 1; temp "12-29 07:00:00.500" -40.0 3; temp "12-29 07:00:00.700" -40.0 0; sleep 3; isunit "start-up values 3 and 0 ignored" ""
temp "12-29 07:00:04.000" -40.0 2; temp "12-29 07:00:06.000" 44.0 2; sleep 5; isunit "F car saved as F" 2
ufresh; echo 1 > "$ST/car_unit"; start_svc; ign "12-29 07:00:00.000" 1; temp "12-29 07:00:00.500" 44.0 2; sleep 5; isunit "car switched from C to F: updated" 2
check "unit work changes no seat command" "$HEAT"

echo "== 34. Unit: automatic off, mid-drive change, start-up placeholder, restart"
ufresh; echo 0 > "$ST/enabled"; start_svc; temp "12-29 08:00:00.000" 4.0 1; sleep 3; isunit "automatic off: unit still saved" 1
check "automatic off: still no seat command" ""
temp "12-29 08:05:00.000" 40.0 2; sleep 3; isunit "changed to F mid-drive" 2
temp "12-29 08:06:00.000" 4.0 1; sleep 3; isunit "changed back to C mid-drive" 1
temp "12-29 08:07:00.000" -40.0 2; temp "12-29 08:07:00.100" -40.0 3; temp "12-29 08:07:00.200" 1.0 12; temp "12-29 08:07:00.300" 1.0 255; sleep 3; isunit "-40 placeholder, 3, 12 and 255 do not change a C car" 1
: > "$F/main.txt"; sleep 1; isunit "log rolled over: still saved" 1
ufresh; temp "12-29 09:00:00.000" 44.0 2; start_svc; sleep 3; isunit "service start picks up a line already logged" 2
stop_svc; temp "12-29 09:01:00.000" 4.0 1; start_svc; sleep 3; isunit "restart picks up a change made while stopped" 1
kill "$PID"; sleep 1; PID=
[ -z "$(pgrep -f "tail -n \+1 -f $F/main.txt")" ] && { PASS=$((PASS+1)); echo "PASS  unit reader stops with the service"; } || { FAIL=$((FAIL+1)); echo "FAIL  unit reader still running"; }

echo "== 35. Line with no unit: the car's saved unit beats the app setting"
nounit() { echo "$1 D/SplitScreenClimateView( 1343): setOutsideTempUIAdvanced::temp = $2" >> "$F/main.txt"; }
ufresh; echo 1 > "$ST/car_unit"; echo 0 > "$ST/ui_temp_is_c"; start_svc; ign "12-29 10:00:00.000" 1; nounit "12-29 10:00:00.500" 4.0; sleep 5
grep -q "dash 4C cfg" "$ST/decisions.log" && { PASS=$((PASS+1)); echo "PASS  saved C car wins over F setting"; } || { FAIL=$((FAIL+1)); echo "FAIL  saved C ignored"; }
ufresh; echo 2 > "$ST/car_unit"; echo 1 > "$ST/ui_temp_is_c"; start_svc; ign "12-29 10:00:00.000" 1; nounit "12-29 10:00:00.500" 40.0; sleep 5
grep -q "dash 40F cfg" "$ST/decisions.log" && { PASS=$((PASS+1)); echo "PASS  saved F car wins over C setting"; } || { FAIL=$((FAIL+1)); echo "FAIL  saved F ignored"; }
ufresh; echo 1 > "$ST/ui_temp_is_c"; start_svc; ign "12-29 10:00:00.000" 1; nounit "12-29 10:00:00.500" 4.0; sleep 5
grep -q "dash 4C cfg" "$ST/decisions.log" && { PASS=$((PASS+1)); echo "PASS  unit unknown: setting used"; } || { FAIL=$((FAIL+1)); echo "FAIL  setting not used"; }

echo "== 36. A -1 F start-up line does not change a C car"
ufresh; echo 1 > "$ST/car_unit"; start_svc; temp "12-29 11:00:00.000" -1.0 2; sleep 3; isunit "-1 / tempunit 2 ignored" 1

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

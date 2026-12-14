#!/bin/bash
# PC tests for the 3.1.3 uninstall test stick. Written with Claude.
AS3=/home/claude/as313; W=$(mktemp -d); PROPS=$W/props.txt; F=/tmp/autoseat-fake
printf 'ro.build.version.incremental=eng.vmadmin.20260903.161833\nsys.boot_completed=1\nro.build.product=ECOKMC.USA.0000.V015.012.260903\nro.mobis.targetdir=/system/onebin/cvev_us\n' > "$PROPS"
export FAKE_PROPS=$PROPS
NEM=/system/xbin/nemesis; ST=/data/nemesis/state/coldstart.heat; L=Auto-Seat-Uninstall-Test.log
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
if [ -e /usr/sbin/service ] && [ ! -e /usr/sbin/service.pc ]; then mv /usr/sbin/service /usr/sbin/service.pc; fi
trap '[ -e /usr/sbin/service.pc ] && mv /usr/sbin/service.pc /usr/sbin/service' EXIT
wipe() {
    $NEM uninstall autoseat.heat >/dev/null 2>&1
    pkill -f "svc/auto-seat.sh" 2>/dev/null; pkill -f "tail -n \+1 -f $F/events.txt" 2>/dev/null; sleep 1
    python3 -I /home/claude/scripts/clear_dir.py /dev/seat-comfort "$ST" /tmp/fakepm
    rmdir /dev/seat-comfort/actuation.lock /dev/seat-comfort "$ST" 2>/dev/null
    mkdir -p "$F"; : > "$F/events.txt"; : > "$F/main.txt"; : > "$F/calls.log"
}
run() { ( cd "$W/s" && /usr/bin/timeout 150 /system/bin/sh ./NEMESIS.sh >/dev/null 2>&1 ); }

echo "== Josh's path: 3.1.2 installed with his settings"
wipe; $NEM install /mnt/user-data/outputs/Auto-Seat-3.1.2/INSTALL-USB/autoseat.heat-3.1.2.zip >/dev/null 2>&1
echo 62 > $ST/threshold_f; echo 3 > $ST/seat_drv; echo 1 > $ST/cool_enabled; echo 67 > $ST/cool_above_f; echo 3 > $ST/vent_drv
mkdir -p $W/s; cp $AS3/UNINSTALL-TEST-USB/* $W/s/
run
check "run 1: settings saved to stick, updated to 3.1.3" "grep -q 'RESULT: STEP 1 PASS' $W/s/$L && [ \"\$(cat $W/s/autoseat-settings-backup/threshold_f)\" = 62 ] && $NEM pkg-list | grep -q '^autoseat.heat|.*|3.1.3|'"
check "run 1 kept settings through the update" "[ \"\$(cat $ST/threshold_f)\" = 62 ]"
run
check "run again before uninstalling -> WAITING, nothing changed" "tail -1 $W/s/$L | grep -q 'RESULT: WAITING' && $NEM pkg-list | grep -q '^autoseat.heat|.*|3.1.3|'"
$NEM uninstall autoseat.heat >/dev/null 2>&1; sleep 1
run
check "run 2: uninstall check PASS, nothing left behind" "grep -q 'UNINSTALL CHECK: PASS' $W/s/$L && ! grep -q 'LEFT BEHIND' $W/s/$L"
check "run 2: firmware and model recorded" "grep -q 'Firmware (ro.build.product): ECOKMC.USA.0000.V015.012.260903' $W/s/$L && grep -q 'Model (ro.mobis.targetdir): /system/onebin/cvev_us' $W/s/$L"
check "run 2: store compatibility shown as full" "grep -q 'compat=full' $W/s/$L"
check "run 2: reinstalled 3.1.3 and service running" "$NEM pkg-list | grep -q '^autoseat.heat|.*|3.1.3|' && $NEM service status autoseat.heat/apply | grep -q '|restart|running|'"
check "run 2: your settings put back (62 / driver high / vent above 67)" "[ \"\$(cat $ST/threshold_f)\" = 62 ] && [ \"\$(cat $ST/seat_drv)\" = 3 ] && [ \"\$(cat $ST/cool_above_f)\" = 67 ] && [ \"\$(cat $ST/vent_drv)\" = 3 ]"
check "run 2: final line RESULT: PASS, backup marked restored" "tail -1 $W/s/$L | grep -q '^RESULT: PASS' && [ -d $W/s/autoseat-settings-backup.restored ] && [ ! -e $W/s/autoseat-settings-backup ]"

echo "== The check really catches leftovers (old 3.1.2 uninstall keeps settings)"
wipe; $NEM install /mnt/user-data/outputs/Auto-Seat-3.1.2/INSTALL-USB/autoseat.heat-3.1.2.zip >/dev/null 2>&1
$NEM uninstall autoseat.heat >/dev/null 2>&1; sleep 1
rm -rf $W/s; mkdir -p $W/s; cp $AS3/UNINSTALL-TEST-USB/* $W/s/
run
check "3.1.2 leftovers reported: settings folder LEFT BEHIND, check FAIL" "grep -q 'LEFT BEHIND: /data/nemesis/state/coldstart.heat' $W/s/$L && grep -q 'UNINSTALL CHECK: FAIL' $W/s/$L && tail -1 $W/s/$L | grep -q '^RESULT: FAIL'"
wipe
echo "RESULT: $pass passed, $fail failed"

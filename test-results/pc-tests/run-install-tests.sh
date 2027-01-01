#!/bin/bash
# Install tests for Auto Seat 3.4.1 with NEMESIS's own native code (built from
# hmg_nemesis 1.17.3 or 1.17.4 source with Android property calls shimmed), under
# real mksh with toolbox-style mv and no printf. Written with Claude.
# Usage: run-install-tests.sh   (uses whatever /system/xbin/nemesis is installed)
NEW=/home/claude/as340/INSTALL-USB; OLD=/home/claude/as313/INSTALL-USB; V2=/home/claude/v2usb
W=/tmp/itw; rm -rf $W; mkdir -p $W; PROPS=$W/props.txt; F=/tmp/autoseat-fake
echo "ro.build.version.incremental=eng.vmadmin.20260903.161833" > "$PROPS"
echo "sys.boot_completed=1" >> "$PROPS"
echo "ro.build.product=ECOKMC.USA.0000.V015.012.260903" >> "$PROPS"
echo "ro.mobis.targetdir=/system/onebin/cvev_us" >> "$PROPS"
export FAKE_PROPS=$PROPS
NEM=/system/xbin/nemesis
ST=/data/nemesis/state/coldstart.heat
BR=/data/nemesis/apps/coldstart.heat
HELPER="/system/bin/sh $BR/scripts/seat-action.sh"     # what the app runs through NEMESIS
pass=0; fail=0
if [ -e /usr/sbin/service ] && [ ! -e /usr/sbin/service.pc ]; then mv /usr/sbin/service /usr/sbin/service.pc; fi
trap '[ -e /usr/sbin/service.pc ] && mv /usr/sbin/service.pc /usr/sbin/service' EXIT
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
stick() { rm -rf "$W/$1"; mkdir -p "$W/$1"; cp "$2"/* "$W/$1/"; }
run() { ( cd "$W/$1" && /usr/bin/timeout 120 /system/bin/sh ./NEMESIS.sh >/dev/null 2>&1 ); }
L=Auto-Seat-3.4.1-Install.log; L3=Auto-Seat-3.1.3-Install.log
wipe() {
    $NEM uninstall autoseat.heat >/dev/null 2>&1; $NEM uninstall coldstart.heat >/dev/null 2>&1
    pkill -f "svc/auto-seat.sh" 2>/dev/null; pkill -f "tail -n \+1 -f $F/events.txt" 2>/dev/null; sleep 1
    rm -rf "$BR"
    python3 -I /home/claude/scripts/clear_dir.py /dev/seat-comfort "$ST" /tmp/fakepm
    rmdir /dev/seat-comfort/actuation.lock 2>/dev/null
    : > "$F/events.txt"; : > "$F/main.txt"; : > "$F/calls.log"
}
start_at() {   # a real start: $1 = time stamp, $2 = outside temperature F
    echo "$1 I/ivi_welcome_ign_on( 1133): 0" >> $F/events.txt; sleep 0.5
    : > $F/calls.log
    echo "$1 I/ivi_welcome_ign_on( 1133): 1" >> $F/events.txt
    echo "${1%.*}.900 D/SplitScreenClimateView( 1343): setOutsideTempUIAdvanced::temp = $2.0 / tempunit = 2" >> $F/main.txt
    sleep 5
}
calls() { grep '^call' $F/calls.log | tr '\n' ';'; }
echo "NEMESIS under test: $($NEM version 2>/dev/null)"
mkdir -p "$F"; wipe

echo "== Fresh install"
stick fresh "$NEW"; run fresh
check "install log ends RESULT: PASS" "tail -1 $W/fresh/$L | grep -q '^RESULT: PASS'"
check "package list shows 3.4.1" "$NEM pkg-list | grep -q '^autoseat.heat|.*|3.4.1|'"
check "service registered as restart and running" "$NEM service status autoseat.heat/apply | grep -q '|restart|running|'"
check "app installed in Android is the 3.4.1 app" "cmp -s /tmp/fakepm/com.nemesis.coldstart.apk /home/claude/as340/source/package/app/auto-seat.apk"
check "app helper is the 3.4.1 helper" "cmp -s $BR/scripts/seat-action.sh /home/claude/as340/source/package/scripts/seat-action.sh"
check "default settings seeded, both sides One level" "[ \"\$(cat $ST/threshold_f)\" = 50 ] && [ ! -e $ST/heat_mode ]"
check "Package Manager gets the Auto Seat icon" "$NEM pkg-list | grep -q '^autoseat.heat|.*|/data/nemesis/apps/autoseat.heat/icon.png\(|0\)\{0,1\}$' && cmp -s /data/nemesis/apps/autoseat.heat/icon.png /home/claude/as340/source/package/icon.png"
check "no 'not found' errors in install log" "! grep -q 'not found\|inaccessible' $W/fresh/$L"

echo "== Update 3.1.3 -> 3.4.1 with Josh's settings (what the car has now)"
wipe; stick o "$OLD"; run o
check "3.1.3 installed first" "$NEM pkg-list | grep -q '^autoseat.heat|.*|3.1.3|'"
echo 59 > $ST/threshold_f; echo 1 > $ST/wheel; echo 3 > $ST/seat_drv; echo 0 > $ST/seat_pass
echo 1 > $ST/cool_enabled; echo 67 > $ST/cool_above_f; echo 3 > $ST/vent_drv; echo 0 > $ST/vent_pass
stick up "$NEW"; run up
check "3.4.1 stick over 3.1.3 -> RESULT: PASS, updated in place" "tail -1 $W/up/$L | grep -q '^RESULT: PASS' && grep -q 'updating it in place' $W/up/$L"
check "now 3.4.1, service running" "$NEM pkg-list | grep -q '^autoseat.heat|.*|3.4.1|' && $NEM service status autoseat.heat/apply | grep -q '|restart|running|'"
check "settings kept (59 / wheel / driver High / vent above 67)" "[ \"\$(cat $ST/threshold_f)\" = 59 ] && [ \"\$(cat $ST/seat_drv)\" = 3 ] && [ \"\$(cat $ST/cool_above_f)\" = 67 ] && [ \"\$(cat $ST/vent_drv)\" = 3 ]"
check "helper updated to 3.4.1" "cmp -s $BR/scripts/seat-action.sh /home/claude/as340/source/package/scripts/seat-action.sh"
check "only one log reader after the update" "[ \$(pgrep -fc 'tail -n \+1 -f $F/events.txt') = 1 ]"
start_at "12-22 07:00:00.000" 47
check "47F start: exactly what 3.1.3 did (wheel, driver High)" "[ \"\$(calls)\" = 'call com.hkmc.vr 16 i32 1;call com.hkmc.micom.usm 213 i32 8;' ]"

echo "== Steps saved through the app's helper, then a real start"
out=$($HELPER save 1 59 1 3 0 0 1 67 3 0 0 1 59 40 20 1 2 3 0 1 2 0 1 1 0 75 85 95 1 2 3 0 0 1 0)
check "helper save with steps -> COMMANDS_ACCEPTED" "[ \"$out\" = COMMANDS_ACCEPTED ] && [ \"\$(cat $ST/heat_mode)\" = 1 ]"
start_at "12-22 08:00:00.000" 31
check "31F -> Cold step: wheel, driver Med, passenger Low" "[ \"\$(calls)\" = 'call com.hkmc.vr 16 i32 1;call com.hkmc.micom.usm 213 i32 7;call com.hkmc.micom.usm 214 i32 6;' ]"
check "app can read the last start's temperature" "$HELPER read | grep -qx 'last_temp_f=31'"
start_at "12-22 09:00:00.000" 50
check "50F -> Cool step: driver Low only (wheel Off in that step)" "[ \"\$(calls)\" = 'call com.hkmc.micom.usm 213 i32 6;' ]"
stick again "$NEW"; run again
check "3.4.1 over 3.4.1 keeps the step settings" "tail -1 $W/again/$L | grep -q '^RESULT: PASS' && [ \"\$(cat $ST/heat_mode)\" = 1 ] && [ \"\$(cat $ST/heat_t2)\" = 40 ]"

echo "== Update 3.3.4 -> 3.4.1 with steps and passenger setting (what the car has now)"
wipe; stick p "/home/claude/as334/INSTALL-USB"; run p
check "3.3.4 installed first" "$NEM pkg-list | grep -q '^autoseat.heat|.*|3.3.4|'"
$HELPER save 1 62 1 3 0 0 1 67 3 0 0 1 59 40 20 1 2 3 0 1 2 0 1 1 0 75 85 95 1 2 3 0 0 1 1 >/dev/null
before=$(cat $ST/enabled $ST/threshold_f $ST/heat_* $ST/vent_* $ST/pass_mode $ST/ui_temp_is_c)
stick u334 "$NEW"; run u334
check "3.4.1 stick over 3.3.4 -> RESULT: PASS, updated in place" "tail -1 $W/u334/$L | grep -q '^RESULT: PASS' && grep -q 'updating it in place' $W/u334/$L"
check "every saved setting unchanged" "[ \"\$before\" = \"\$(cat $ST/enabled $ST/threshold_f $ST/heat_* $ST/vent_* $ST/pass_mode $ST/ui_temp_is_c)\" ]"
start_at "12-22 09:30:00.000" 31
check "start after update works, unit saved as F" "[ \"\$(cat $ST/car_unit)\" = 2 ] && $HELPER read | grep -qx 'car_unit=2' && grep -q 'outside 31F' $ST/decisions.log"

echo "== Going back to 3.1.3 (if ever needed)"
stick back "$OLD"; run back
check "3.1.3 stick over 3.4.1 -> RESULT: PASS" "tail -1 $W/back/$L3 | grep -q '^RESULT: PASS'"
start_at "12-22 10:00:00.000" 31
check "3.1.3 ignores the step files: one level (wheel, driver High)" "[ \"\$(calls)\" = 'call com.hkmc.vr 16 i32 1;call com.hkmc.micom.usm 213 i32 8;' ]"

echo "== Update from Auto Seat 2.0"
wipe
$NEM install $V2/autoseat.heat-2.0.zip >/dev/null 2>&1
check "2.0 installed first" "$NEM pkg-list | grep -q '^autoseat.heat|.*|2.0|'"
echo 44 > $ST/threshold_f; echo 3 > $ST/seat_pass
stick up2 "$NEW"; run up2
check "3.4.1 over 2.0 -> PASS, settings kept" "tail -1 $W/up2/$L | grep -q '^RESULT: PASS' && [ \"\$(cat $ST/threshold_f)\" = 44 ] && [ \"\$(cat $ST/seat_pass)\" = 3 ]"

echo "== Auto Seat's own helper left behind (e.g. an update cut off by a power loss)"
wipe
mkdir -p $BR/scripts && echo autoseat.heat-bridge-v1 > $BR/autoseat.heat.bridge && cp /home/claude/as313/source/package/scripts/seat-action.sh $BR/scripts/
stick l3 "$OLD"; run l3
check "3.1.3 refuses (the problem 3.4.1 fixes)" "grep -q 'RESULT: FAIL' $W/l3/$L3 && ! $NEM pkg-list | grep -q '^autoseat.heat|'"
stick l4 "$NEW"; run l4
check "3.4.1 installs over its own leftover helper" "tail -1 $W/l4/$L | grep -q '^RESULT: PASS'"
check "leftover helper replaced by the 3.4.1 one" "cmp -s $BR/scripts/seat-action.sh /home/claude/as340/source/package/scripts/seat-action.sh && [ \"\$(cat $BR/autoseat.heat.bridge)\" = autoseat.heat-bridge-v1 ]"
wipe
mkdir -p $BR/scripts && echo autoseat.heat-bridge-v1 > $BR/autoseat.heat.bridge && echo x > $BR/scripts/other.sh
stick f1 "$NEW"; run f1
check "helper folder with someone else's file -> refused, untouched" "grep -q 'RESULT: FAIL' $W/f1/$L && [ -f $BR/scripts/other.sh ] && ! $NEM pkg-list | grep -q '^autoseat.heat|'"
rm -rf $BR; mkdir -p $BR && echo '[nemesis]' > $BR/NEMESIS.data
stick f2 "$NEW"; run f2
check "real old coldstart.heat folder -> refused, untouched" "grep -q 'RESULT: FAIL' $W/f2/$L && [ -f $BR/NEMESIS.data ]"
rm -rf $BR

echo "== A failed update puts 3.4.1 back (NEMESIS 1.17.4 and later)"
wipe; stick b0 "$NEW"; run b0
echo 1 > $ST/heat_mode; echo 58 > $ST/threshold_f
B=$W/broken; rm -rf $B; mkdir -p $B; ( cd $B && unzip -q $NEW/autoseat.heat-3.4.1.zip )
sed -i 's/^package-version=3.4.1/package-version=3.4.1/' $B/NEMESIS.data
echo 'exit 1' >> $B/scripts/check-build.sh; sed -i 's/^exit 0$/exit 1/' $B/scripts/check-build.sh
( cd $B && zip -q -r $W/broken.zip . )
$NEM install --update $W/broken.zip >/dev/null 2>&1; rc=$?
if $NEM version 2>/dev/null | grep -q '1\.17\.[4-9]\|1\.1[89]'; then
    check "broken 3.4.1 refused (exit $rc), 3.4.1 installed again" "[ $rc != 0 ] && $NEM pkg-list | grep -q '^autoseat.heat|.*|3.4.1|'"
    check "settings kept, helper present, service running" "[ \"\$(cat $ST/threshold_f)\" = 58 ] && [ \"\$(cat $ST/heat_mode)\" = 1 ] && [ -f $BR/scripts/seat-action.sh ] && $NEM service status autoseat.heat/apply | grep -q '|restart|running|'"
else
    echo "      (skipped: NEMESIS before 1.17.4 does not put the old version back; exit $rc)"
fi

echo "== Firmware and refusals"
wipe
stick f0507 "$NEW"; ( cd $W/f0507 && FAKE_PRODUCT=ECOKMC.USA.0000.V015.012.260507 FAKE_BUILD=eng.vmadmin.20260507.101010 /usr/bin/timeout 120 /system/bin/sh ./NEMESIS.sh >/dev/null 2>&1 )
check "260507 head unit -> installs" "tail -1 $W/f0507/$L | grep -q '^RESULT: PASS'"
wipe
stick wrong "$NEW"; ( cd $W/wrong && FAKE_BUILD=other FAKE_PRODUCT=ECOKMC.USA.0000.V015.012.250101 /usr/bin/timeout 60 /system/bin/sh ./NEMESIS.sh >/dev/null 2>&1 )
check "other firmware (250101) -> FAIL, nothing changed" "grep -q 'RESULT: FAIL - unsupported head-unit firmware' $W/wrong/$L && ! $NEM pkg-list | grep -q '^autoseat.heat|'"
stick nozip "$NEW"; unlink $W/nozip/autoseat.heat-3.4.1.zip; run nozip
check "ZIP missing -> FAIL" "grep -q 'RESULT: FAIL - ./autoseat.heat-3.4.1.zip is not on the USB root' $W/nozip/$L"

echo "== Uninstall"
wipe; stick u "$NEW"; run u
$HELPER save 1 59 1 3 0 0 1 67 3 0 0 1 59 40 20 1 2 3 0 1 2 0 1 1 1 75 85 95 1 2 3 0 0 1 >/dev/null
start_at "12-22 11:00:00.000" 31
$NEM uninstall autoseat.heat >/dev/null 2>&1; sleep 2
check "uninstall removes package and helper" "! $NEM pkg-list | grep -q '^autoseat.heat|' && [ ! -e $BR ]"
check "uninstall removes settings incl. step files, and run files" "[ ! -e $ST ] && [ ! -e /dev/seat-comfort ] && [ ! -e /data/nemesis/apps/autoseat.heat ]"
check "uninstall leaves no log reader running" "[ \$(pgrep -fc 'tail -n \+1 -f $F/events.txt') = 0 ]"
check "reinstall after uninstall: fresh defaults, One level" "run u; tail -1 $W/u/$L | grep -q '^RESULT: PASS' && [ \"\$(cat $ST/threshold_f)\" = 50 ] && [ ! -e $ST/heat_mode ]"

wipe
echo "RESULT: $pass passed, $fail failed"

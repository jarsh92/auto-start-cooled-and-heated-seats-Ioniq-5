#!/bin/bash
# Install tests for Auto Seat 3.1.3 with NEMESIS's own native code (built from
# hmg_nemesis source with Android property calls shimmed), under real mksh with
# toolbox-style mv and no printf. Written with Claude.
AS3=/home/claude/as313; V2=/home/claude/v2usb
W=$(mktemp -d); PROPS=$W/props.txt; F=/tmp/autoseat-fake
echo "ro.build.version.incremental=eng.vmadmin.20260903.161833" > "$PROPS"
echo "sys.boot_completed=1" >> "$PROPS"
echo "ro.build.product=ECOKMC.USA.0000.V015.012.260903" >> "$PROPS"
echo "ro.mobis.targetdir=/system/onebin/cvev_us" >> "$PROPS"
export FAKE_PROPS=$PROPS
NEM=/system/xbin/nemesis
ST=/data/nemesis/state/coldstart.heat
pass=0; fail=0
# The PC's own /usr/sbin/service would shadow the head unit's service command; move it aside.
if [ -e /usr/sbin/service ] && [ ! -e /usr/sbin/service.pc ]; then mv /usr/sbin/service /usr/sbin/service.pc; fi
trap '[ -e /usr/sbin/service.pc ] && mv /usr/sbin/service.pc /usr/sbin/service' EXIT
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
stick() { mkdir -p "$W/$1"; cp "$2"/* "$W/$1/"; }
run() { ( cd "$W/$1" && /usr/bin/timeout 120 /system/bin/sh ./NEMESIS.sh >/dev/null 2>&1 ); }
L=Auto-Seat-3.1.3-Install.log
wipe() {
    $NEM uninstall autoseat.heat >/dev/null 2>&1
    pkill -f "svc/auto-seat.sh" 2>/dev/null; pkill -f "tail -n \+1 -f $F/events.txt" 2>/dev/null; sleep 1
    python3 -I /home/claude/scripts/clear_dir.py /dev/seat-comfort "$ST" /tmp/fakepm
    rmdir /dev/seat-comfort/actuation.lock 2>/dev/null
    : > "$F/events.txt"; : > "$F/main.txt"; : > "$F/calls.log"
}
mkdir -p "$F"; wipe

echo "== Fresh install (your car tomorrow: no Auto Seat installed)"
stick fresh "$AS3/INSTALL-USB"; run fresh
check "install log ends RESULT: PASS" "tail -1 $W/fresh/$L | grep -q '^RESULT: PASS'"
check "package list shows 3.1" "$NEM pkg-list | grep -q '^autoseat.heat|.*|3.1.3|'"
check "service registered as restart and running" "$NEM service status autoseat.heat/apply | grep -q '|restart|running|'"
check "app installed in Android is the new 3.1 app" "cmp -s /tmp/fakepm/com.nemesis.coldstart.apk $AS3/package/app/auto-seat.apk"
check "app helper link created" "[ \"\$(cat /data/nemesis/apps/coldstart.heat/autoseat.heat.bridge)\" = autoseat.heat-bridge-v1 ]"
check "default settings seeded" "[ \"\$(cat $ST/threshold_f)\" = 50 ]"
check "no 'not found' errors in install log" "! grep -q 'not found\|inaccessible' $W/fresh/$L"
echo "   live check: a real start after install"
echo 60 > $ST/threshold_f; echo 2 > $ST/seat_drv
echo "11-29 07:00:00.000 I/ivi_welcome_ign_on( 1133): 1" >> $F/events.txt
echo "11-29 07:00:01.000 D/SplitScreenClimateView( 1343): setOutsideTempUIAdvanced::temp = 30.0 / tempunit = 2" >> $F/main.txt
sleep 5
check "installed service heats on a cold start" "grep -q 'call com.hkmc.micom.usm 213 i32 7' $F/calls.log && grep -q 'call com.hkmc.vr 16 i32 1' $F/calls.log"
check "run stick again -> updates in place, PASS" "run fresh; grep -q 'updating it in place' $W/fresh/$L && tail -1 $W/fresh/$L | grep -q '^RESULT: PASS'"
check "update kept your settings" "[ \"\$(cat $ST/threshold_f)\" = 60 ] && [ \"\$(cat $ST/seat_drv)\" = 2 ]"
check "only one log reader after the update" "[ \$(pgrep -fc 'tail -n \+1 -f $F/events.txt') = 1 ]"

echo "== Update from Auto Seat 2.0"
wipe
$NEM install $V2/autoseat.heat-2.0.zip >/dev/null 2>&1
check "2.0 installed first (background mode)" "$NEM pkg-list | grep -q '^autoseat.heat|.*|2.0|' && $NEM service list | grep -q '^autoseat.heat/apply|background|'"
echo 44 > $ST/threshold_f; echo 3 > $ST/seat_pass; echo 1 > $ST/cool_enabled
stick up "$AS3/INSTALL-USB"; run up
check "3.1 stick over 2.0 -> RESULT: PASS" "tail -1 $W/up/$L | grep -q '^RESULT: PASS'"
check "now 3.1, restart mode, running" "$NEM pkg-list | grep -q '^autoseat.heat|.*|3.1.3|' && $NEM service status autoseat.heat/apply | grep -q '|restart|running|'"
check "2.0 settings kept" "[ \"\$(cat $ST/threshold_f)\" = 44 ] && [ \"\$(cat $ST/seat_pass)\" = 3 ] && [ \"\$(cat $ST/cool_enabled)\" = 1 ]"

echo "== Update from 3.0.1 to 3.1, app signed with a different key (your car now)"
wipe
$NEM install /mnt/user-data/outputs/Auto-Seat-3.0.1/INSTALL-USB/autoseat.heat-3.0.1.zip >/dev/null 2>&1
check "3.0.1 installed first, with the old app" "$NEM pkg-list | grep -q '^autoseat.heat|.*|3.0.1|' && cmp -s /tmp/fakepm/com.nemesis.coldstart.apk /home/claude/cmp/b/app/auto-seat.apk"
echo 62 > $ST/threshold_f; echo 3 > $ST/seat_drv; echo 0 > $ST/seat_pass; echo 67 > $ST/cool_above_f; echo 3 > $ST/vent_drv
stick up31 "$AS3/INSTALL-USB"; run up31
check "3.1 stick over 3.0.1 -> RESULT: PASS" "tail -1 $W/up31/$L | grep -q '^RESULT: PASS' && grep -q 'updating it in place' $W/up31/$L"
check "now 3.1, restart mode, running" "$NEM pkg-list | grep -q '^autoseat.heat|.*|3.1.3|' && $NEM service status autoseat.heat/apply | grep -q '|restart|running|'"
check "old app replaced by the 3.1 app despite the new signing key" "cmp -s /tmp/fakepm/com.nemesis.coldstart.apk $AS3/package/app/auto-seat.apk"
check "your settings kept (62 / driver high / vent above 67)" "[ \"\$(cat $ST/threshold_f)\" = 62 ] && [ \"\$(cat $ST/seat_drv)\" = 3 ] && [ \"\$(cat $ST/cool_above_f)\" = 67 ]"
check "only one log reader after the update" "[ \$(pgrep -fc 'tail -n \+1 -f $F/events.txt') = 1 ]"
: > $F/calls.log
echo "11-29 16:22:05.070 I/ivi_welcome_ign_on( 1320): 1" >> $F/events.txt
echo "11-29 16:22:06.990 D/SplitScreenClimateView( 1535): setOutsideTempUIAdvanced::temp = -40.0 / tempunit = 2" >> $F/main.txt
sleep 3
echo "11-29 16:22:08.690 D/SplitScreenClimateView( 1535): setOutsideTempUIAdvanced::temp = 52.0 / tempunit = 2" >> $F/main.txt
sleep 4
check "updated service skips -40 and heats at 52F" "grep -q 'outside 52F' $ST/decisions.log && grep -q 'call com.hkmc.micom.usm 213 i32 8' $F/calls.log"

echo "== Update from 3.1.2 (what your car has now)"
wipe
$NEM install /mnt/user-data/outputs/Auto-Seat-3.1.2/INSTALL-USB/autoseat.heat-3.1.2.zip >/dev/null 2>&1
check "3.1.2 installed first" "$NEM pkg-list | grep -q '^autoseat.heat|.*|3.1.2|'"
echo 62 > $ST/threshold_f; echo 3 > $ST/seat_drv; echo 67 > $ST/cool_above_f
stick up312 "$AS3/INSTALL-USB"; run up312
check "3.1.3 stick over 3.1.2 -> RESULT: PASS" "tail -1 $W/up312/$L | grep -q '^RESULT: PASS'"
check "your settings kept over 3.1.2 -> 3.1.3" "[ \"\$(cat $ST/threshold_f)\" = 62 ] && [ \"\$(cat $ST/seat_drv)\" = 3 ] && [ \"\$(cat $ST/cool_above_f)\" = 67 ]"
check "install log shows firmware and model names" "grep -q 'Head unit firmware: ECOKMC.USA.0000.V015.012.260903' $W/up312/$L && grep -q 'Head unit model: /system/onebin/cvev_us' $W/up312/$L"
echo 55 > $ST/threshold_f
run up312
check "3.1.3 -> 3.1.3 update keeps settings (new uninstall cleanup does not run on update)" "[ \"\$(cat $ST/threshold_f)\" = 55 ] && tail -1 $W/up312/$L | grep -q '^RESULT: PASS'"

echo "== Firmware 260507"
wipe
sed -i 's/^ro.build.product=.*/ro.build.product=ECOKMC.USA.0000.V015.012.260507/; s/^ro.build.version.incremental=.*/ro.build.version.incremental=eng.vmadmin.20260507.101010/' "$PROPS"
stick f0507 "$AS3/INSTALL-USB"; ( cd $W/f0507 && FAKE_PRODUCT=ECOKMC.USA.0000.V015.012.260507 FAKE_BUILD=eng.vmadmin.20260507.101010 /usr/bin/timeout 120 /system/bin/sh ./NEMESIS.sh >/dev/null 2>&1 )
check "260507 head unit -> installs, RESULT: PASS" "tail -1 $W/f0507/$L | grep -q '^RESULT: PASS' && $NEM pkg-list | grep -q '^autoseat.heat|.*|3.1.3|'"
check "NEMESIS shows 260507 as fully compatible" "$NEM compat-check '*.260507,*.260903' any | grep -q 'compat=full'"
sed -i 's/^ro.build.product=.*/ro.build.product=ECOKMC.USA.0000.V015.012.260903/; s/^ro.build.version.incremental=.*/ro.build.version.incremental=eng.vmadmin.20260903.161833/' "$PROPS"
check "NEMESIS shows 260903 as fully compatible" "$NEM compat-check '*.260507,*.260903' any | grep -q 'compat=full'"

echo "== Refusals"
wipe
mkdir -p $W/oldpkg && printf '[nemesis]\nversion=1.1\nid=coldstart.heat\nname=Old\ntype=service\npackage-version=1.6\nshort-desc="old"\n' > $W/oldpkg/NEMESIS.data
( cd $W/oldpkg && python3 -I -c "import zipfile; z=zipfile.ZipFile('$W/old.zip','w'); z.write('NEMESIS.data'); z.close()" )
$NEM install $W/old.zip >/dev/null 2>&1
stick old "$AS3/INSTALL-USB"; run old
check "old coldstart.heat installed -> FAIL, nothing changed" "grep -q 'RESULT: FAIL - old package coldstart.heat' $W/old/$L && ! $NEM pkg-list | grep -q '^autoseat.heat|'"
$NEM uninstall coldstart.heat >/dev/null 2>&1
stick nozip "$AS3/INSTALL-USB"; unlink $W/nozip/autoseat.heat-3.1.3.zip; run nozip
check "ZIP missing -> FAIL" "grep -q 'RESULT: FAIL - ./autoseat.heat-3.1.3.zip is not on the USB root' $W/nozip/$L"
stick wrong "$AS3/INSTALL-USB"; ( cd $W/wrong && FAKE_BUILD=other FAKE_PRODUCT=ECOKMC.USA.0000.V015.012.250101 /usr/bin/timeout 60 /system/bin/sh ./NEMESIS.sh >/dev/null 2>&1 )
check "other firmware (250101) -> FAIL, nothing changed" "grep -q 'RESULT: FAIL - unsupported head-unit firmware' $W/wrong/$L && ! $NEM pkg-list | grep -q '^autoseat.heat|'"
sed -i 's/^ro.build.product=.*/ro.build.product=ECOKMC.USA.0000.V015.012.250101/; s/^ro.build.version.incremental=.*/ro.build.version.incremental=other/' "$PROPS"
check "other firmware via NEMESIS directly -> package's own check refuses" "( FAKE_BUILD=other FAKE_PRODUCT=ECOKMC.USA.0000.V015.012.250101 $NEM install $AS3/INSTALL-USB/autoseat.heat-3.1.3.zip >/dev/null 2>&1 ); ! $NEM pkg-list | grep -q '^autoseat.heat|'"
sed -i 's/^ro.build.product=.*/ro.build.product=ECOKMC.USA.0000.V015.012.260903/; s/^ro.build.version.incremental=.*/ro.build.version.incremental=eng.vmadmin.20260903.161833/' "$PROPS"
touch $F/missing-com.hkmc.vr
( FAKE_PRODUCT=ECOKMC.USA.0000.V015.012.260507 FAKE_BUILD=x $NEM install $AS3/INSTALL-USB/autoseat.heat-3.1.3.zip >/dev/null 2>&1 )
check "steering-wheel service missing -> refused, nothing installed" "! $NEM pkg-list | grep -q '^autoseat.heat|'"
rm -f $F/missing-com.hkmc.vr

echo "== Uninstall"
wipe; stick u "$AS3/INSTALL-USB"; run u
echo 61 > $ST/threshold_f
$NEM uninstall autoseat.heat >/dev/null 2>&1; sleep 2
check "uninstall removes package and helper link" "! $NEM pkg-list | grep -q '^autoseat.heat|' && [ ! -e /data/nemesis/apps/coldstart.heat ]"
check "uninstall leaves no log reader running" "[ \$(pgrep -fc 'tail -n \+1 -f $F/events.txt') = 0 ]"
check "uninstall removes settings and run files (unit back to how it was)" "[ ! -e $ST ] && [ ! -e /dev/seat-comfort ] && [ ! -e /data/nemesis/apps/autoseat.heat ]"
check "reinstall after uninstall works with fresh defaults" "run u; tail -1 $W/u/$L | grep -q '^RESULT: PASS' && [ \"\$(cat $ST/threshold_f)\" = 50 ]"

wipe
echo "RESULT: $pass passed, $fail failed"

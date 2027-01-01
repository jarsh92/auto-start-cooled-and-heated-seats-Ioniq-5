#!/system/bin/sh
# Auto Seat 3.4.1 installer (autoseat.heat). Written with Claude.
# Installs fresh, or updates an installed Auto Seat 2.0/3.0 in place. Settings
# in /data/nemesis/state/coldstart.heat are kept on update. Uninstalling through
# NEMESIS removes them (since 3.1.3). 3.4.1 shows temperatures in the car's own unit. Since 3.3.x there is passenger detection: the passenger seat turns on only
# when someone is seated and buckled (Settings, "Passenger seat on automatic").
export PATH=/data/nemesis/bin:/sbin:/vendor/bin:/system/sbin:/system/bin:/system/xbin
export LD_LIBRARY_PATH=/vendor/lib:/system/lib
NEM=/system/xbin/nemesis
ZIP=./autoseat.heat-3.4.1.zip
ID=autoseat.heat
STATE=/data/nemesis/state/coldstart.heat
fail() { echo "RESULT: FAIL - $*"; exit 1; }

echo 'Auto Seat 3.4.1 installer'
date '+%Y-%m-%d %H:%M:%S %z'
PRODUCT=$(getprop ro.build.product); BUILD=$(getprop ro.build.version.incremental)
echo "Head unit firmware: ${PRODUCT:-unknown}"
echo "Head unit build: $BUILD"
echo "Head unit model: $(getprop ro.mobis.targetdir)"
fw_ok=0
case "$PRODUCT" in *.260507|*.260903) fw_ok=1;; esac
[ "$BUILD" = eng.vmadmin.20260903.161833 ] && fw_ok=1
[ "$fw_ok" = 1 ] || fail 'unsupported head-unit firmware (Auto Seat supports 260507 and 260903); nothing changed'
[ "$(getprop sys.boot_completed)" = 1 ] || fail 'Android has not finished starting; wait a minute and run the stick again'
[ -f "$ZIP" ] || fail "$ZIP is not on the USB root"

rows=$("$NEM" pkg-list) || fail 'cannot read the installed package list'
for old in coldstart.heat auto-seat; do
    if echo "$rows" | grep -q "^$old|"; then
        fail "old package $old is installed. Uninstall it in NEMESIS My Packages first; nothing changed"
    fi
done
if echo "$rows" | grep -q "^$ID|"; then
    echo 'Auto Seat is installed; updating it in place (settings kept).'
    "$NEM" install --update "$ZIP"; rc=$?
else
    echo 'Auto Seat is not installed; installing.'
    "$NEM" install "$ZIP"; rc=$?
fi
echo "NEMESIS install exit code: $rc"
[ "$rc" = 0 ] || fail 'install did not complete; send this log and do not retry yet'

rows=$("$NEM" pkg-list) || fail 'cannot read the package list after install'
line=$(echo "$rows" | grep "^$ID|")
case "$line" in *'|3.4.1|'*) echo "Registered: $line" ;; *) fail "package list does not show Auto Seat 3.4.1: $line" ;; esac

path=$(pm path com.nemesis.coldstart 2>/dev/null)
case "$path" in package:/*) path=${path#package:} ;; *) fail 'the Auto Seat app is not installed in Android' ;; esac
cmp "$path" /data/nemesis/apps/$ID/app/auto-seat.apk >/dev/null 2>&1 || fail 'installed app does not match the package'
echo 'Auto Seat 3.4.1 app: installed (passenger detection; firmware 260507 / 260903)'
[ "$(cat /data/nemesis/apps/coldstart.heat/autoseat.heat.bridge 2>/dev/null)" = autoseat.heat-bridge-v1 ] || fail 'app helper link missing'

sleep 10
status=$("$NEM" service status $ID/apply 2>&1)
echo "Service: $status"
case "$status" in *'|restart|running|'*) ;; *) fail 'background service is not running in restart mode' ;; esac

echo '--- settings'
for key in enabled threshold_f wheel seat_drv seat_pass cool_enabled cool_above_f vent_drv vent_pass heat_mode vent_mode pass_mode car_unit; do
    echo "$key=$(cat "$STATE/$key" 2>/dev/null)"
done
echo '--- first decision log lines'
if [ -s "$STATE/decisions.log" ]; then
    n=0
    while IFS= read -r l && [ "$n" -lt 8 ]; do echo "$l"; n=$((n + 1)); done < "$STATE/decisions.log"
else
    echo '(none yet)'
fi
echo 'RESULT: PASS - Auto Seat 3.4.1 installed, app present, service running.'
exit 0

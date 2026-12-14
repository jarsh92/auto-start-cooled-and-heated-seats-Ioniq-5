#!/system/bin/sh
# Auto Seat preinstall check. Written with Claude.
# Installs only on firmware where Auto Seat's seat and wheel commands are confirmed
# to be the same: 260507 and 260903. 260507 has more than one variant, so the check
# uses the firmware name NEMESIS uses for compatibility (ro.build.product), not
# one exact build. Anything else is refused and nothing changes.
export PATH=/sbin:/vendor/bin:/system/sbin:/system/bin:/system/xbin
PRODUCT=$(getprop ro.build.product)
BUILD=$(getprop ro.build.version.incremental)
ok=0
case "$PRODUCT" in *.260507|*.260903) ok=1;; esac
# The developer's own verified 260903 unit, in case its firmware name differs.
[ "$BUILD" = eng.vmadmin.20260903.161833 ] && ok=1
if [ "$ok" != 1 ]; then
    echo "Unsupported head-unit firmware: ${PRODUCT:-unknown} (${BUILD:-unknown})"
    echo "Auto Seat supports firmware 260507 and 260903, where its seat commands are confirmed."
    exit 1
fi
# The seat and steering-wheel services must exist on this unit.
for s in com.hkmc.micom.usm com.hkmc.vr; do
    case "$(service check "$s" 2>/dev/null)" in
        *": found"*) ;;
        *) echo "Seat or wheel service missing on this head unit: $s"; exit 1;;
    esac
done
# The immutable APK needs a compatibility helper at this path.
# Refuse an unregistered legacy tree rather than overwrite it.
LEGACY=/data/nemesis/apps/coldstart.heat
if [ -e "$LEGACY" ] || [ -L "$LEGACY" ]; then
    echo "Old Auto Seat package or helper directory still exists. Uninstall it through NEMESIS first; do not delete it manually."
    exit 1
fi
exit 0

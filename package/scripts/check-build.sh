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
# 3.2.0: Auto Seat's own helper (marked autoseat.heat-bridge-v1, holding only
# scripts/seat-action.sh) is accepted, so a reinstall after an interrupted update,
# such as NEMESIS 1.17.4 putting the old version back after a power loss, still works.
LEGACY=/data/nemesis/apps/coldstart.heat
own_bridge() {
    [ -d "$LEGACY" ] && [ ! -L "$LEGACY" ] || return 1
    [ ! -L "$LEGACY/autoseat.heat.bridge" ] || return 1
    [ "$(cat "$LEGACY/autoseat.heat.bridge" 2>/dev/null)" = autoseat.heat-bridge-v1 ] || return 1
    [ ! -e "$LEGACY/NEMESIS.data" ] && [ ! -L "$LEGACY/NEMESIS.data" ] || return 1
    for entry in "$LEGACY"/* "$LEGACY"/.[!.]* "$LEGACY"/..?*; do
        [ -e "$entry" ] || [ -L "$entry" ] || continue
        case "$entry" in "$LEGACY/scripts"|"$LEGACY/autoseat.heat.bridge") ;; *) return 1;; esac
    done
    if [ -e "$LEGACY/scripts" ] || [ -L "$LEGACY/scripts" ]; then
        [ -d "$LEGACY/scripts" ] && [ ! -L "$LEGACY/scripts" ] || return 1
        for entry in "$LEGACY/scripts"/* "$LEGACY/scripts"/.[!.]* "$LEGACY/scripts"/..?*; do
            [ -e "$entry" ] || [ -L "$entry" ] || continue
            [ "$entry" = "$LEGACY/scripts/seat-action.sh" ] && [ -f "$entry" ] && [ ! -L "$entry" ] || return 1
        done
    fi
    return 0
}
if [ -e "$LEGACY" ] || [ -L "$LEGACY" ]; then
    if own_bridge; then
        echo "Auto Seat's own app helper is already present; it will be refreshed."
        exit 0
    fi
    echo "Old Auto Seat package or helper directory still exists. Uninstall it through NEMESIS first; do not delete it manually."
    exit 1
fi
exit 0

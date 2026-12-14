#!/system/bin/sh
# Auto Seat postuninstall. Written with Claude.
# NEMESIS runs this hook after both an uninstall and an update:
#  - uninstall: it copies this script to /data/local/tmp/nemesis/ and runs the copy
#  - update:    it runs this script where it is, inside /data/nemesis/apps/autoseat.heat
# On uninstall we remove Auto Seat's settings and run files, so the head unit is back
# to how it was. On update we keep them, so your settings carry over.
export PATH=/data/nemesis/bin:/sbin:/vendor/bin:/system/sbin:/system/bin:/system/xbin
case "$0" in
    /data/nemesis/apps/*) echo "Auto Seat update: settings kept"; exit 0;;
esac
# Plain rm/rmdir one entry at a time (works with the head unit's basic tools).
# These folders hold only files and lock folders, never deeper trees.
clear_dir() {
    _d=$1
    [ -L "$_d" ] && { rm "$_d"; return; }
    [ -d "$_d" ] || return 0
    for _e in "$_d"/* "$_d"/.[!.]* "$_d"/..?*; do
        [ -e "$_e" ] || [ -L "$_e" ] || continue
        if [ -d "$_e" ] && [ ! -L "$_e" ]; then rmdir "$_e"; else rm "$_e"; fi
    done
    rmdir "$_d"
}
clear_dir /data/nemesis/state/coldstart.heat
clear_dir /dev/seat-comfort
if [ -e /data/nemesis/state/coldstart.heat ] || [ -e /dev/seat-comfort ]; then
    echo "Auto Seat uninstalled; some settings files could not be removed"
else
    echo "Auto Seat uninstalled: settings and run files removed"
fi
exit 0

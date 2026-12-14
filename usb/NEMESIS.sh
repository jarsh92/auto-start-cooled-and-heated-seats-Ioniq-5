#!/system/bin/sh
# Auto Seat 3.1.3 USB installer. NEMESIS runs this from the USB root.
case "$0" in */*) cd "${0%/*}" || exit 1 ;; esac
LOG=./Auto-Seat-3.1.3-Install.log
if ! ( : > "$LOG" ); then
    echo 'Cannot write the install log to USB.'
    exit 1
fi
/system/bin/sh ./install.sh >> "$LOG" 2>&1
rc=$?
sync
echo 'Auto Seat 3.1.3 installer finished. Bring back Auto-Seat-3.1.3-Install.log.'
exit "$rc"

PC tests for Auto Seat 3.0 (Linux, run as root in a throwaway container). Written with Claude.

Setup: apt install mksh. Build NEMESIS from "NEMESIS Source/native" with the shim:
  gcc -D_GNU_SOURCE -Ishim -I<native> -o nemesis <native>/*.c -lz   (except host-only files if any)
Install it as /system/xbin/nemesis. Link /system/bin/sh to mksh. Put fake/logcat, fake/service,
fake/pm, fake/getprop, fake/rm in /system/bin, fake/toolbox-mv as /system/bin/mv, and link only
cat cp date grep mkdir rmdir sleep sync cmp id chmod dd ln from the host (no printf, tail, wc, awk).
Copy fake/service and fake/logcat to /data/nemesis/bin too, and move the host's /usr/sbin/service
aside, because /sbin comes first on the head-unit PATH.

run-tests.sh          service behaviour, 20 checks, using real 2026-11-28 car log lines
run-install-tests.sh  install/update/refuse/uninstall with NEMESIS's own code, 20 checks

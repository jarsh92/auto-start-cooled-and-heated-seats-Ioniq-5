#!/bin/bash
# Head-unit stand-in for Auto Seat PC tests (throwaway container, root). Written with Claude.
# Usage: setup-hu.sh <nemesis-binary> <pc-tests-dir>
set -e
NEMBIN=$1; PT=$2
mkdir -p /system/bin /system/xbin /system/sbin /vendor/bin /data/nemesis/bin /data/local/tmp /oem_data
ln -sf /usr/bin/mksh /system/bin/sh
for t in getprop logcat service pm rm; do install -m 755 "$PT/fake/$t" /system/bin/$t; done
install -m 755 "$PT/fake/toolbox-mv" /system/bin/mv
for t in cat cp date grep mkdir rmdir sleep sync cmp id chmod dd ln; do ln -sf "$(command -v $t)" /system/bin/$t; done
install -m 755 "$PT/fake/service" /data/nemesis/bin/service
install -m 755 "$PT/fake/logcat" /data/nemesis/bin/logcat
install -m 755 "$NEMBIN" /system/xbin/nemesis
mkdir -p /tmp/autoseat-fake
echo "head unit stand-in ready: $(/system/xbin/nemesis version 2>/dev/null || /system/xbin/nemesis --version 2>/dev/null | head -1)"

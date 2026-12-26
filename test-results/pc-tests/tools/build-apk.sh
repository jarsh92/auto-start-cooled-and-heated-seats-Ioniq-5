#!/bin/bash
# Build the Auto Seat app APK from source. Written with Claude.
# Usage: build-apk.sh <app-source-dir> <keys-dir> <out.apk>
# Same toolchain as 3.1.x: Android build-tools 30.0.3 (aapt, dx), android-19 platform,
# Java 7 bytecode, DEX 035, signed v1 + v2 with Auto Seat's own key.
set -euo pipefail
SRC=$1; KEYS=$2; OUT=$3
BT=/opt/android/android-11
JAR=/opt/android/android-4.4.2/android.jar
W=$(mktemp -d)
mkdir -p "$W/gen" "$W/classes"
"$BT/aapt" package -f -m -J "$W/gen" -M "$SRC/AndroidManifest.xml" -S "$SRC/res" -I "$JAR" -F "$W/unsigned.apk"
javac -nowarn -Xlint:-options -source 8 -target 8 -encoding UTF-8 -bootclasspath "$JAR" \
      -d "$W/classes" $(find "$SRC/src" "$W/gen" -name '*.java')
"$BT/dx" --dex --min-sdk-version=19 --output="$W/classes.dex" "$W/classes"
( cd "$W" && zip -q -X unsigned.apk classes.dex )
"$BT/zipalign" -f 4 "$W/unsigned.apk" "$W/aligned.apk"
PASS=$(tr -d '\r\n' < "$KEYS/auto-seat-signing-password.txt")
"$BT/apksigner" sign --ks "$KEYS/auto-seat-release.jks" --ks-key-alias autoseat \
    --ks-pass "pass:$PASS" --key-pass "pass:$PASS" --v1-signing-enabled true --v2-signing-enabled true \
    --min-sdk-version 19 --out "$OUT" "$W/aligned.apk"
"$BT/apksigner" verify --min-sdk-version 19 "$OUT"
rm -rf "$W"
echo "built $OUT"

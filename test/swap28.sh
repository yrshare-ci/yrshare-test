#!/usr/bin/env bash
# Android 9 only: the receiver must never try to host, and must say who does.
set -u
OUT=out
mkdir -p "$OUT"
adb wait-for-device
adb install -r app/YRShare.apk | tee -a "$OUT/steps.txt"
adb logcat -c
adb shell am start -n com.yr.share/.ReceiveActivity > /dev/null 2>&1
sleep 8
adb exec-out screencap -p > "$OUT/swap.png"
adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
adb pull /sdcard/ui.xml "$OUT/ui.xml" > /dev/null 2>&1 || true
adb logcat -d > "$OUT/logcat.txt" || true
grep -E "FATAL EXCEPTION|ANR in com.yr.share" "$OUT/logcat.txt" > "$OUT/crash.txt" || true
if [ -s "$OUT/crash.txt" ]; then echo "CRASH"; exit 1; fi
if grep -q "يشغّل شبكة" "$OUT/ui.xml" 2>/dev/null; then echo "swap screen shown"; else echo "swap screen NOT found"; fi

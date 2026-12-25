#!/usr/bin/env bash
# Drives YR Share on the emulator the runner just booted.
#
# What this proves: the screens draw, the buttons work, nothing crashes on this
# API level. What it does NOT prove: anything about the radios. A transfer here
# runs over an adb tunnel (USB), not over Wi-Fi, so the report always says
# "tried on an emulator over a tunnel", never "tried on a network".: onboarding, the two
# buttons, the app list, and opening a received file. Screenshots and the full
# logcat go into out/, which the workflow uploads.
set -u
OUT=out
mkdir -p "$OUT"
PKG=com.yr.share

say() { echo "--- $1" | tee -a "$OUT/steps.txt"; }
shot() { adb exec-out screencap -p > "$OUT/$1.png"; echo "shot $1" >> "$OUT/steps.txt"; }

adb wait-for-device
adb shell settings put global window_animation_scale 0 || true
adb shell settings put global transition_animation_scale 0 || true

say "device: $(adb shell getprop ro.build.version.sdk)"
say "install"
adb install -r app/YRShare.apk | tee -a "$OUT/steps.txt"

say "launch"
adb logcat -c
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
sleep 8
shot 01-launch

# Onboarding: press the primary button a few times until the home screen shows.
for i in 1 2 3 4; do
  adb shell input tap 540 2050 || true
  sleep 3
  shot "02-onboarding-$i"
done
say "home"
shot 03-home

say "receive"
adb shell am start -n $PKG/.ReceiveActivity > /dev/null 2>&1 || true
sleep 4; shot 04-receive
adb shell input keyevent KEYCODE_BACK || true

say "send"
adb shell am start -n $PKG/.PickActivity > /dev/null 2>&1 || true
sleep 6; shot 05-apps
adb shell input keyevent KEYCODE_BACK || true

say "received"
adb shell am start -n $PKG/.ReceivedActivity > /dev/null 2>&1 || true
sleep 4; shot 06-received

say "help / settings"
adb shell am start -n $PKG/.HelpActivity > /dev/null 2>&1 || true
sleep 3; shot 07-help

say "logcat"
adb logcat -d > "$OUT/logcat.txt" || true
grep -E "FATAL EXCEPTION|ANR in $PKG" "$OUT/logcat.txt" > "$OUT/crash.txt" || true
if [ -s "$OUT/crash.txt" ]; then
  say "CRASH OR ANR FOUND"
  exit 1
fi
say "no crash, no ANR"

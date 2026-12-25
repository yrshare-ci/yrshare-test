#!/usr/bin/env bash
# Android 9: the receiver must never try to host a network, and must say who does.
# Drives the app the way a person does - launcher, taps on the screen text - because
# the app's own activities are not exported, so `am start` is refused by the system.
set -uo pipefail
OUT=out; mkdir -p "$OUT"
PKG=com.yr.share
say(){ echo "[$(date -u +%H:%M:%S)] $*" | tee -a "$OUT/run.log"; }
shot(){ adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; say "shot $1"; }
ui(){ python3 test/ui.py "$@"; }
allow_dialogs(){
  local i w t hit
  for i in 1 2 3; do
    t=$(ui texts 2>/dev/null); hit=0
    # The system dialog shouts its buttons on Android 9: ALLOW, not Allow.
    for w in "ALLOW" "Allow" "While using the app" "Only this time" "OK" "السماح" "أثناء استخدام التطبيق" "موافق"; do
      if echo "$t" | grep -qi "$w"; then ui tap-text "$w" >/dev/null 2>&1 && hit=1 && sleep 3; fi
    done
    [ "$hit" = 0 ] && break
  done
}
poll_for(){ local sub="$1" to="$2" lab="$3" end i; end=$(( $(date +%s) + to )); i=0
  while [ "$(date +%s)" -lt "$end" ]; do
    if ui has-text "$sub" >/dev/null 2>&1; then say "seen '$sub' ($lab)"; return 0; fi
    allow_dialogs; i=$((i+1)); sleep 5; done
  say "timeout waiting for '$sub' ($lab)"; return 1; }

say "=== device ==="
adb wait-for-device
say "android $(adb shell getprop ro.build.version.sdk | tr -d '\r') - $(adb shell getprop ro.product.model | tr -d '\r')"
adb install -r app/YRShare.apk | tee -a "$OUT/run.log"
adb logcat -c
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 8; shot 01-launch; allow_dialogs
for i in 1 2 3 4; do
  ui has-text "استلام" >/dev/null 2>&1 && break
  ui tap-id "fr_allow" >/dev/null 2>&1 || true
  sleep 4; allow_dialogs
  ui tap-text "استلام" >/dev/null 2>&1 && break
  ui tap-id "fr_allow" >/dev/null 2>&1 || true
  sleep 3
done
shot 02-home; ui texts > "$OUT/home.txt" 2>&1
say "=== receive ==="
ui tap-text "استلام" >/dev/null 2>&1 || say "receive button not found"
sleep 6; allow_dialogs
shot 03-receive; ui texts > "$OUT/receive.txt" 2>&1
say "=== checks ==="
if ui has-text "التليفون ده مش قادر يشغّل شبكة" >/dev/null 2>&1; then say "PASS: the screen says this phone cannot host"; else say "FAIL: the cannot-host line is missing"; fi
if ui has-text "التليفون التاني هو اللي يستضيف" >/dev/null 2>&1; then say "PASS: the status names the other phone as the host"; else say "FAIL: the swap-host status is missing"; fi
if ui has-text "شغّل الهوت سبوت من التليفون التاني" >/dev/null 2>&1; then say "PASS: the one instruction is on screen"; else say "FAIL: the instruction is missing"; fi
adb logcat -d > "$OUT/logcat.txt" || true
grep -E "FATAL EXCEPTION|ANR in $PKG" "$OUT/logcat.txt" > "$OUT/crash.txt" || true
if [ -s "$OUT/crash.txt" ]; then say "FAIL: crash or ANR"; exit 1; fi
say "PASS: no crash, no ANR"

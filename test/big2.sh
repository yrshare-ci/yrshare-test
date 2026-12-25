#!/usr/bin/env bash
# 500 MB attempt 2: keep dialogs out of the way, verify window focus before every tap.
set -uo pipefail
OUT=out; mkdir -p "$OUT"; PKG=com.yr.share
say(){ echo "[$(date -u +%H:%M:%S)] $*" | tee -a "$OUT/run.log"; }
shot(){ adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; say "shot $1"; }
ui(){ python3 test/ui.py "$@"; }
focus(){ adb shell dumpsys window 2>/dev/null | grep -E "mCurrentFocus|mFocusedApp" | tr -d '\r' | head -2; }
st(){ ui texts 2>/dev/null | grep "st_status" | head -1; }
clear_dialogs(){
  local t
  t=$(ui texts 2>/dev/null)
  if echo "$t" | grep -q "isn't responding\|aerr_wait\|Close app"; then
    say "ANR dialog present, dismissing"
    adb shell input tap 540 1249 >/dev/null 2>&1   # Wait
    sleep 2
    adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1
    sleep 1
  fi
}
say "=== device ==="
adb wait-for-device; adb root >/dev/null 2>&1; sleep 3; adb wait-for-device
{ echo "model: $(adb shell getprop ro.product.model | tr -d '\r')"; echo "release: $(adb shell getprop ro.build.version.release | tr -d '\r')"; echo "sdk: $(adb shell getprop ro.build.version.sdk | tr -d '\r')"; } | tee "$OUT/device.txt"
adb shell settings put secure anr_show_background 0 >/dev/null 2>&1
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb shell settings put system screen_off_timeout 3600000 >/dev/null 2>&1
adb install -r -g app/YRShare.apk 2>&1 | tee "$OUT/install.txt"
for p in ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION CAMERA READ_EXTERNAL_STORAGE WRITE_EXTERNAL_STORAGE; do adb shell pm grant $PKG android.permission.$p >/dev/null 2>&1; done
adb logcat -c >/dev/null 2>&1 || true
adb shell am start -n $PKG/.SelfTestActivity >/dev/null 2>&1
say "self test opened"; sleep 8; clear_dialogs; focus | tee -a "$OUT/run.log"; shot "q1-open"; ui texts > "$OUT/q1-open.txt" 2>&1
for i in $(seq 1 40); do sleep 10; L=$(st); echo "wait $i: $L" >> "$OUT/q1-wait.log"; echo "$L" | grep -q "نجح" && break; done
say "five-type: $(st)"; shot "q2-five"; ui texts > "$OUT/q2-five.txt" 2>&1
for try in 1 2 3; do
  clear_dialogs
  F=$(focus); echo "attempt $try focus: $F" | tee -a "$OUT/run.log"
  B=$(grep "st_big" "$OUT/q2-five.txt" | head -1)
  echo "attempt $try button: $B" >> "$OUT/run.log"
  adb shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1
  ui tap-id st_big >> "$OUT/tap-big.txt" 2>&1 || true
  sleep 15; clear_dialogs
  NOW=$(st); echo "attempt $try status: $NOW" >> "$OUT/tap-big.txt"
  if [ -n "$NOW" ] && [ "$NOW" != "$(grep -m1 'five-type:' "$OUT/run.log" | sed 's/.*five-type: //')" ]; then say "status changed on attempt $try"; break; fi
done
for i in $(seq 1 45); do
  sleep 10; L=$(st); echo "big $i: $L" >> "$OUT/q3-big-wait.log"
  case "$L" in *"ميجا"*) if echo "$L" | grep -q "ثانية"; then say "big finished at $i"; break; fi;; esac
  if [ $((i % 6)) = 0 ]; then shot "q3-big-$i"; fi
done
sleep 4; clear_dialogs; shot "q4-big-result"; ui texts > "$OUT/q4-big-result.txt" 2>&1
adb shell input swipe 540 1700 540 800 300 >/dev/null 2>&1; sleep 2; ui texts > "$OUT/q4-big-result-b.txt" 2>&1
adb logcat -d -v time > "$OUT/logcat.txt" 2>/dev/null
grep -iE "yr.share|selftest|big|hotspot" "$OUT/logcat.txt" | tail -500 > "$OUT/logcat-yrshare.txt"
ls -la "$OUT" | tail -15
say "=== done ==="

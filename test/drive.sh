#!/usr/bin/env bash
# Drives the YR Share APK on a fresh Android emulator and records evidence.
set -uo pipefail
OUT=out; mkdir -p "$OUT"
PKG=com.yr.share
say(){ echo "[$(date -u +%H:%M:%S)] $*" | tee -a "$OUT/run.log"; }
shot(){ adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; say "shot $1"; }
ui(){ python3 test/ui.py "$@"; }
snap(){ ui texts > "$OUT/$1.txt" 2>&1; say "ui-dump $1 ($(wc -l < "$OUT/$1.txt") lines)"; }
snapfull(){ snap "$1-a"; adb shell input swipe 540 1700 540 700 300 >/dev/null 2>&1; sleep 2; snap "$1-b"; adb shell input swipe 540 1700 540 700 300 >/dev/null 2>&1; sleep 2; snap "$1-c"; }
allow_dialogs(){
  local i w t
  for i in 1 2 3; do
    t=$(ui texts 2>/dev/null)
    hit=0
    for w in "While using the app" "Only this time" "Allow" "OK" "السماح" "أثناء استخدام التطبيق" "موافق"; do
      if echo "$t" | grep -q "$w"; then ui tap-text "$w" >/dev/null 2>&1 && hit=1 && sleep 2; fi
    done
    [ "$hit" = 0 ] && break
  done
}
poll_for(){ # substr timeout_seconds label
  local sub lab end i
  sub="$1"; local to="$2"; lab="$3"
  end=$(( $(date +%s) + to )); i=0
  while [ "$(date +%s)" -lt "$end" ]; do
    if ui has-text "$sub" >/dev/null 2>&1; then say "seen '$sub' ($lab)"; return 0; fi
    allow_dialogs
    i=$((i+1)); if [ $((i % 4)) = 0 ]; then shot "poll-$lab-$i"; fi
    sleep 15
  done
  say "timeout waiting for '$sub' ($lab)"; return 1
}

say "=== device ==="
adb wait-for-device
adb root >/dev/null 2>&1 || true
sleep 3; adb wait-for-device
{ echo "model: $(adb shell getprop ro.product.model | tr -d '\r')"
  echo "brand: $(adb shell getprop ro.product.brand | tr -d '\r')"
  echo "release: $(adb shell getprop ro.build.version.release | tr -d '\r')"
  echo "sdk: $(adb shell getprop ro.build.version.sdk | tr -d '\r')"
  echo "abi: $(adb shell getprop ro.product.cpu.abi | tr -d '\r')"
  echo "fingerprint: $(adb shell getprop ro.build.fingerprint | tr -d '\r')"
  echo "locale: $(adb shell getprop persist.sys.locale | tr -d '\r')"
  echo "screen: $(adb shell wm size | tr -d '\r')"
} | tee "$OUT/device.txt"
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
adb shell settings put global transition_animation_scale 0 >/dev/null 2>&1
adb shell settings put global animator_duration_scale 0 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb shell settings put system screen_off_timeout 3600000 >/dev/null 2>&1
adb logcat -c >/dev/null 2>&1 || true
shot "00-boot"

say "=== install ==="
adb uninstall $PKG >/dev/null 2>&1 || true
adb install -r -g app/YRShare.apk 2>&1 | tee "$OUT/install.txt"
adb shell pm list packages | grep -i yr.share | tee -a "$OUT/install.txt"
adb shell dumpsys package $PKG | grep -E "versionName|versionCode|firstInstallTime" | tee -a "$OUT/install.txt"
for p in ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION CAMERA READ_EXTERNAL_STORAGE WRITE_EXTERNAL_STORAGE POST_NOTIFICATIONS READ_MEDIA_IMAGES READ_MEDIA_VIDEO READ_MEDIA_AUDIO NEARBY_WIFI_DEVICES; do
  adb shell pm grant $PKG android.permission.$p >/dev/null 2>&1 && say "granted $p"
done
adb shell dumpsys package $PKG | grep -A2 "runtime permissions" | head -20 >> "$OUT/install.txt"

say "=== main screen (Arabic RTL) ==="
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 8; allow_dialogs; shot "01-main-arabic"; snap "01-main-arabic"
adb shell dumpsys activity activities | grep -E "mResumedActivity" | head -2 | tee -a "$OUT/run.log"

say "=== receive screen ==="
adb shell am start -n $PKG/.ReceiveActivity >/dev/null 2>&1
sleep 10; allow_dialogs; shot "02-receive"; snap "02-receive"
adb shell dumpsys activity activities | grep -E "mResumedActivity" | head -2 | tee -a "$OUT/run.log"

say "=== app list (send app) ==="
adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1; sleep 5
ui tap-id btn_send >/dev/null 2>&1 || ui tap-text "إرسال" >/dev/null 2>&1
sleep 6; allow_dialogs; shot "03-pick"; snap "03-pick"
for w in "تطبيق" "تطبيقات" "Apps" "التطبيقات"; do ui tap-text "$w" >/dev/null 2>&1 && break; done
sleep 8; allow_dialogs; shot "04-applist"; snap "04-applist"
adb shell dumpsys activity activities | grep -E "mResumedActivity" | head -2 | tee -a "$OUT/run.log"

say "=== language toggle / RTL ==="
adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1; sleep 5
ui tap-id btn_lang >/dev/null 2>&1
sleep 4; shot "05-language-en"; snap "05-language-en"
ui tap-id btn_lang >/dev/null 2>&1
sleep 4; shot "06-language-ar"; snap "06-language-ar"

say "=== built-in self test: five file types ==="
adb shell am start -n $PKG/.SelfTestActivity 2>&1 | tee "$OUT/selftest-start.txt"
sleep 8; allow_dialogs; shot "10-selftest-open"; snap "10-selftest-open"
poll_for "نجح" 900 five || true
sleep 3; shot "11-five-result"; snapfull "11-five-result"
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml "$OUT/11-five-result.xml" >/dev/null 2>&1
adb logcat -d -v time > "$OUT/logcat-five.txt" 2>/dev/null

say "=== built-in self test: 500 MB transfer ==="
BEFORE=$(grep "st_status" "$OUT/11-five-result-a.txt" | head -1)
for try in 1 2 3 4; do
  adb shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1
  sleep 2
  ui tap-id st_big >/dev/null 2>&1 || ui tap-text "500" >/dev/null 2>&1 || true
  say "tapped big test (attempt $try)"
  sleep 12; allow_dialogs
  NOW=$(ui texts 2>/dev/null | grep "st_status" | head -1)
  echo "attempt $try status: $NOW" >> "$OUT/big-taps.log"
  if [ "$NOW" != "$BEFORE" ]; then say "big test started"; break; fi
done
shot "20-big-running"; snap "20-big-running"
BASELINE=$(grep "st_status" "$OUT/11-five-result-a.txt" 2>/dev/null | head -1)
say "status baseline: $BASELINE"
for i in $(seq 1 40); do
  sleep 20
  allow_dialogs
  ui texts > "$OUT/big-poll.txt" 2>&1
  LINE=$(grep "st_status" "$OUT/big-poll.txt" | head -1)
  echo "poll $i: $LINE" >> "$OUT/big-polls.log"
  if [ -n "$LINE" ] && [ "$LINE" != "$BASELINE" ] && echo "$LINE" | grep -q "ثانية"; then
     say "big test finished at poll $i"; break
  fi
  if [ $((i % 4)) = 0 ]; then shot "poll-big-$i"; cp "$OUT/big-poll.txt" "$OUT/poll-big-$i.txt"; fi
done
sleep 5; shot "21-big-result"; snapfull "21-big-result"
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml "$OUT/21-big-result.xml" >/dev/null 2>&1

say "=== collect ==="
ui texts > "$OUT/final-ui.txt" 2>&1
adb logcat -d -v time > "$OUT/logcat.txt" 2>/dev/null
grep -i "yr.share\|selftest\|AndroidRuntime\|FATAL" "$OUT/logcat.txt" | tail -600 > "$OUT/logcat-yrshare.txt"
adb pull /sdcard/Android/data/$PKG/files "$OUT/appfiles" >/dev/null 2>&1
adb pull "/sdcard/Download/YR Share" "$OUT/downloads-folder" >/dev/null 2>&1
ls -la "$OUT" | tee -a "$OUT/run.log"
say "=== done ==="

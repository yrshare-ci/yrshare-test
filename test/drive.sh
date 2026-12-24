#!/usr/bin/env bash
# Drives the YR Share APK on a fresh Android emulator and records evidence.
set -uo pipefail
OUT=out; mkdir -p "$OUT"
PKG=com.yr.share
say(){ echo "[$(date -u +%H:%M:%S)] $*" | tee -a "$OUT/run.log"; }
shot(){ adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; say "shot $1"; }
ui(){ python3 test/ui.py "$@"; }
snap(){ ui texts > "$OUT/$1.txt" 2>&1; say "ui-dump $1 ($(wc -l < "$OUT/$1.txt") lines)"; }
allow_dialogs(){
  for i in 1 2 3; do
    t=$(ui texts 2>/dev/null)
    hit=0
    for w in "While using the app" "Only this time" "Allow" "OK" "السماح" "أثناء استخدام التطبيق" "موافق" "السماح للتطبيق"; do
      if echo "$t" | grep -q "$w"; then ui tap-text "$w" >/dev/null 2>&1 && hit=1 && sleep 2; fi
    done
    [ "$hit" = 0 ] && break
  done
}
poll_for(){ # substr timeout_seconds label
  local sub="$1" to="$2" lab="$3" end=$(( $(date +%s) + to )) i=0
  while [ "$(date +%s)" -lt "$end" ]; do
    if ui has-text "$sub" >/dev/null 2>&1; then say "seen '$sub' for $lab"; return 0; fi
    allow_dialogs
    i=$((i+1)); [ $((i % 3)) = 0 ] && shot "poll-$lab-$i"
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
  echo "emulator: $(adb shell getprop ro.kernel.qemu | tr -d '\r')"
} | tee "$OUT/device.txt"
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
adb shell settings put global transition_animation_scale 0 >/dev/null 2>&1
adb shell settings put global animator_duration_scale 0 >/dev/null 2>&1
shot "00-boot"

say "=== install ==="
adb uninstall $PKG >/dev/null 2>&1 || true
adb install -r -g app/YRShare.apk 2>&1 | tee "$OUT/install.txt"
adb shell pm list packages | grep -i yr.share | tee -a "$OUT/install.txt"
adb shell dumpsys package $PKG | grep -E "versionName|versionCode|firstInstallTime" | tee -a "$OUT/install.txt"
for p in ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION CAMERA READ_EXTERNAL_STORAGE WRITE_EXTERNAL_STORAGE POST_NOTIFICATIONS READ_MEDIA_IMAGES READ_MEDIA_VIDEO READ_MEDIA_AUDIO NEARBY_WIFI_DEVICES; do
  adb shell pm grant $PKG android.permission.$p >/dev/null 2>&1 && say "granted $p"
done

say "=== main screen ==="
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 8; allow_dialogs; shot "01-main-arabic"; snap "01-main-arabic"
adb shell dumpsys activity activities | grep -E "mResumedActivity|topResumedActivity" | head -3 | tee -a "$OUT/run.log"

say "=== receive screen ==="
adb shell am start -n $PKG/.ReceiveActivity >/dev/null 2>&1
sleep 10; allow_dialogs; shot "02-receive"; snap "02-receive"
adb shell dumpsys activity activities | grep -E "mResumedActivity" | head -2 | tee -a "$OUT/run.log"

say "=== app list (send app) ==="
adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1; sleep 5
ui tap-id btn_send >/dev/null 2>&1 || ui tap-text "ابعت" >/dev/null 2>&1
sleep 6; allow_dialogs; shot "03-pick"; snap "03-pick"
for w in "تطبيق" "تطبيقات" "Apps" "التطبيقات"; do ui tap-text "$w" >/dev/null 2>&1 && break; done
sleep 8; allow_dialogs; shot "04-applist"; snap "04-applist"

say "=== language / RTL toggle ==="
adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1; sleep 5
ui tap-id btn_lang >/dev/null 2>&1 || ui tap-text "English" >/dev/null 2>&1
sleep 4; shot "05-language-2"; snap "05-language-2"
ui tap-id btn_lang >/dev/null 2>&1 || true
sleep 4; shot "06-language-1"; snap "06-language-1"

say "=== built-in self test ==="
adb shell am start -n $PKG/.SelfTestActivity 2>&1 | tee "$OUT/selftest-start.txt"
sleep 10; allow_dialogs; shot "10-selftest-open"; snap "10-selftest-open"
ui clickables > "$OUT/10-selftest-clickables.txt" 2>&1

# try to start the five-type run
for w in "ابدأ" "اختبر" "بدء" "جرّب" "Start" "Run" "5" "خمسة"; do
  if ui tap-text "$w" >/dev/null 2>&1; then say "tapped start control '$w'"; break; fi
done
sleep 5; allow_dialogs; shot "11-selftest-running"; snap "11-selftest-running"
poll_for "✔" 900 five-type || poll_for "sha256" 300 five-type-tail
shot "12-selftest-five-result"; snap "12-selftest-five-result"
adb shell dumpsys activity activities | grep -E "mResumedActivity" | head -2 | tee -a "$OUT/run.log"

say "=== 500 MB transfer ==="
for w in "500" "كبير" "MB" "نقل" "اختبر"; do
  if ui tap-text "$w" >/dev/null 2>&1; then say "tapped big-test control '$w'"; break; fi
done
sleep 10; allow_dialogs; shot "20-big-running"; snap "20-big-running"
poll_for "✔" 1800 big || poll_for "sha256" 300 big-tail
shot "21-big-result"; snap "21-big-result"

say "=== collect ==="
ui texts > "$OUT/final-ui.txt" 2>&1
adb logcat -d -v time > "$OUT/logcat.txt" 2>/dev/null
grep -i "yr.share\|selftest\|AndroidRuntime" "$OUT/logcat.txt" | tail -400 > "$OUT/logcat-yrshare.txt"
adb pull /sdcard/Android/data/$PKG/files "$OUT/appfiles" >/dev/null 2>&1
adb pull /sdcard/Download/"YR Share" "$OUT/downloads-folder" >/dev/null 2>&1
ls -la "$OUT" | tee -a "$OUT/run.log"
say "=== done ==="

#!/usr/bin/env bash
# Probe: does the 500 MB button react at all? Compares a tap on "rerun" with a tap on "500 MB".
set -uo pipefail
OUT=out; mkdir -p "$OUT"; PKG=com.yr.share
say(){ echo "[$(date -u +%H:%M:%S)] $*" | tee -a "$OUT/run.log"; }
shot(){ adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; say "shot $1"; }
ui(){ python3 test/ui.py "$@"; }
st(){ ui texts 2>/dev/null | grep "st_status" | head -1; }
say "=== device ==="
adb wait-for-device; adb root >/dev/null 2>&1; sleep 3; adb wait-for-device
{ echo "model: $(adb shell getprop ro.product.model | tr -d '\r')"; echo "release: $(adb shell getprop ro.build.version.release | tr -d '\r')"; echo "sdk: $(adb shell getprop ro.build.version.sdk | tr -d '\r')"; } | tee "$OUT/device.txt"
adb shell svc power stayon true >/dev/null 2>&1
adb shell settings put system screen_off_timeout 3600000 >/dev/null 2>&1
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
adb install -r -g app/YRShare.apk 2>&1 | tee "$OUT/install.txt"
for p in ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION CAMERA READ_EXTERNAL_STORAGE WRITE_EXTERNAL_STORAGE; do adb shell pm grant $PKG android.permission.$p >/dev/null 2>&1; done
adb logcat -c >/dev/null 2>&1 || true
( adb logcat -v time > "$OUT/logcat-live.txt" 2>/dev/null & echo $! > /tmp/logcat.pid ) 
adb shell am start -n $PKG/.SelfTestActivity >/dev/null 2>&1
say "self test opened"; sleep 8; shot "p1-open"; ui texts > "$OUT/p1-open.txt" 2>&1
for i in $(seq 1 40); do sleep 10; L=$(st); echo "wait $i: $L" >> "$OUT/p1-wait.log"; echo "$L" | grep -q "نجح" && break; done
say "five-type done: $(st)"; shot "p2-five"; ui texts > "$OUT/p2-five.txt" 2>&1
echo "--- st_big bounds:" >> "$OUT/run.log"; grep "st_big" "$OUT/p2-five.txt" >> "$OUT/run.log"
say "tap A: rerun button (st_run)"
ui tap-id st_run > "$OUT/tap-run.txt" 2>&1; sleep 12; echo "after rerun tap: $(st)" | tee -a "$OUT/run.log"; shot "p3-after-rerun"; ui texts > "$OUT/p3-after-rerun.txt" 2>&1
sleep 25; echo "after rerun 37s: $(st)" | tee -a "$OUT/run.log"
for i in $(seq 1 30); do sleep 10; L=$(st); echo "$L" | grep -q "نجح" && break; done
say "second five-type: $(st)"; shot "p4-second-five"; ui texts > "$OUT/p4-second-five.txt" 2>&1
say "tap B: 500 MB button (st_big)"
ui tap-id st_big > "$OUT/tap-big.txt" 2>&1; cat "$OUT/tap-big.txt" >> "$OUT/run.log"
for i in $(seq 1 60); do
  sleep 10; L=$(st); echo "big wait $i: $L" >> "$OUT/p5-big-wait.log"
  if [ -n "$L" ] && ! echo "$L" | grep -q "نجح ٥ من ٥ · نجح ٥ من ٥ · 19\|نجح ٥ من ٥ · نجح ٥ من ٥ · 3"; then say "status changed at $i"; break; fi
  if [ $((i % 6)) = 0 ]; then shot "p5-big-$i"; fi
done
say "big status now: $(st)"; shot "p6-big-result"; ui texts > "$OUT/p6-big-result.txt" 2>&1
sleep 5; ui texts > "$OUT/p6-big-result-b.txt" 2>&1
kill $(cat /tmp/logcat.pid) 2>/dev/null || true
adb logcat -d -v time > "$OUT/logcat.txt" 2>/dev/null
grep -iE "yr.share|selftest|hotspot|LocalOnly" "$OUT/logcat.txt" | tail -400 > "$OUT/logcat-yrshare.txt"
adb pull /sdcard/Android/data/$PKG/files "$OUT/appfiles" >/dev/null 2>&1
ls -la "$OUT" | tail -20
say "=== done ==="

#!/usr/bin/env bash
# The game as an Android app on a phone joined by USB, played by touches:  tests/android.sh        (BUILD=1 only builds)
# A debug build, signed with this machine's debug key: it says a script's error in the log, and lets its own save be read, which is the proof here.
# With more than one device joined, say which: ANDROID_SERIAL=… tests/android.sh
# Nothing is uploaded. No touch is sent unless the game is in front. The app is removed at the end, however it ends; a phone that has it already is left alone.
set -u
cd "$(dirname "$0")/.."
SCRATCH="${SCRATCH:-$(mktemp -d)}"; O="${PLAY_OUT:-$SCRATCH/android}"; mkdir -p "$O"; P=com.heydive.quadrillioncorn3d; A="$O/quadrillion-corn-3d.apk"; bad=0
if [ ! -f "$A" ] || [ "${REBUILD:-1}" = 1 ]; then
  H="$SCRATCH/android-home/godot"; mkdir -p "$H"; rm -f "$A"
  for d in export_templates keystores; do ln -sfn "$HOME/.local/share/godot/$d" "$H/$d"; done
  C="$(tests/godot_cfg.sh)"      # an import or an export that stops the adb server would cut this very test from its phone
  XDG_CONFIG_HOME="$C" XDG_DATA_HOME="$SCRATCH/android-home" timeout 180 godot --headless --path . --import >/dev/null 2>&1
  rm -rf .godot/exported      # (see tests/web.sh)
  XDG_CONFIG_HOME="$C" XDG_DATA_HOME="$SCRATCH/android-home" timeout 400 godot --headless --path . --export-debug "Android (debug)" "$A" >"$O/export.log" 2>&1
  if [ ! -f "$A" ] || grep -qE 'SCRIPT ERROR|^ERROR' "$O/export.log"; then grep -A2 ERROR "$O/export.log" | head; echo "android FAILED (no build)"; exit 1; fi
  echo "export: $(stat -c %s "$A") bytes"
fi
[ "${BUILD:-0}" = 1 ] && exit 0
ok() { if [ "$1" = 1 ]; then echo "ok $2"; else echo "FAIL $2"; bad=$((bad+1)); fi; }
is() { if "$@"; then echo 1; else echo 0; fi; }
focus() { adb shell dumpsys window | grep -m1 mCurrentFocus | grep -q "$P"; }
front() { for i in 1 2 3 4 5 6; do focus && return; sleep 2; done; shot 99_not_in_front; echo "FAIL the game is not in front: nothing is touched"; adb shell dumpsys window | grep -E "mCurrentFocus|mFocusedApp|isKeyguardShowing|mDreamingLockscreen"; adb shell pidof $P; adb logcat -d -s ActivityTaskManager:I ActivityManager:I AndroidRuntime:E godot:V | grep -iE "$P|FATAL|godot" | tail -15; echo "android FAILED"; exit 1; }
save() { adb shell run-as $P cat files/quadrillion-corn-3d_slot1.json >"$O/save.json" 2>/dev/null; python3 -I -c 'import json,sys
try: print(int(json.load(open(sys.argv[1]))["rules"][sys.argv[2]]))
except Exception: print(-1)' "$O/save.json" "$1"; }
shot() { adb exec-out screencap -p >"$O/$1.png"; }
open() { adb shell am start -n $P/com.godot.game.GodotAppLauncher 2>&1 | grep -iE "error|warning"; sleep "$1"; }
pace() { L=$(adb shell dumpsys SurfaceFlinger --list | grep -oE "SurfaceView\[$P[^ ]*\(BLAST\)#[0-9]+" | head -1); adb shell "dumpsys SurfaceFlinger --latency-clear '$L'"; "${@:2}"; adb shell "dumpsys SurfaceFlinger --latency '$L'" >"$O/latency.txt"
  python3 -I - "$O/latency.txt" "$1" <<'Q'
import sys
t=[int(r[1])/1e6 for r in (l.split() for l in open(sys.argv[1])) if len(r)==3 and 0<int(r[1])<9e18]; d=sorted(b-a for a,b in zip(t,t[1:]))
print('ANDROID %s: %s'%(sys.argv[2],'the last %d frames (the phone keeps no more, about a second), middle %.1f ms, 95th %.1f, longest %.1f'%(len(d),d[len(d)//2],d[int(len(d)*.95)],d[-1]) if d else 'no frame times'))
Q
}
if [ -z "${ANDROID_SERIAL:-}" ] && [ "$(adb devices | grep -cw device)" != 1 ]; then echo "android FAILED (not exactly one device is joined: set ANDROID_SERIAL)"; adb devices; exit 1; fi
echo "ANDROID $(adb shell getprop ro.product.model), Android $(adb shell getprop ro.build.version.release)"
adb shell pm list packages | grep -q "$P" && { echo "android FAILED ($P is on this phone already)"; exit 1; }
trap 'adb uninstall $P >/dev/null 2>&1; adb shell wm user-rotation free' EXIT
adb install "$A" | grep -qi success || { echo "android FAILED (not installed)"; exit 1; }
# Step 23 (#256): the phone is held upright and its own turning is locked there. The app must come up lying all the same, and stay so.
lies() { adb exec-out screencap -p | python3 -I -c 'import sys,struct; w,h=struct.unpack(">II",sys.stdin.buffer.read(24)[16:24]); print("%dx%d" % (w,h)); sys.exit(0 if w > h else 1)'; }
adb logcat -c; adb shell wm user-rotation lock 0; sleep 1; ok "$(is eval '! lies >/dev/null')" "before the app: the phone is held upright, its turning locked ($(lies))"
open 9; front; shot 01_start; ok "$(is eval 'lies >/dev/null')" "opened while held upright: the app lies from its first picture, the title ($(lies))"
read -r W H < <(adb exec-out screencap -p | python3 -I -c 'import sys,struct; print(*struct.unpack(">II",sys.stdin.buffer.read(24)[16:24]))')
x() { echo $((W * $1 / 1000)); }; y() { echo $((H * $1 / 1000)); }
# through the title by fingers: the first of the menu (New Game, or Continue where there is a save), then the first save. The places are view/title.gd's.
enter() { front; adb shell input tap $(x 500) $(y 500); sleep 1.5; shot "$1_three_saves"; front; adb shell input tap $(x 200) $(y 560); sleep 2.5; }
ok "$(is [ "$(save tick)" = -1 ])" "opened for the first time, the title: nothing is saved"
enter 01
t0=$(save tick); adb shell input keyevent KEYCODE_HOME; sleep 2; open 3; ok "$(is [ "$(save tick)" -ge 0 ])" "New Game and the first save, by two taps: the farm is saved from its first moment (tick $t0, then $(save tick))"; shot 01_in_the_game
front; pace "the hub, looking round" adb shell input swipe $(x 620) $(y 420) $(x 640) $(y 420) 2500
front; adb shell "input swipe $(x 640) $(y 420) $(x 620) $(y 420) 2500; input motionevent DOWN $(x 141) $(y 760); input motionevent MOVE $(x 141) $(y 690); input motionevent MOVE $(x 141) $(y 555); sleep 1.9; input motionevent UP $(x 141) $(y 555)"; sleep 0.5; shot 02_at_the_corn
front; pace "at the corn, striking" adb shell "input motionevent DOWN $(x 910) $(y 805); sleep 10; input motionevent UP $(x 910) $(y 805)"; shot 03_cut
adb shell input keyevent KEYCODE_HOME; sleep 2; h=$(save harvested); t=$(save tick); ok "$(is [ "$h" -ge 1 ])" "corn is cut by a finger, and the game saves by itself on the way Home ($h plants, tick $t)"
sleep 20; open 3; ok "$(is eval 'lies >/dev/null')" "brought back from Home while held upright: it lies ($(lies))"
adb shell wm user-rotation lock 1; sleep 2; adb shell wm user-rotation lock 0; sleep 3; shot 04_still_lying; ok "$(is eval 'lies >/dev/null')" "the phone turned on its side and stood up again: the app stays lying ($(lies))"
front; adb shell input keyevent KEYCODE_BACK; sleep 2; shot 05_back; ok "$(is focus)" "Back pauses, and the game is still there"
front; adb shell input keyevent KEYCODE_BACK; sleep 3; ok "$(is eval '! focus')" "Back on the pause screen leaves"
t2=$(save tick); ok "$(is [ "$t2" -gt "$t" ])" "and the game was saved then (tick $t, then $t2)"; ok "$(is [ $((t2 - t)) -lt 1000 ])" "no time passed while it was away"
open 8; front; shot 06_title_again
adb shell input tap $(x 500) $(y 500); sleep 1.5; adb shell input keyevent KEYCODE_BACK; sleep 1.5; ok "$(is focus)" "opened again, the title with Continue; Back on the three saves leads to the menu, and the game is still there"; shot 06_menu
enter 06; adb shell input keyevent KEYCODE_HOME; sleep 2; h2=$(save harvested); t3=$(save tick); ok "$(is eval '[ "$h2" -ge "$h" ] && [ "$t3" -gt "$t2" ]')" "opened again, the same farm goes on ($h2 plants, tick $t3)"
adb logcat -d -s godot:V GodotEngine:V Godot:V AndroidRuntime:E >"$O/logcat.txt"; ok "$(is eval '! grep -qE "SCRIPT ERROR|ERROR:|FATAL" "$O/logcat.txt"')" "no error in the app's log ($(grep -c godot "$O/logcat.txt") lines)"; grep -E "ERROR|FATAL" -A2 "$O/logcat.txt" | head -6
open 3; front; adb shell input keyevent KEYCODE_BACK; sleep 2; adb shell input keyevent KEYCODE_BACK; sleep 3; open 8; front
adb shell input tap $(x 500) $(y 875); sleep 3; shot 07_after_exit; ok "$(is eval '! focus')" "Exit on the title ends the app"
t4=$(save tick); ok "$(is eval '[ "$t4" -ge "$t3" ] && [ "$(adb shell run-as $P ls files | grep -c "slot[23]")" = 0 ]')" "and the save is there as it was left, in the first slot and no other (tick $t4)"
adb shell am force-stop $P
[ $bad = 0 ] && echo "android OK" || echo "android FAILED $bad"; exit $bad

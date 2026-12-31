#!/usr/bin/env bash
# A rendered run with real input events, in real time, in a throw-away home:  tests/play.sh <name> [--movie]
# Pictures and the timeline go to $PLAY_OUT (default: a new folder under $SCRATCH). Software GL under Xvfb: it shows the picture and the
# clock of the rules, and says nothing about a real graphics card.
set -u
cd "$(dirname "$0")/.."
name="$1"; shift
SCRATCH="${SCRATCH:-$(mktemp -d)}"; mkdir -p "$SCRATCH"
export XDG_DATA_HOME="$(mktemp -d "$SCRATCH/home.XXXX")"
export PLAY_OUT="${PLAY_OUT:-$SCRATCH/$name}"; mkdir -p "$PLAY_OUT"
SIZE="${SIZE:-1280x720}"
# PLAY_ARGS="--fixed-fps 60" with a play that draws nothing: the same ticks and the same inputs, as fast as the machine goes
args=(${PLAY_ARGS:-} --path . --rendering-driver opengl3 --audio-driver Dummy --resolution "$SIZE" --script "res://tests/play/$name.gd")
screen=(xvfb-run -a -s "-screen 0 ${SIZE}x24")
# DRAW=0: nothing is drawn at all, one core and not three, four to eight times as fast (a sitting of 40 minutes in six). For what is counted and not looked at.
[ "${DRAW:-1}" = 0 ] && { args=(--headless --fixed-fps 60 --path . --script "res://tests/play/$name.gd"); screen=(); }
[ "${1:-}" = "--movie" ] && args+=(--write-movie "$PLAY_OUT/$name.avi" --fixed-fps 60)
XDG_CONFIG_HOME="$(tests/godot_cfg.sh)" godot --headless --path . --import >/dev/null 2>&1      # (godot_cfg.sh: an import must not stop the machine's adb server) always: a changed picture is drawn as it was until it is imported again
timeout -s KILL "${PLAY_TIMEOUT:-600}" ${screen[@]+"${screen[@]}"} godot "${args[@]}" >"$PLAY_OUT/log.txt" 2>&1 &
run=$!
while kill -0 $run 2>/dev/null; do      # a play whose script broke off never says that it is over: it is failed already, and is not waited for
  sleep 2
  if grep -q 'SCRIPT ERROR' "$PLAY_OUT/log.txt"; then
    sleep 3; for x in $(pgrep -P $run); do for g in $(pgrep -P "$x" -x godot) $([ "${DRAW:-1}" = 0 ] && echo "$x"); do kill "$g"; done; done
  fi
done
wait $run
rc=$?
grep -E '^(ok|FAIL|PLAY|play)' "$PLAY_OUT/log.txt"
if [ $rc -ne 0 ] || grep -qE 'SCRIPT ERROR|^\s*ERROR:' "$PLAY_OUT/log.txt"; then
  grep -E 'SCRIPT ERROR|ERROR:' -A3 "$PLAY_OUT/log.txt" | head -20; echo "PLAY FAILED ($rc) $PLAY_OUT"; exit 1
fi
echo "PLAY PASSED $PLAY_OUT"

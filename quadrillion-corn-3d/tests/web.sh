#!/usr/bin/env bash
# The Web build in a real browser, from a local address:  tests/web.sh <spec> [arguments]     (tests/e2e/<spec>.mjs)
# The build goes to $SCRATCH/web-debug and is kept between runs; REBUILD=1 makes it anew. Nothing of docs/ is touched.
# It is a debug export: a release one says nothing of a script's error, so "no error in the console" is only worth something with this one.
# RELEASE=1 takes the export that players get ($SCRATCH/web): for measuring, and once for the smoke.
set -u
cd "$(dirname "$0")/.."
spec="$1"; shift
SCRATCH="${SCRATCH:-$(mktemp -d)}"; W="$SCRATCH/web-debug"; how=--export-debug; [ "${RELEASE:-0}" = 1 ] && { W="$SCRATCH/web"; how=--export-release; }; mkdir -p "$SCRATCH"
if [ "${REBUILD:-0}" = 1 ] || [ ! -f "$W/index.pck" ]; then
  rm -rf "$W" .godot/exported; mkdir -p "$W" "$SCRATCH/web-home/godot"      # (the engine keeps what it made of each scene and resource, and does not see that a script they use is another: #291)
  ln -sfn "${GODOT_TEMPLATES:-$HOME/.local/share/godot/export_templates}" "$SCRATCH/web-home/godot/export_templates"
  XDG_CONFIG_HOME="$(tests/godot_cfg.sh)" XDG_DATA_HOME="$SCRATCH/web-home" timeout 300 godot --headless --path . "$how" Web "$W/index.html" >"$W/export.log" 2>&1      # godot_cfg.sh: an export must not stop the machine's adb server
  if [ ! -f "$W/index.pck" ] || grep -qE 'SCRIPT ERROR|^ERROR' "$W/export.log"; then grep -E 'ERROR' -A2 "$W/export.log" | head; echo "EXPORT FAILED"; exit 1; fi
  mkdir -p "$W/packs"; cp packs/* "$W/packs/" 2>/dev/null      # as tools/deploy.sh puts them beside the page (#289)
  echo "export: pack $(stat -c %s "$W/index.pck") bytes"
fi
OUT="${PLAY_OUT:-$SCRATCH/web-$spec}"; mkdir -p "$OUT"
long=600; [ "$spec" = pen ] && long=900      # a hundred plants cut by hand and a fence that falls: nine minutes when nothing else runs
# an X display in the environment (this machine has :99) makes Chromium try it, and then there is no WebGL at all
with=(env -u DISPLAY -u WAYLAND_DISPLAY); [ "$spec" = mouse ] && with=(env -u WAYLAND_DISPLAY WINDOW=1 xvfb-run -a -s "-screen 0 1280x800x24")      # but for the mouse: a window on a screen of its own
"${with[@]}" timeout -s KILL "${PLAY_TIMEOUT:-$long}" node "tests/e2e/$spec.mjs" "$W" "$OUT" "$@" &
run=$!
# A browser that goes wrong can take the machine with it: on 2026-12-29 one held 13 GB after twelve minutes and the machine's load was 257 (lessons/testing.md).
# What this run's processes hold is added up every few seconds; past WEB_MEM_GB (5) they are stopped, by their own ids, and the run has failed.
( while kill -0 "$run" 2>/dev/null; do
    sleep 5
    read -r kb ids < <(python3 -I tests/tree_kb.py "$run")
    if [ "${kb:-0}" -gt $(( ${WEB_MEM_GB:-5} * 1048576 )) ]; then echo "web FAILED: its browser held $(( kb / 1048576 )) GB and was stopped"; kill $ids 2>/dev/null; break; fi
  done ) &
watch=$!
wait "$run"; rc=$?
kill "$watch" 2>/dev/null; wait "$watch" 2>/dev/null
[ "$rc" = 0 ] || { echo "web FAILED (exit $rc)"; exit $rc; }      # one that was killed has said nothing itself

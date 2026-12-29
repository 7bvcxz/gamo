#!/usr/bin/env bash
# The machine's adb server outlives this game's Godot runs:  tests/adb_kept.sh        (H-075, tests/godot_cfg.sh)
# An import and a Web export are run as the other scripts here run them, and the server must be the same process afterwards.
# PROVE=1 runs the import without the copied config first, to show that this check can fail: THAT STOPS THE ADB SERVER OF THE WHOLE MACHINE once,
# and with it every phone test that is running, of any session. Only when no one is on a phone.
set -u
cd "$(dirname "$0")/.."
command -v adb >/dev/null || { echo "adb_kept SKIPPED (no adb on this machine: nothing to stop)"; exit 0; }
T="$(mktemp -d "${SCRATCH:-/tmp}/corn3d-adb.XXXX")"; trap 'rm -rf "$T"' EXIT; mkdir -p "$T/home/godot"; bad=0
ln -sfn "${GODOT_TEMPLATES:-$HOME/.local/share/godot/export_templates}" "$T/home/godot/export_templates"
server() { adb start-server >/dev/null 2>&1; pgrep -f "adb -L tcp:${ANDROID_ADB_SERVER_PORT:-5037}" | head -1; }
check() { before="$(server)"; "${@:3}" >/dev/null 2>&1; sleep 2; after="$(pgrep -f "adb -L tcp:${ANDROID_ADB_SERVER_PORT:-5037}" | head -1)"
  if [ "$1" = lives ]; then [ -n "$before" ] && [ "$before" = "$after" ] && echo "ok $2: the adb server is the same process ($after)" || { echo "FAIL $2: the adb server was stopped ($before, then ${after:-none})"; bad=$((bad+1)); }
  else [ "$before" != "$after" ] && echo "ok $2: without the copied config the server is stopped, as this check expects of a Godot left to itself" || { echo "FAIL $2: the server lived; this machine's Godot does not stop it, and this check proves nothing here"; bad=$((bad+1)); }; fi; }
[ "${PROVE:-0}" = 1 ] && check dies "PROOF, an import with the owner's own config" env XDG_DATA_HOME="$T/home" timeout 180 godot --headless --path . --import
C="$(tests/godot_cfg.sh "$T/config")"
check lives "an import" env XDG_CONFIG_HOME="$C" XDG_DATA_HOME="$T/home" timeout 180 godot --headless --path . --import
check lives "a Web export" env XDG_CONFIG_HOME="$C" XDG_DATA_HOME="$T/home" timeout 300 godot --headless --path . --export-debug Web "$T/index.html"
check lives "the editor, opened and closed" env XDG_CONFIG_HOME="$C" XDG_DATA_HOME="$T/home" timeout 180 godot --headless --path . --editor --quit
[ $bad = 0 ] && echo "adb_kept OK" || echo "adb_kept FAILED $bad"; exit $bad

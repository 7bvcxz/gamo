#!/usr/bin/env bash
# godot_cfg.sh [folder]: a config home for Godot that holds the owner's editor settings and one line more: export/android/shutdown_adb_on_exit = false.
# It prints the folder:   XDG_CONFIG_HOME="$(tests/godot_cfg.sh)" godot --headless --path . --import
#
# Why. On a machine that has an Android SDK, a Godot that runs as an editor (--editor, --import, --export-…) stops the machine's one adb server when it
# ends: its own setting, on by default. That cuts every `adb forward` and `adb reverse` there is. A phone test that runs meanwhile, this session's or
# another's, loses its line to the phone and reports "the page does not answer", while the game on the phone goes on at sixty frames a second
# (2026-12-29: lessons/testing.md, catalogue H-075). A Godot that runs a script or the game itself does not do it. An empty config folder does not help:
# the SDK is found without it. The owner's own settings are not changed: this is a copy.
set -eu
to="${1:-${SCRATCH:-${TMPDIR:-/tmp}}/godot-config-$(id -u)}"; mkdir -p "$to/godot"
from="${XDG_CONFIG_HOME:-$HOME/.config}/godot"
line='export/android/shutdown_adb_on_exit = false'
for f in "$from"/editor_settings-*.tres; do
  [ -f "$f" ] || continue
  g="$to/godot/$(basename "$f")"; [ "$f" -ef "$g" ] && continue
  grep -v '^export/android/shutdown_adb_on_exit' "$f" | awk -v line="$line" '{ print } /^\[resource\]/ { print line }' >"$g.$$" && mv "$g.$$" "$g"      # moved into place: several may be at it at once
done
v="$(godot --version 2>/dev/null | cut -d. -f1,2)"; g="$to/godot/editor_settings-${v:-4}.tres"
[ -f "$g" ] || { printf '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n%s\n' "$line" >"$g.$$"; mv "$g.$$" "$g"; }
echo "$to"

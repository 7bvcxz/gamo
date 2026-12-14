#!/usr/bin/env bash
# Run Godot for Studio development with private homes, never the real ~/.config/godot or
# ~/.local/share/godot (Step 07 lesson: a bare `godot --import` on a Studio project created a real
# app_userdata folder and rewrote the editor settings). Usage: tools/dev/godot.sh <godot args…>
set -euo pipefail
: "${GAMO_STUDIO_HOME:?set GAMO_STUDIO_HOME}"
D="$GAMO_STUDIO_HOME/dev-env"; mkdir -p "$D/home" "$D/data" "$D/config" "$D/cache"
exec env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" DISPLAY="${DISPLAY:-}" HOME="$D/home" XDG_DATA_HOME="$D/data" XDG_CONFIG_HOME="$D/config" XDG_CACHE_HOME="$D/cache" godot "$@"

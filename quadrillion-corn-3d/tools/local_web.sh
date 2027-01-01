#!/usr/bin/env bash
# Play the Web build here, in a browser of this machine:  tools/local_web.sh [folder]     Ctrl-C ends it.
# It is the export players would get. It is served from 127.0.0.1 only: nothing is uploaded, and docs/ is not touched.
set -eu
cd "$(dirname "$0")/.."
W="${1:-$(mktemp -d)}"; mkdir -p "$W"; W="$(cd "$W" && pwd)"
H="$(mktemp -d)"; trap 'rm -rf "$H"' EXIT; mkdir -p "$H/godot"
ln -sfn "${GODOT_TEMPLATES:-$HOME/.local/share/godot/export_templates}" "$H/godot/export_templates"
C="$(tests/godot_cfg.sh "$H/config")"      # an import or an export must not stop the machine's adb server (tests/godot_cfg.sh)
XDG_CONFIG_HOME="$C" XDG_DATA_HOME="$H" godot --headless --path . --import >"$H/import.log" 2>&1 || true
rm -rf .godot/exported      # (see tests/web.sh)
XDG_CONFIG_HOME="$C" XDG_DATA_HOME="$H" godot --headless --path . --export-release Web "$W/index.html" >"$H/export.log" 2>&1 || true
if [ ! -f "$W/index.pck" ] || grep -qE 'SCRIPT ERROR|^ERROR' "$H/export.log"; then grep -A2 ERROR "$H/export.log" | head; echo "EXPORT FAILED"; exit 1; fi
echo "http://127.0.0.1:${PORT:-8123}/   ($(du -sh "$W" | cut -f1), $W)"
python3 -I -m http.server "${PORT:-8123}" --bind 127.0.0.1 --directory "$W"

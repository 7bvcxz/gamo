#!/usr/bin/env bash
# The game's Web build to docs/quadrillion-corn-3d/ (../deploy-web.sh), and beside it the packs of its themes:  quadrillion-corn-3d/tools/deploy.sh
#
# A theme that is not the usual one has its music and its sounds in a file of its own (packs/<id>-<hash>.pack, tools/build_pack.py), which a page fetches
# when the theme is asked for and not before. GitHub Pages serves it from beside the page as it does the game: no other address, no other service.
# A page that is open or cached still asks for the file of its own build, so what was published before stays: the name has the file's own hash in it.
set -euo pipefail
GAME="$(cd "$(dirname "$0")/.." && pwd)"; NAME="$(basename "$GAME")"; REPO="$(cd "$GAME/.." && pwd)"; OUT="$REPO/docs/$NAME"
python3 -I "$GAME/tools/build_pack.py" --check
XDG_CONFIG_HOME="$("$GAME/tests/godot_cfg.sh")" "$REPO/deploy-web.sh" "$NAME"
# Only what a player can choose is published: a theme that is not finished stays in the repository (data/themes.json, "ready")
mkdir -p "$OUT/packs"
python3 -I - "$GAME" "$OUT/packs" <<'P'
import json, os, shutil, sys
game, out = sys.argv[1:]
for row in json.load(open(os.path.join(game, "data", "themes.json"), encoding="utf-8"))["themes"]:
    for what in ("pack", "hear"):      # all of it, and the few seconds of its music that can be heard first (#290)
        file = (row.get(what) or {}).get("file")
        if row.get("ready") and file:
            shutil.copyfile(os.path.join(game, "packs", file), os.path.join(out, file)); print(what, file, os.path.getsize(os.path.join(out, file)))
P
rmdir "$OUT/packs" 2>/dev/null || true      # (while there is none)
for folder in design evidence tests tools packs; do
  if strings "$OUT"/game-"$(python3 -I -c "import json,sys;print(json.load(open(sys.argv[1]))['pack'][5:17])" "$OUT/version.json")".pck | grep -q "res://$folder/"; then echo "deploy: the build has res://$folder/ in it"; exit 1; fi
done
if strings "$OUT/$(python3 -I -c "import json,sys;print(json.load(open(sys.argv[1]))['pack'])" "$OUT/version.json")" | grep -qE "res://themes/[a-z_]+/pack/"; then echo "deploy: the build has a theme's music in it"; exit 1; fi
echo "deployed: now node tools/pages/check.mjs $NAME, and the commit"

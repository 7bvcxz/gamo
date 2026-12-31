#!/usr/bin/env bash
# The picture on a theme's card (#290), out of the game itself:  quadrillion-corn-3d/tools/theme_preview.sh neon_corn      -> assets/themes/neon_corn.webp
# After a change of how a theme looks it is taken anew. Needs ffmpeg and Xvfb.
set -eu
cd "$(dirname "$0")/.."
id="$1"; out="$(mktemp -d "${SCRATCH:-${TMPDIR:-/tmp}}/preview.XXXX")"
THEME="$id" PLAY_OUT="$out" tests/play.sh theme_preview
mkdir -p assets/themes
ffmpeg -v error -y -i "$out/$id.png" -vf "scale=512:288:flags=lanczos" -c:v libwebp -quality 86 -compression_level 6 -map_metadata -1 "assets/themes/$id.webp"
[ -f "assets/themes/$id.webp.import" ] || printf '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=1\ncompress/lossy_quality=0.86\nmipmaps/generate=true\n' > "assets/themes/$id.webp.import"      # (kept in the build as small as it is here)
XDG_CONFIG_HOME="$(tests/godot_cfg.sh)" XDG_DATA_HOME="$out" godot --headless --path . --import >/dev/null 2>&1
ls -l "assets/themes/$id.webp"

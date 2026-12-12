#!/usr/bin/env bash
# Import policy for the art atlases (spec.json "filter"): lossless, mipmaps on,
# alpha-border fix on. Godot writes these .import files with mipmaps OFF; without
# mipmaps a sprite drawn smaller than it is stored is point-sampled and shimmers.
# Run after process.gd, commit the .import files (they are not cache).
set -eu
cd "$(dirname "$0")/../.."
for f in assets/art/*.png.import; do
  sed -i 's/^mipmaps\/generate=.*/mipmaps\/generate=true/; s/^compress\/mode=.*/compress\/mode=0/; s/^process\/fix_alpha_border=.*/process\/fix_alpha_border=true/' "$f"
done
godot --headless --path . --import >/dev/null 2>&1 || true
grep -H "mipmaps/generate" assets/art/*.png.import

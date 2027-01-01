#!/usr/bin/env python3
"""The music and the sounds of a theme (#291-#293), from its own file in tools/theme_audio: the notes are written there, and every instrument is worked out from numbers.
  python3 quadrillion-corn-3d/tools/build_theme_audio.py neon_corn [title] [rows] [sounds] [--out FOLDER]      -> themes/neon_corn/pack/{music,sounds}; needs numpy, and ffmpeg for the Ogg files
A rerun gives the same sound. How loud the music is, is the same for every theme: nobody turns the volume because of a theme."""
import argparse, importlib, os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); argv, sys.argv = sys.argv, sys.argv[:1]
sys.path[:0] = [HERE, os.path.join(HERE, "theme_audio")]
import kit
p = argparse.ArgumentParser(); p.add_argument("id"); p.add_argument("what", nargs="*"); p.add_argument("--out"); a = p.parse_args(argv[1:])
theme = importlib.import_module(a.id); out = a.out or os.path.join(HERE, "..", "themes", a.id, "pack")
LOUD = {"title": (0.085, 0.42, 2), "rows": (0.060, 0.30, 1)}      # as tools/build_music.py has the usual ones: rms, the most, how fine the Ogg file
for what in a.what or ["title", "rows", "sounds"]:
    if what == "sounds": theme.sounds(os.path.join(out, "sounds")); continue
    kit.seed(sum(map(ord, a.id + what))); x = getattr(theme, what)(); kit.M.OUT = os.path.join(out, "music")
    rms, top, fine = LOUD[what]; kit.M.write(what, kit.M.level(x, rms, top), getattr(theme, "FINE", {}).get(what, fine))

#!/usr/bin/env python3
"""robot_heard.py <folder of tests/play.sh robot_sounds --movie>: how loud each piece of the film is, to the left and to the right, from the film's own sound.
What it says of itself (ok/FAIL) is what #283 asks: a side, less with distance, silence where there has to be some, no clipping."""
import json, math, os, re, struct, subprocess, sys
at = sys.argv[1]; RATE = 44100
raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(at, "robot_sounds.avi"), "-f", "s16le", "-ac", "2", "-ar", str(RATE), "-"], capture_output=True, check=True).stdout
x = struct.unpack("<%dh" % (len(raw) // 2), raw)
rows = {}
for m in re.finditer(r"PLAY piece (\w+) (\d+) (\d+)", open(os.path.join(at, "log.txt")).read()):
    a, b = (int(int(v) / 60 * RATE) for v in m.groups()[1:]); two = [x[2 * a:2 * b:2], x[2 * a + 1:2 * b:2]]
    rows[m[1]] = {"seconds": round((b - a) / RATE, 2), "rms": [round(math.sqrt(sum(v * v for v in c) / max(1, len(c))) / 32767, 5) for c in two], "peak": round(max(max(map(abs, c), default=0) for c in two) / 32767, 3)}
for k, v in rows.items(): print(f"{k:16s} {v['seconds']:6.2f} s   left {v['rms'][0]:.4f}   right {v['rms'][1]:.4f}   peak {v['peak']:.3f}")
bad = 0
def ok(c, w):
    global bad; bad += not c; print("ok" if c else "FAIL", w)
loud = lambda k: math.hypot(*rows[k]["rms"]); L, R = 0, 1
own = lambda k, c: rows[k]["rms"][c]      # (the play leaves the wind and the birds out of these pieces)
ok(own("left_2m", L) > 1.5 * own("left_2m", R), "to the left of the player it is louder on the left (%.2f times)" % (own("left_2m", L) / max(1e-9, own("left_2m", R))))
ok(own("right_2m", R) > 1.5 * own("right_2m", L), "and to the right on the right (%.2f times)" % (own("right_2m", R) / max(1e-9, own("right_2m", L))))
near, mid = math.hypot(own("left_2m", 0), own("left_2m", 1)), math.hypot(own("left_7m", 0), own("left_7m", 1))
ok(0.15 * near < mid < 0.75 * near, "seven metres away it is softer and still there (%.2f of what it is at two)" % (mid / near))
ok(rows["left_40m"]["peak"] == 0 and rows["no_robot"]["peak"] == 0, "forty metres away there is not a sample of it, as when it rests in its shed")
ok(rows["game_stands"]["peak"] == 0 and rows["turned_off"]["peak"] == 0, "while the game stands and when it is turned off there is not a sample")
ok(max(v["peak"] for v in rows.values()) < 0.97, "nothing clips (%.3f at the most)" % max(v["peak"] for v in rows.values()))
json.dump(rows, open(os.path.join(at, "heard.json"), "w"), indent=1); print("heard", "OK" if not bad else f"FAILED {bad}"); sys.exit(bad)

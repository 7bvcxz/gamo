#!/usr/bin/env python3
"""tour_heard.py <folder of tests/play.sh feel_tour --movie> [<the same of the build before>]: each act of the tour as it is in the film's own sound
(#288): how loud, how loud at the most, and how many ticks go by between what the rules tell and what is heard of it. Measured; nobody listened to it."""
import json, math, os, struct, subprocess, sys
RATE = 44100
bad = 0
def ok(c, w):
    global bad; bad += not c; print("ok" if c else "FAIL", w)
def read(at):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(at, "feel_tour.avi"), "-f", "s16le", "-ac", "1", "-ar", str(RATE), "-"], capture_output=True, check=True).stdout
    return struct.unpack("<%dh" % (len(raw) // 2), raw), json.load(open(os.path.join(at, "timeline.json")))["acts"]
def level(x, a, b):      # of the frames a to b: [root mean square, the most]
    c = x[int(a / 60 * RATE):int(b / 60 * RATE)]
    return [round(math.sqrt(sum(v * v for v in c) / max(1, len(c))) / 32767, 4), round(max(map(abs, c), default=0) / 32767, 3)]
WANTS = {"jumped": 1, "landed": 1, "hit": 2, "harvested": 2, "blast": 2, "shot": 2, "fired": 2, "bought": 2, "lies": 2}      # what has to be heard, and within how many ticks
def rows_of(at):
    x, acts = read(at); rows = {}
    for a in acts:
        late = {}
        for t, kind in a["told"]:
            if kind in WANTS and t >= 0:
                after = [h[0] - t for h in a["heard"] if h[0] >= t]
                late.setdefault(kind, []).append(min(after) if after else 999)
        rows[a["act"]] = {"rms": level(x, a["from_frame"], a["to_frame"])[0], "peak": level(x, a["from_frame"], a["to_frame"])[1], "heard": sum(h[2] for h in a["heard"]), "eye_down_mm": a["eye_down_mm"], "fov": a["fov"], "ticks_until_heard": {k: max(v) for k, v in late.items()}}
        rows[a["act"]]["blast"] = [level(x, a["from_frame"] + t - 2, a["from_frame"] + t + 10) for t, k in a["told"] if k == "blast"]
        rows[a["act"]]["thickest"] = max(level(x, f, f + 12)[0] for f in range(a["from_frame"], a["to_frame"] - 12, 4))
    return rows
new = rows_of(sys.argv[1]); old = rows_of(sys.argv[2]) if len(sys.argv) > 2 else {}
for k, v in new.items():
    o = old.get(k); print(f"{k:18s} rms {v['rms']:.4f} most {v['peak']:.3f} sounds {v['heard']:3d}" + (f"   before: rms {o['rms']:.4f} most {o['peak']:.3f} sounds {o['heard']:3d}" if o else "") + f"   {v['ticks_until_heard']}")
top = max(v["peak"] for v in new.values())
ok(top < 0.97, f"nothing clips ({top:.3f} at the most)")
slow = {k: v["ticks_until_heard"] for k, v in new.items() if any(n > WANTS[w] for w, n in v["ticks_until_heard"].items())}
ok(not slow, f"what the rules tell is heard within two ticks {slow}")
ok(all(v["peak"] > 0.02 for v in new.values() if v["heard"]), "no act that is heard is a whisper")
quiet = max(v["thickest"] for k, v in new.items() if not v["blast"]); loud = max((b[0] for v in new.values() for b in v["blast"]), default=0)      # over a fifth of a second: a single knock may be as high
ok(loud > quiet, f"the rocket's burst is the loudest thing of all ({loud:.3f}, and all else {quiet:.3f} at the most)")
json.dump({"now": new, "before": old}, open(os.path.join(sys.argv[1], "heard.json"), "w"), indent=1); print("heard", "OK" if not bad else f"FAILED {bad}"); sys.exit(bad)

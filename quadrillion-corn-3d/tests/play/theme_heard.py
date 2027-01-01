#!/usr/bin/env python3
"""theme_heard.py <folder of theme_clip --movie> [<the same in golden_harvest>]: what the film of a theme has to hear, part by part (#291): how loud (root mean
square), the most, and how bright (the frequency half of its strength lies under), beside the usual farm. Measured; nobody listened to it. Needs numpy and ffmpeg."""
import json, os, subprocess, sys
import numpy as np
RATE = 44100
bad = 0
def ok(c, w):
    global bad; bad += not c; print("ok" if c else "FAIL", w)
def rows(at):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(at, "theme_clip.avi"), "-f", "s16le", "-ac", "1", "-ar", str(RATE), "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, "<i2").astype(float) / 32768
    told = json.load(open(os.path.join(at, "theme_clip.json"))); out = {}
    for (name, a), (_, b) in zip(told["parts"], told["parts"][1:]):
        c = x[int(a / 60 * RATE):int(b / 60 * RATE)]
        power = np.abs(np.fft.rfft(c * np.hanning(len(c)))) ** 2; hz = np.fft.rfftfreq(len(c), 1 / RATE)
        n = RATE // 2; quiet = min(float(np.sqrt(np.mean(c[i:i + n] ** 2))) for i in range(0, max(1, len(c) - n), n))
        out[name] = {"rms": round(float(np.sqrt(np.mean(c ** 2))), 4), "most": round(float(np.abs(c).max()), 3), "half_below_hz": int(hz[np.searchsorted(np.cumsum(power), power.sum() / 2)]), "quietest_half_second": round(quiet, 4)}
    return out
new = rows(sys.argv[1]); old = rows(sys.argv[2]) if len(sys.argv) > 2 else {}
for k, v in new.items():
    o = old.get(k); print(f"{k:22s} rms {v['rms']:.4f} most {v['most']:.3f} half below {v['half_below_hz']:5d} Hz" + (f"    usual: {o['rms']:.4f} {o['most']:.3f} {o['half_below_hz']:5d} Hz  ({20 * np.log10(v['rms'] / o['rms']):+.1f} dB)" if o else ""))
ok(max(v["most"] for v in new.values()) < 0.97, "nothing clips")
ok(all(v["quietest_half_second"] > 0.002 for k, v in new.items() if k != "title"), "there is never half a second of silence in the farm: its piece plays on through pages and tools")
if old: ok(all(abs(20 * np.log10(v["rms"] / old[k]["rms"])) < 6 for k, v in new.items()), "no part is twice as loud or half as loud as in the usual farm: nobody turns the volume because of a theme")
json.dump({"now": new, "usual": old}, open(os.path.join(sys.argv[1], "heard.json"), "w"), indent=1); print("heard", "OK" if not bad else f"FAILED {bad}"); sys.exit(bad)

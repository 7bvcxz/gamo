#!/usr/bin/env python3
"""Audits assets/audio/*.wav and prints a JSON report; exits 1 on any violation.
Stdlib only. Gates (design/AUDIO_DIRECTION.md):
  peak <= -1 dBFS, no clipped samples, |DC offset| < 0.005, one-shots <= 1.0 s,
  one-shots start and end near zero (no click), the loop's seam is continuous
  (first/last sample and slope agree) and the bed's energy below 150 Hz is a
  minority (a bed that is mostly rumble is a loud sub-bass loop on a phone).
"""
import glob, json, math, os, struct, sys, wave

DIR = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio")
if len(sys.argv) > 2 and sys.argv[1] == "--dir":
    DIR = sys.argv[2]


def read(path):
    with wave.open(path) as w:
        n, sr, ch = w.getnframes(), w.getframerate(), w.getnchannels()
        raw = w.readframes(n)
    return [v / 32768.0 for v in struct.unpack("<%dh" % (n * ch), raw)], sr


def lowpass(x, sr, cutoff):
    a = 1.0 - math.exp(-2 * math.pi * cutoff / sr)
    y, s = [], 0.0
    for v in x:
        s += a * (v - s)
        y.append(s)
    return y


report, failures = {}, []
for path in sorted(glob.glob(os.path.join(DIR, "*.wav"))):
    name = os.path.basename(path)[:-4]
    x, sr = read(path)
    peak = max(abs(v) for v in x)
    dc = sum(x) / len(x)
    clipped = sum(1 for v in x if abs(v) >= 0.9999)
    dur = len(x) / sr
    rms = math.sqrt(sum(v * v for v in x) / len(x))
    r = {"peak_dbfs": round(20 * math.log10(max(peak, 1e-9)), 2), "dc": round(dc, 5), "clipped": clipped, "seconds": round(dur, 3), "rms_dbfs": round(20 * math.log10(max(rms, 1e-9)), 2)}
    if peak > 10 ** (-1 / 20): failures.append(f"{name}: peak {r['peak_dbfs']} dBFS above -1")
    if clipped: failures.append(f"{name}: {clipped} clipped samples")
    if abs(dc) > 0.005: failures.append(f"{name}: DC offset {dc:.4f}")
    if name == "wind_loop":
        seam = abs(x[0] - x[-1])
        # the slope across the seam against the bed's own typical slope: a hard
        # edge would be an order of magnitude over it, a continuous seam is not
        diffs = sorted(abs(x[i + 1] - x[i]) for i in range(0, len(x) - 1, 7))
        typical = max(diffs[len(diffs) // 2], 1e-9)
        slope = abs((x[1] - x[0]) - (x[-1] - x[-2])) / typical
        low = lowpass(x, sr, 150)
        share = sum(v * v for v in low) / max(sum(v * v for v in x), 1e-12)
        r.update({"loop_seam": round(seam, 5), "loop_slope_jump_vs_typical": round(slope, 2), "below_150hz_share": round(share, 3)})
        if seam > 0.01: failures.append(f"{name}: loop seam {seam:.4f}")
        if slope > 4.0: failures.append(f"{name}: loop slope jump {slope:.1f}x the typical slope")
        if share > 0.35: failures.append(f"{name}: {share:.0%} of the energy is below 150 Hz")
        if dur < 6.0: failures.append(f"{name}: a loop shorter than 6 s repeats audibly")
    else:
        if dur > 1.0: failures.append(f"{name}: {dur:.2f} s is long for a one-shot")
        if abs(x[0]) > 0.02 or abs(x[-1]) > 0.02: failures.append(f"{name}: starts/ends away from zero (click)")
    report[name] = r
print(json.dumps({"files": len(report), "failures": failures, "report": report}, indent=1))
sys.exit(1 if failures else 0)

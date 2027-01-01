#!/usr/bin/env python3
"""The two pieces of music of Quadrillion Corn (3D), from this file alone: the notes are written here, and every instrument is worked out from numbers.
No recording, no sample, no library of loops, no generator: there is nothing to license. A rerun gives the same sound (one seed).
  python3 quadrillion-corn-3d/tools/build_music.py [folder] [title|rows]      needs numpy, and ffmpeg for the Ogg files
Each piece is a ring: what still rings at its last bar is laid under its first, and the room (reverb) goes round with it, so it closes without a seam.
"""
import os, subprocess, sys, tempfile, wave
os.environ.setdefault("OMP_NUM_THREADS", "1")
import numpy as np
SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "assets", "music")
rng = np.random.default_rng(277)
NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}

def hz(name):                                # "F#4" -> 370 Hz
    n = NAMES[name[0]] + (1 if "#" in name else -1 if "b" in name[1:] else 0) + 12 * (int(name[-1]) + 1)
    return 440.0 * 2 ** ((n - 69) / 12)

# ---- the instruments: one note each, mono, about one at its loudest ---------------------------------------------------------------------

_kept = {}
def kept(f):
    def g(*a):
        k = (f.__name__,) + a
        if k not in _kept: _kept[k] = f(*a)
        return _kept[k]
    return g

def _t(s): return np.arange(int(s * SR)) / SR
def _end(x, held, fade):                     # the note is let go after `held` seconds
    n, m = int(held * SR), int(fade * SR)
    if n + m < len(x): x = x[:n + m].copy(); x[n:] *= np.linspace(1, 0, m) ** 2
    return x
def _low(x, f, order=1):                     # a gentle low pass, by the spectrum
    X = np.fft.rfft(x, len(x) + 2048); w = np.fft.rfftfreq(len(x) + 2048, 1 / SR)
    return np.fft.irfft(X / (1 + (w / f) ** 2) ** (order / 2), len(x) + 2048)[:len(x)]

@kept
def piano(f, held, hard):
    """A felted upright: few high partials, a soft thump of the hammer, two strings a hair apart."""
    long = 5.0 * (262 / f) ** 0.35; t = _t(min(long, held + 0.5)); x = np.zeros(len(t))
    for k in range(1, 15):
        fk = f * k * np.sqrt(1 + 0.00035 * k * k)
        if fk > 7000: break
        a = k ** -1.35 * np.exp(-(k - 1) * (0.62 - 0.40 * hard)); d = long / 3.2 / (1 + 0.42 * (k - 1))
        for apart in (-0.00022, 0.00025):
            x += 0.5 * a * np.sin(2 * np.pi * fk * (1 + apart) * t + k) * (0.72 * np.exp(-t / d) + 0.28 * np.exp(-t / (2.6 * d)))
    x *= 1 - np.exp(-t / 0.0035)
    thump = _low(np.random.default_rng(int(f)).standard_normal(int(0.05 * SR)), 420, 3) * np.exp(-_t(0.05) / 0.012)
    x[:len(thump)] += 0.9 * thump[:len(x)] * (0.3 + hard)
    return _end(x, held, 0.28) * 0.8

@kept
def guitar(f, held, hard):
    """A nylon string: a burst of noise that goes round a loop as long as the string and loses its edge (Karplus and Strong), in a wooden body."""
    p = int(SR / f); r = np.random.default_rng(int(f * 7)); ring = r.uniform(-1, 1, p)
    ring = np.convolve(np.concatenate([ring, ring, ring]), np.hanning(int(5 + 9 * (1 - hard))), "same")[p:2 * p]
    pick = max(1, int(p * 0.21)); ring = ring - np.roll(ring, pick); ring /= np.abs(ring).max()
    turns = int(min(4.0, held + 0.4) * SR / p) + 2; out = np.empty(turns * p); keep = 0.9965 ** (220 / f) ** 0.2
    for i in range(turns):
        out[i * p:(i + 1) * p] = ring; ring = keep * (0.5 * ring + 0.5 * np.roll(ring, 1))
    # half a sample more than p goes round: the pitch is put right by stretching
    n = int(len(out) * (f * (p + 0.5) / SR) ** -1); x = np.interp(np.arange(n) * (f * (p + 0.5) / SR), np.arange(len(out)), out)
    X = np.fft.rfft(x); w = np.fft.rfftfreq(len(x), 1 / SR)
    body = 0.55 + 0.9 * np.exp(-((w - 112) / 34) ** 2) + 0.6 * np.exp(-((w - 215) / 55) ** 2) + 0.35 * np.exp(-((w - 430) / 120) ** 2)
    x = np.fft.irfft(X * body / (1 + (w / 3600) ** 2), len(x))
    return _end(x / np.abs(x).max(), held, 0.18) * (1 - np.exp(-np.arange(len(_end(x, held, 0.18))) / 40))

@kept
def marimba(f, held, hard):
    t = _t(1.6); d = 0.42 * (330 / f) ** 0.55
    x = np.sin(2 * np.pi * f * t) * np.exp(-t / d) + 0.26 * hard * np.sin(2 * np.pi * 3.98 * f * t) * np.exp(-t / d * 3.6) + 0.10 * hard * np.sin(2 * np.pi * 9.6 * f * t) * np.exp(-t / d * 9)
    tap = _low(np.random.default_rng(int(f) + 1).standard_normal(int(0.02 * SR)), 1600, 2) * np.exp(-_t(0.02) / 0.004)
    x[:len(tap)] += 0.45 * hard * tap
    return x * (1 - np.exp(-t / 0.0016))

@kept
def strings(f, held, hard):
    """Five players of one note: none quite in tune, each with a slow hand; they swell in and die away."""
    t = _t(held + 1.6); x = np.zeros(len(t)); r = np.random.default_rng(int(f * 3))
    for _ in range(5):
        off = 1 + r.normal(0, 0.0022); sway = 0.0024 * np.sin(2 * np.pi * r.uniform(4.6, 5.6) * t + r.uniform(0, 6)) * np.clip(t - 0.6, 0, 1)
        ph = 2 * np.pi * f * off * (t + np.cumsum(sway) / SR) + r.uniform(0, 6)
        for k in range(1, 13):
            if f * k > 5200: break
            x += np.sin(k * ph + r.uniform(0, 6)) / k ** 1.25 * np.exp(-f * k / (900 + 1500 * hard)) / 5
    rise = np.clip(t / 1.1, 0, 1) ** 1.5; fall = np.clip((held + 1.6 - t) / 1.6, 0, 1) ** 1.5
    return x * rise * fall

@kept
def bass(f, held, hard):
    t = _t(min(2.6, held + 0.3)); x = np.zeros(len(t))
    for k, a in ((1, 1.0), (2, 0.55), (3, 0.24), (4, 0.10), (5, 0.05)):
        x += a * np.sin(2 * np.pi * f * k * t) * np.exp(-t / (1.1 / (1 + 0.6 * (k - 1))))
    return _end(x * (1 - np.exp(-t / 0.006)), held, 0.16) * 0.6

@kept
def whistle(f, held, hard):
    """Somebody whistling at the far end of the yard."""
    t = _t(held + 0.12); sway = 0.0042 * np.sin(2 * np.pi * 5.1 * t) * np.clip((t - 0.25) / 0.5, 0, 1)
    slide = -0.028 * np.exp(-t / 0.035); ph = 2 * np.pi * f * np.cumsum(1 + sway + slide) / SR
    air = _low(np.random.default_rng(int(f) + 5).standard_normal(len(t)), 5200, 2) * 0.05
    e = np.clip(t / 0.06, 0, 1) * np.clip((held + 0.12 - t) / 0.12, 0, 1) * (0.86 + 0.14 * np.clip(t / 0.4, 0, 1))
    return (np.sin(ph) + 0.10 * np.sin(2 * ph) + 0.03 * np.sin(3 * ph) + air) * e

@kept
def shaker(f, held, hard):
    n = int(0.09 * SR); x = np.random.default_rng(int(f)).standard_normal(n); x = x - _low(x, 5200, 3); x = _low(x, 9000, 2)
    t = np.arange(n) / SR; return x * np.clip(t / 0.018, 0, 1) * np.exp(-np.clip(t - 0.018, 0, 1) / 0.018)

@kept
def heart(f, held, hard):                    # a hand on a wooden box
    t = _t(0.30); return np.sin(2 * np.pi * np.cumsum(62 + 46 * np.exp(-t / 0.018)) / SR) * np.exp(-t / 0.075) * (1 - np.exp(-t / 0.002))

# ---- the ring that the notes are laid on ------------------------------------------------------------------------------------------------

class Ring:
    def __init__(self, bars, bpm, beats=4):
        self.beat = 60 / bpm; self.beats = beats; self.n = int(round(bars * beats * self.beat * SR)); self.dry = np.zeros((2, self.n)); self.wet = np.zeros((2, self.n))
    def note(self, how, name, at, held, loud, pan=0.0, room=0.25, hard=0.5, loose=0.006):
        """at and held in beats from the first bar; pan -1 left to 1 right; `loose`: seconds by which a hand is early or late."""
        x = how(hz(name) if isinstance(name, str) else name, round(held * self.beat, 3), hard) * loud * rng.uniform(0.9, 1.06)
        s = int((at * self.beat + rng.normal(0, loose)) * SR); i = (s + np.arange(len(x))) % self.n
        l, r = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        for c, g in ((0, l), (1, r)):
            np.add.at(self.dry[c], i, x * g * (1 - room * 0.5)); np.add.at(self.wet[c], i, x * g * room)
    def line(self, how, start, notes, loud, **k):
        """notes: "D5:1.5 B4:.5 -:1 …": a name and how many beats, one after another."""
        at = start
        for w in notes.split():
            name, d = w.split(":"); d = float(d)
            if name != "-":
                for one in name.split("+"): self.note(how, one, at, d * 0.96, loud, **k)
            at += d
        return at
    def done(self, seconds=2.1, high=4200):
        """The room: noise that dies away, a little different at each ear, folded round the ring."""
        n = int(seconds * 1.4 * SR); t = np.arange(n) / SR; out = self.dry.copy()
        for c in (0, 1):
            r = np.random.default_rng(90 + c); ir = r.standard_normal(n) * 10 ** (-3 * t / seconds) * np.clip(t / 0.012, 0, 1); ir = _low(ir, high, 2)
            for ms, g in ((11 + 4 * c, 5.0), (23 - 3 * c, 3.6), (37 + 5 * c, 2.7)): ir[int(ms * SR / 1000)] += g
            ir /= np.sqrt((ir ** 2).sum()); full = np.zeros(self.n); full[:n] = ir
            out[c] += np.fft.irfft(np.fft.rfft(self.wet[c]) * np.fft.rfft(full), self.n) * 1.5
        X = np.fft.rfft(out, axis=1); w = np.fft.rfftfreq(self.n, 1 / SR); X *= (w / 34) ** 2 / (1 + (w / 34) ** 2)      # nothing below what a speaker can do
        return np.fft.irfft(X, self.n, axis=1)

# ---- the notes ------------------------------------------------------------------------------------------------------------------------------

PICK = [0, 2, 3, 1, 2, 3, 1, 2]              # which string of the chord, eighth by eighth
def picked(R, bar, chord, loud, pan=-0.28, swing=0.04, only=range(8), room=0.22):
    for i in only:
        R.note(guitar, chord[PICK[i]], bar * 4 + i * 0.5 + (swing if i % 2 else 0), 1.6 if i else 2.6, loud * (1.0 if i in (0, 4) else 0.74), pan=pan, room=room, hard=0.45)

def title():
    """"First Light on the Rows": G, 96 to the minute, 36 bars, 90 seconds. A guitar, then somebody whistles; the marimba answers; strings lift the middle."""
    R = Ring(36, 96)
    G, DF, EM, C, GB, AM, D, GD, CM = ["G2", "D3", "G3", "B3"], ["F#2", "D3", "A3", "D4"], ["E2", "B2", "G3", "D4"], ["C3", "G3", "C4", "E4"], ["B2", "G3", "B3", "D4"], ["A2", "E3", "G3", "C4"], ["D3", "A3", "D4", "F#4"], ["D3", "G3", "B3", "D4"], ["C3", "G3", "D4", "E4"]
    DS = ["D3", "A3", "D4", "G4"]
    a1, a2 = [G, DF, EM, C, GB, C, AM, D], [G, DF, EM, CM, GD, D, G, DS]
    b = [EM, C, G, DF, EM, C, AM, DS]
    song = [G, CM, G, DS] + a1 + a2 + b + a2[:6] + [G, DS]
    assert len(song) == 36
    low = {id(G): "G1", id(DF): "F#1", id(EM): "E1", id(C): "C2", id(GB): "B1", id(AM): "A1", id(D): "D2", id(GD): "D2", id(CM): "C2", id(DS): "D2"}
    for bar, ch in enumerate(song):
        picked(R, bar, ch, 0.34 if bar >= 4 else 0.38)
        if bar >= 4:
            R.note(bass, low[id(ch)], bar * 4, 1.9, 0.40, room=0.06); R.note(bass, low[id(ch)], bar * 4 + 2.5, 1.2, 0.26, room=0.06)
            for q in range(8): R.note(shaker, 40 + q % 3, bar * 4 + q * 0.5 + (0.04 if q % 2 else 0), 0.2, 0.030 if q % 4 == 2 else 0.017, pan=0.35, room=0.15)
            R.note(heart, 60, bar * 4, 0.3, 0.17, room=0.08)
            if bar % 2: R.note(heart, 60, bar * 4 + 2.5, 0.3, 0.10, room=0.08)
    A1 = "D5:1.5 B4:.5 D5:1 G5:1 F#5:1.5 E5:.5 D5:2 E5:1 G5:.5 E5:.5 D5:1 B4:1 C5:1.5 D5:.5 E5:2 D5:1.5 B4:.5 G4:1 B4:1 E5:1.5 D5:.5 C5:1 E5:1 C5:1 B4:.5 A4:.5 C5:1 E5:1 D5:3 -:1"
    A2 = "D5:1.5 B4:.5 D5:1 G5:1 F#5:1.5 E5:.5 D5:2 E5:1 G5:.5 E5:.5 D5:1 B4:1 C5:1.5 D5:.5 E5:2 D5:1 G5:1 B5:1.5 A5:.5 A5:1 F#5:1 E5:1 F#5:1 G5:3 -:1 -:4"
    B = "G5:2 F#5:1 E5:1 E5:1.5 G5:.5 E5:2 D5:2 B4:1 D5:1 A4:3 B4:1 G5:2 A5:1 B5:1 A5:1.5 G5:.5 E5:2 C5:1 E5:1 A5:1 G5:1 G5:2 F#5:2"
    lead = dict(pan=0.12, room=0.42, loose=0.010)
    R.line(whistle, 16, A1, 0.21, **lead)
    R.line(whistle, 48, A2, 0.21, **lead); R.line(piano, 48, A2.replace("5:", "4:").replace("G4:1 B4:1 E4", "G3:1 B3:1 E4"), 0.13, pan=0.2, room=0.3, hard=0.35)
    R.line(piano, 80, B, 0.30, pan=0.15, room=0.32, hard=0.55)
    R.line(whistle, 112, A2, 0.20, **lead)
    # the marimba: small answers where the tune takes a breath
    for at, w in ((0, "-:2 D5:.5 G5:.5 B5:1"), (8, "-:2 B4:.5 D5:.5 G5:1"), (45, "A4:.5 D5:.5 F#5:.5 A5:.5"), (74, "-:.5 B4:.5 D5:.5 G5:.5 A5:.5 G5:.5 D5:.5 B4:.5"), (77.5, "D5:.5"), (92, "-:3 D5:.5 F#5:.5"), (110, "D5:.5 E5:.5 F#5:.5 A5:.5"), (138, "-:.5 B4:.5 D5:.5 G5:.5 B5:1 -:1")):
        R.line(marimba, at, w, 0.20, pan=-0.05, room=0.3, hard=0.6)
    for bar in range(20, 36):                # strings: from the second time round
        ch = song[bar]; up = 0.055 if bar < 28 else 0.045
        for i, name in enumerate(ch[1:]): R.note(strings, name, bar * 4, 4.0, up, pan=(-0.5, 0.0, 0.5)[i], room=0.45, hard=0.4, loose=0.02)
    return R.done(1.9)

def rows():
    """"Long Rows": D, 80 to the minute, 76 bars, 228 seconds. To work by: a guitar that walks, and now and then something else says a word. Nothing in it asks to be followed."""
    R = Ring(76, 80)
    D9, DF, GM, BM, AS, AG, FM, EM = ["D3", "A3", "D4", "E4"], ["F#2", "A3", "D4", "A3"], ["G2", "D3", "F#3", "B3"], ["B2", "F#3", "A3", "D4"], ["A2", "E3", "G3", "D4"], ["G2", "E3", "A3", "C#4"], ["F#2", "C#3", "E3", "A3"], ["E2", "B2", "G3", "D4"]
    one = [D9, DF, GM, GM, BM, AS, GM, AS]; two = [GM, AG, FM, BM, EM, AS, D9, D9]; three = [BM, GM, D9, AS] * 3
    song = one + one + one + two + two + three + one + two + [D9, DF, GM, AS, D9, D9, GM, AS]
    assert len(song) == 76, len(song)
    low = {id(D9): "D2", id(DF): "F#1", id(GM): "G1", id(BM): "B1", id(AS): "A1", id(AG): "G1", id(FM): "F#1", id(EM): "E1"}
    for bar, ch in enumerate(song):
        still = 40 <= bar < 52               # the middle: the guitar rests its hand and plays only what holds the chord
        thin = [0, 3, 5] if still else ([0, 1, 2, 3, 5, 6] if bar % 4 == 3 else range(8))
        picked(R, bar, ch, 0.30 if not still else 0.26, only=thin, swing=0.05)
        if 4 <= bar < 72 and not still:
            R.note(bass, low[id(ch)], bar * 4, 2.6, 0.34, room=0.05)
            if bar % 2: R.note(bass, low[id(ch)], bar * 4 + 3, 0.9, 0.20, room=0.05)
        if 8 <= bar < 40 or 52 <= bar < 68:
            for q in (1, 2, 3, 5, 6, 7): R.note(shaker, 50 + q % 4, bar * 4 + q * 0.5 + (0.05 if q % 2 else 0), 0.2, 0.020 if q in (2, 6) else 0.011, pan=0.4, room=0.18)
        if 16 <= bar < 40 or 52 <= bar < 68: R.note(heart, 60, bar * 4, 0.3, 0.11, room=0.08)
    m = dict(pan=0.30, room=0.36, hard=0.5, loose=0.009); p = dict(pan=-0.02, room=0.38, hard=0.32, loose=0.012)
    # words of the marimba, each two bars, with as much silence after it
    M = ["-:.5 A4:.5 D5:.5 E5:1 D5:.5 A4:1 -:4", "-:.5 F#4:.5 A4:.5 B4:1 A4:.5 F#4:1 -:1 E4:1 F#4:2", "-:1 D5:.5 E5:.5 F#5:1 E5:.5 D5:.5 B4:2 -:2", "-:.5 B4:.5 D5:1 A4:1.5 -:.5 F#4:1 E4:1 D4:2"]
    for bar, i in ((8, 0), (12, 1), (16, 0), (20, 2), (24, 0), (30, 1), (36, 3), (52, 2), (56, 0), (60, 1), (66, 3)): R.line(marimba, bar * 4, M[i], 0.19, **m)
    # and of the piano: slower, lower, and never at the same time
    P = ["F#4+A4:3 E4:1 D4:4", "B3+D4:2 E4:1 F#4:1 A4:4", "A4:1.5 B4:.5 A4:2 F#4:4", "D4+F#4:3 E4:1 E4+G4:2 -:2", "D5:2 C#5:1 A4:1 B4:4", "F#4:1 A4:1 D5:2 B4+D5:4"]
    for bar, i in ((18, 1), (22, 2), (26, 0), (28, 3), (32, 4), (34, 0), (38, 3), (40, 5), (43, 0), (46, 2), (49, 1), (54, 0), (58, 3), (62, 4), (64, 2), (68, 1), (71, 0)): R.line(piano, bar * 4, P[i], 0.25, **p)
    for bar in list(range(24, 52)) + list(range(60, 70)):
        ch = song[bar]; up = 0.050 if 40 <= bar < 52 else 0.034
        for i, name in enumerate(ch[1:]): R.note(strings, name, bar * 4, 4.0, up, pan=(-0.55, 0.05, 0.55)[i], room=0.5, hard=0.3, loose=0.03)
    return R.done(2.4, 3600)

# ---- to a file -----------------------------------------------------------------------------------------------------------------------------

def level(x, rms, top):
    """As loud as `rms` says; what would still stand over `top` is bent, not cut."""
    x = x * (rms / np.sqrt((x ** 2).mean())); k = 0.6 * top; a = np.abs(x)
    return np.where(a <= k, x, np.sign(x) * (k + (top - k) * np.tanh((a - k) / (top - k))))

def write(name, x, quality):
    os.makedirs(OUT, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT) as d:
        p = os.path.join(d, "x.wav")
        with wave.open(p, "wb") as w:
            w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes((np.clip(x.T, -1, 1) * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", p, "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", "-c:a", "libvorbis", "-q:a", str(quality), os.path.join(OUT, name + ".ogg")], check=True)
    heard = subprocess.run(["ffmpeg", "-hide_banner", "-i", os.path.join(OUT, name + ".ogg"), "-af", "volumedetect", "-f", "null", "-"], capture_output=True, text=True).stderr.split("max_volume: ")[-1].split(" dB")[0]
    print(f"{name}.ogg  {x.shape[1] / SR:.2f} s  peak {np.abs(x).max():.3f} (decoded: {10 ** ((float(heard) + 0.05) / 20):.3f}: that one goes into the profile)  rms {20 * np.log10(np.sqrt((x ** 2).mean())):.1f} dB  {os.path.getsize(os.path.join(OUT, name + '.ogg')) / 1024:.0f} KB")

if __name__ == "__main__":
    which = sys.argv[2:] or ["title", "rows"]
    if "title" in which: write("title", level(title(), 0.085, 0.42), 2)
    rng = np.random.default_rng(278)
    if "rows" in which: write("rows", level(rows(), 0.060, 0.30), 1)

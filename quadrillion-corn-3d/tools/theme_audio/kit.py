"""What the music and the sounds of the themes are made with (#291-#293): instruments, drums and rooms worked out from numbers, over those of
tools/build_music.py. No recording, no sample, no generator: there is nothing to license, and a rerun gives the same bytes."""
import math, os, sys, wave
import numpy as np
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import build_music as M
from build_music import SR, hz, kept, piano, guitar, marimba, strings, bass, whistle, shaker, heart, _t, _end, _low
Ring = M.Ring

def seed(n): M.rng = np.random.default_rng(n)
def dice(*k): return np.random.default_rng([int(abs(v) * 1000) % (2 ** 31) for v in k])

# ---- notes: f in hertz (or a name), held in seconds, hard 0..1 -------------------------------------------------------------------------------

def _saws(f, t, apart, bright, most=9000, odd=False, seed_=1, fall=1.0):
    """Saws a hair apart, as sums of sines, so that nothing folds back; `bright`: where they get dull (hertz)."""
    r = dice(f, seed_, len(apart)); x = np.zeros(len(t))
    for a in apart:
        ph0 = r.uniform(0, 6.28)
        for k in range(1, 60, 2 if odd else 1):
            if f * k > most: break
            g = k ** -fall / math.sqrt(1 + (f * k / bright) ** 4)
            if g < 0.002: break
            x += g * np.sin(2 * np.pi * f * k * (1 + a) * t + ph0 * k)
    return x / len(apart)

@kept
def pad(f, held, hard):
    """A warm bank of saws that opens slowly."""
    t = _t(held + 1.5); x = _saws(f, t, (-0.0045, -0.0017, 0.0019, 0.0048), 420 + 1900 * hard)
    return x * np.clip(t / 0.7, 0, 1) ** 1.3 * np.clip((held + 1.5 - t) / 1.5, 0, 1) ** 1.6 * 0.8

@kept
def pluck(f, held, hard):
    """A string of electricity: bright when it is struck, and it closes at once."""
    t = _t(min(1.5, held + 0.5)); x = np.zeros(len(t))
    for a in (-0.0024, 0.0026):
        for k in range(1, 40):
            if f * k > 8000: break
            x += 0.5 / k * np.sin(2 * np.pi * f * k * (1 + a) * t + k * 0.7) * np.exp(-t * (3.2 + k * (3.4 - 2.4 * hard)))
    return _end(x * (1 - np.exp(-t / 0.0015)), held, 0.25)

@kept
def abass(f, held, hard):
    """A bass of one saw and a sine an octave of its own."""
    t = _t(held + 0.12); x = np.zeros(len(t))
    for k in range(1, 24):
        if f * k > 2600: break
        x += (1.0 if k == 1 else 0.62) / k * np.sin(2 * np.pi * f * k * t) * (0.25 + 0.75 * np.exp(-t * (1.6 + k * (1.5 - hard))) if k > 1 else 1)
    return _end(x * (1 - np.exp(-t / 0.004)) * np.exp(-t / 1.8), held, 0.09) * 0.7

@kept
def epiano(f, held, hard):
    """Tines and a pickup: a sine that is bent by itself, less and less, and a small ping on top."""
    long = 3.4 * (220 / f) ** 0.3; t = _t(min(long, held + 0.6)); w = 2 * np.pi * f * t
    x = np.sin(w + (0.35 + 1.5 * hard) * np.exp(-t / (0.35 * long / 3)) * np.sin(w)) * np.exp(-t / (long / 2.6))
    x += 0.16 * (0.4 + hard) * np.sin(w * 14.02) * np.exp(-t / 0.055) * (f * 14 < 12000)
    x *= 1 + 0.10 * np.sin(2 * np.pi * 4.6 * t)
    return _end(x * (1 - np.exp(-t / 0.002)), held, 0.3) * 0.75

@kept
def glass(f, held, hard):
    """Struck glass: a bell of two sines that bend each other."""
    t = _t(min(3.2, held + 1.4)); w = 2 * np.pi * f * t
    x = np.sin(w + 1.3 * hard * np.exp(-t / 0.5) * np.sin(3.5 * w)) * np.exp(-t / 0.75) + 0.3 * np.sin(2.0 * w) * np.exp(-t / 0.4)
    return x * (1 - np.exp(-t / 0.0012)) * 0.6

@kept
def lead(f, held, hard):
    """A voice of a synthesiser: hollow, a little late with its sway, and it slides into its note."""
    t = _t(held + 0.16); sway = 0.0045 * np.sin(2 * np.pi * 5.4 * t) * np.clip((t - 0.28) / 0.4, 0, 1); slide = -0.055 * np.exp(-t / 0.028)
    ph = 2 * np.pi * f * np.cumsum(1 + sway + slide) / SR; x = np.zeros(len(t))
    for k in range(1, 26):
        if f * k > 7000: break
        g = (1.0 if k % 2 else 0.42) / k / math.sqrt(1 + (f * k / (1200 + 2600 * hard)) ** 2)
        x += g * (np.sin(k * ph) + 0.6 * np.sin(k * ph * 1.0032 + k)) / 1.6
    return x * np.clip(t / 0.018, 0, 1) * np.clip((held + 0.16 - t) / 0.16, 0, 1) ** 1.3

@kept
def reed(f, held, hard):
    """A low reed far off: odd partials and breath."""
    t = _t(held + 0.2); sway = 0.003 * np.sin(2 * np.pi * 4.8 * t) * np.clip((t - 0.35) / 0.6, 0, 1); ph = 2 * np.pi * f * np.cumsum(1 + sway) / SR; x = np.zeros(len(t))
    for k, g in ((1, 1.0), (2, 0.07), (3, 0.46), (4, 0.05), (5, 0.22), (7, 0.10), (9, 0.05)):
        if f * k < 6000: x += g * np.exp(-f * k / (900 + 2400 * hard)) * np.sin(k * ph)
    x += 0.05 * (_low(dice(f, 5).standard_normal(len(t)), 2600, 2))
    return x * np.clip(t / 0.07, 0, 1) * np.clip((held + 0.2 - t) / 0.2, 0, 1) ** 1.4 * 0.8

@kept
def flute(f, held, hard):
    """A wooden flute: nearly a sine, with air round it."""
    t = _t(held + 0.16); sway = 0.0035 * np.sin(2 * np.pi * 4.9 * t) * np.clip((t - 0.3) / 0.5, 0, 1); ph = 2 * np.pi * f * np.cumsum(1 + sway - 0.012 * np.exp(-t / 0.03)) / SR
    x = np.sin(ph) + 0.24 * np.sin(2 * ph) + 0.09 * np.sin(3 * ph) + 0.03 * np.sin(4 * ph)
    air = dice(f, 6).standard_normal(len(t)); air = _low(air, min(9000, f * 3.2), 2) - _low(air, f * 0.8, 2)
    puff = np.exp(-t / 0.035); return (x + air * (0.07 + 0.35 * puff)) * np.clip(t / 0.045, 0, 1) * np.clip((held + 0.16 - t) / 0.16, 0, 1) ** 1.2 * 0.75

@kept
def kalimba(f, held, hard):
    t = _t(1.8); d = 0.55 * (330 / f) ** 0.4; x = np.sin(2 * np.pi * f * t) * np.exp(-t / d) + 0.22 * np.sin(2 * np.pi * 5.4 * f * t) * np.exp(-t / 0.05) + 0.10 * np.sin(2 * np.pi * 2.0 * f * t) * np.exp(-t / (d * 0.5))
    n = int(0.012 * SR); x[:n] += 0.5 * hard * _low(dice(f, 7).standard_normal(n), 2400, 2) * np.exp(-_t(0.012)[:n] / 0.003)
    return x * (1 - np.exp(-t / 0.0012))

@kept
def pizz(f, held, hard):
    t = _t(0.6); x = np.zeros(len(t))
    for k in range(1, 9):
        if f * k < 5000: x += k ** -1.4 * np.sin(2 * np.pi * f * k * t + k) * np.exp(-t * (6 + 5 * k) * (f / 220) ** 0.4)
    return x * (1 - np.exp(-t / 0.003))

def chip(duty):
    """A voice of an old machine for games: a pulse, `duty` of its time up."""
    @kept
    def voice(f, held, hard):
        t = _t(held + 0.03); sway = 0.006 * np.sin(2 * np.pi * 6 * t) * np.clip((t - 0.22) / 0.2, 0, 1); ph = 2 * np.pi * f * np.cumsum(1 + sway) / SR; x = np.zeros(len(t))
        for k in range(1, 40):
            if f * k > 9000: break
            x += 2 / (np.pi * k) * math.sin(math.pi * k * duty) * np.cos(k * ph)
        return x * np.clip(t / 0.003, 0, 1) * np.clip((held + 0.03 - t) / 0.03, 0, 1) * (0.55 + 0.45 * np.exp(-t / (0.10 + 0.3 * hard)))
    voice.__name__ = "chip%d" % round(duty * 1000); return voice

@kept
def organ(f, held, hard):
    t = _t(held + 0.25); x = np.zeros(len(t))
    for k, g in ((0.5, 0.35), (1, 1.0), (2, 0.55), (3, 0.30), (4, 0.18), (6, 0.08)): x += g * np.sin(2 * np.pi * f * k * t + k) * (1 + 0.12 * np.sin(2 * np.pi * 5.6 * t + k))
    return x * np.clip(t / 0.05, 0, 1) * np.clip((held + 0.25 - t) / 0.25, 0, 1) * 0.5

# ---- what is struck: f says which one of its kind --------------------------------------------------------------------------------------------

def _burst(n, lo, hi, k): x = dice(k, lo).standard_normal(n); return _low(x, hi, 3) - _low(x, lo, 3)

@kept
def kick(f, held, hard):
    t = _t(0.34); return np.sin(2 * np.pi * np.cumsum(f * 0.8 + (90 + 110 * hard) * np.exp(-t / 0.022)) / SR) * np.exp(-t / 0.10) * (1 - np.exp(-t / 0.0012))
@kept
def snare(f, held, hard):
    """With the room of a big empty tank, cut off."""
    t = _t(0.34); x = _burst(len(t), 900, 7000, f) * (0.7 * np.exp(-t / 0.05) + 0.3 * hard * (t < 0.2)) * np.clip((0.24 - t) / 0.03, 0, 1)
    return 0.55 * x + 0.8 * np.sin(2 * np.pi * np.cumsum(176 + 60 * np.exp(-t / 0.012)) / SR) * np.exp(-t / 0.055)
@kept
def hat(f, held, hard):
    t = _t(0.05 + 0.18 * hard); x = dice(f, 3).standard_normal(len(t)); x = x - _low(x, 7000, 4); return _low(x, 13000, 2) * np.exp(-t / (0.012 + 0.05 * hard)) * np.clip(t / 0.001, 0, 1)
@kept
def rim(f, held, hard):
    t = _t(0.09); return (np.sin(2 * np.pi * 1720 * t) + 0.6 * np.sin(2 * np.pi * 480 * t)) * np.exp(-t / 0.011) * (1 - np.exp(-t / 0.0006))
@kept
def relay(f, held, hard):
    """A switch in a grey box: it goes over, and lies."""
    n = int(0.05 * SR); x = _burst(n, 1200, 5200, f); t = np.arange(n) / SR
    return (x * np.exp(-t / 0.0022) + 0.5 * np.roll(x * np.exp(-t / 0.0016), int((0.011 + 0.002 * (f % 3)) * SR)) + 0.35 * np.sin(2 * np.pi * (300 + 20 * (f % 5)) * t) * np.exp(-t / 0.009)) * 0.8
@kept
def clank(f, held, hard):
    """Iron a long way off."""
    t = _t(1.6); x = np.zeros(len(t)); r = dice(f, 11)
    for k in (1.0, 1.47, 2.09, 2.56, 3.41, 4.2): x += r.uniform(0.4, 1) / k * np.sin(2 * np.pi * f * k * t + k) * np.exp(-t * (2.2 + 1.7 * k))
    return x * (1 - np.exp(-t / 0.003)) * 0.6
@kept
def steam(f, held, hard):
    t = _t(max(0.3, held)); x = _burst(len(t), 1800, 6500, f); return x * np.clip(t / (0.25 * t[-1]), 0, 1) * np.clip((t[-1] - t) / (0.7 * t[-1]), 0, 1) ** 1.6 * 0.5
@kept
def brush(f, held, hard):
    t = _t(0.22); return _burst(len(t), 1500, 7000, f) * np.clip(t / 0.02, 0, 1) * np.exp(-t / 0.06) * 0.6
@kept
def wood(f, held, hard):
    t = _t(0.12); return (np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2.71 * f * t)) * np.exp(-t / 0.018) * (1 - np.exp(-t / 0.0007))
@kept
def clap(f, held, hard):
    t = _t(0.2); x = _burst(len(t), 900, 5200, f); e = sum(np.where(t >= a, np.exp(-(t - a) / 0.006), 0) for a in (0, 0.011, 0.021)) * 0.6 + np.where(t >= 0.03, np.exp(-(t - 0.03) / 0.045), 0); return x * e * 0.6
@kept
def drone(f, held, hard):
    """Something large that runs, two floors down."""
    t = _t(held + 2.0); x = sum(g * np.sin(2 * np.pi * f * k * (1 + d) * t + k) for k, g, d in ((1, 1.0, 0), (1, 0.7, 0.0031), (2, 0.35, -0.0012), (3, 0.16, 0.0009), (4, 0.05, 0)))
    return x * np.clip(t / 2.0, 0, 1) * np.clip((held + 2.0 - t) / 2.0, 0, 1) * 0.5

# ---- what is done to the whole ring (each of them closes as the ring does) -------------------------------------------------------------------

def tape(x, much=0.0016, turns=23):
    """An old tape: the pitch leans to and fro, a whole number of times."""
    n = x.shape[1]; i = np.arange(n); at = (i + much * SR / (2 * np.pi * turns / (n / SR)) * np.sin(2 * np.pi * turns * i / n) + much * 0.25 * SR / (2 * np.pi * 7 * turns / (n / SR)) * np.sin(2 * np.pi * 7 * turns * i / n)) % n
    return np.stack([np.interp(at, np.arange(n + 1), np.append(c, c[0])) for c in x])
def duck(x, beat, much=0.5, back=0.75):
    """It bows to the drum at each beat and comes back."""
    n = x.shape[1]; at = (np.arange(n) / SR / beat) % 1.0; return x * (1 - much * np.clip(1 - at / back, 0, 1) ** 1.6 * np.clip(at / 0.02, 0, 1))
def dull(x, f, order=2):
    n = x.shape[1]; X = np.fft.rfft(x, axis=1); return np.fft.irfft(X / (1 + (np.fft.rfftfreq(n, 1 / SR) / f) ** 2) ** (order / 2), n, axis=1)
def bright(x, f, much):
    n = x.shape[1]; X = np.fft.rfft(x, axis=1); w = np.fft.rfftfreq(n, 1 / SR); return np.fft.irfft(X * (1 + much * (w / f) ** 2 / (1 + (w / f) ** 2)), n, axis=1)
def hiss(x, much, lo=900, hi=6000, k=5):
    """What a tape says when nobody plays."""
    n = x.shape[1]
    for c in (0, 1):
        s = np.random.default_rng([k, c]).standard_normal(n); S = np.fft.rfft(s); w = np.fft.rfftfreq(n, 1 / SR); S *= (w / lo) ** 2 / (1 + (w / lo) ** 2) / (1 + (w / hi) ** 2); x[c] = x[c] + much * np.fft.irfft(S, n)
    return x

def beats(R, how, bar, pattern, loud, steps=16, f=50, bars=4, pan=0.0, room=0.1, hard=0.5, loose=0.003, swing=0.0):
    """One bar of something struck: "x...o..." an x loud, an o soft."""
    for i, c in enumerate(pattern):
        if c in "xo": R.note(how, f + i % 4, bar * bars + i * bars / len(pattern) + (swing if i % 2 else 0), 0.2, loud * (1.0 if c == "x" else 0.5), pan=pan, room=room, hard=hard, loose=loose)

#!/usr/bin/env python3
"""Original sound effects and the ambience bed, synthesised from nothing but the
Python standard library (wave, math, random). No samples, no downloads, so there is
nothing to license: every file in assets/audio/ is generated here and is CC0.

Deterministic: each sound has a fixed seed, so a rerun writes the same bytes.
  python3 quadrillion-corn/tools/audio/build_sfx.py

Design (design/AUDIO_DIRECTION.md): quiet, warm, short. Every one-shot peaks at
about -3 dBFS before the mix buses; the loop is far quieter. Sounds that repeat
(hit, pickup, step) come in several variants so the same sample is not struck twice
in a row.
"""
import math
import random
import struct
import wave
import os

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio")
SR = 44100
PEAK = 0.70   # -3.1 dBFS


def env_ad(n, attack, decay_t):
    """Linear attack, exponential decay. n samples."""
    out = []
    a = max(1, int(attack * SR))
    for i in range(n):
        t = i / SR
        g = (i / a) if i < a else 1.0
        g *= math.exp(-(t - attack) / decay_t) if t > attack else 1.0
        out.append(g)
    return out


def sine(freq, n, phase=0.0):
    return [math.sin(2 * math.pi * freq * i / SR + phase) for i in range(n)]


def sweep(f0, f1, n):
    out, ph = [], 0.0
    for i in range(n):
        f = f0 + (f1 - f0) * (i / max(1, n - 1))
        ph += 2 * math.pi * f / SR
        out.append(math.sin(ph))
    return out


def noise(rng, n):
    return [rng.uniform(-1.0, 1.0) for _ in range(n)]


def lowpass(x, cutoff):
    a = 1.0 - math.exp(-2 * math.pi * cutoff / SR)
    y, s = [], 0.0
    for v in x:
        s += a * (v - s)
        y.append(s)
    return y


def highpass(x, cutoff):
    lp = lowpass(x, cutoff)
    return [v - l for v, l in zip(x, lp)]


def mul(a, b):
    return [x * y for x, y in zip(a, b)]


def add(*sigs):
    n = max(len(s) for s in sigs)
    out = [0.0] * n
    for s in sigs:
        for i, v in enumerate(s):
            out[i] += v
    return out


def scale(x, g):
    return [v * g for v in x]


def fade_edges(x, ms=3.0):
    k = int(ms / 1000 * SR)
    x = list(x)
    for i in range(min(k, len(x))):
        g = i / k
        x[i] *= g
        x[-1 - i] *= g
    return x


def normalise(x, peak=PEAK):
    m = max(1e-9, max(abs(v) for v in x))
    return [v * peak / m for v in x]


def write(name, x, sr=SR):
    # no DC offset in anything we ship: a constant push on the speaker is a click at both ends
    mean = sum(x) / len(x)
    x = [v - mean for v in x]
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(b"".join(struct.pack("<h", max(-32767, min(32767, int(v * 32767)))) for v in x))
    return path


def note(freq, dur, decay, attack=0.004, partials=((1.0, 1.0),)):
    n = int(dur * SR)
    e = env_ad(n, attack, decay)
    s = add(*[scale(sine(freq * mult, n), amp) for mult, amp in partials])
    return mul(s, e)


def bell(freq, dur=0.5, decay=0.14):
    # slightly inharmonic partials make it read as a small bell, not a beep
    return note(freq, dur, decay, partials=((1.0, 1.0), (2.01, 0.45), (3.02, 0.2), (4.2, 0.1)))


# --- the sounds ---------------------------------------------------------------------

def hit(seed):
    rng = random.Random(seed)
    n = int(0.11 * SR)
    swish = mul(lowpass(highpass(noise(rng, n), 600), 3200 + 300 * (seed % 3)), env_ad(n, 0.004, 0.035))
    thump = mul(sweep(190 - 12 * (seed % 3), 95, n), env_ad(n, 0.002, 0.04))
    return normalise(fade_edges(add(scale(swish, 0.55), scale(thump, 0.9))))


def swing(seed):
    rng = random.Random(seed)
    n = int(0.16 * SR)
    # band-pass noise whose centre sweeps down: a blade through air
    out, s1, s2 = [], 0.0, 0.0
    for i in range(n):
        f = 3600 - 2400 * (i / n)
        a = 1.0 - math.exp(-2 * math.pi * f / SR)
        v = rng.uniform(-1, 1)
        s1 += a * (v - s1)
        s2 += a * (s1 - s2)
        out.append(s1 - s2)
    return normalise(fade_edges(mul(out, env_ad(n, 0.02, 0.06))), 0.5)


def drop(seed):
    n = int(0.12 * SR)
    f0 = 560 - 40 * seed
    s = mul(sweep(f0, f0 * 0.55, n), env_ad(n, 0.002, 0.045))
    rng = random.Random(seed)
    click = mul(highpass(noise(rng, n), 1500), env_ad(n, 0.001, 0.008))
    return normalise(fade_edges(add(s, scale(click, 0.25))))


def pickup(seed):
    base = [660, 700, 740][seed % 3]
    a = note(base, 0.09, 0.03, 0.005)
    b = note(base * 1.5, 0.12, 0.05, 0.005)
    out = add(a, [0.0] * int(0.05 * SR) + b)
    return normalise(fade_edges(out))


def sale(seed):
    base = [1320, 1480][seed % 2]
    return normalise(fade_edges(add(bell(base, 0.35, 0.09), [0.0] * int(0.07 * SR) + bell(base * 1.5, 0.45, 0.12))))


def key():
    parts = []
    for i, f in enumerate([523.25, 659.25, 783.99, 1046.5]):
        parts.append([0.0] * int(0.085 * i * SR) + bell(f, 0.55, 0.16))
    return normalise(fade_edges(add(*parts)))


def upgrade():
    parts = []
    for i, f in enumerate([440.0, 554.37, 659.25]):
        parts.append([0.0] * int(0.09 * i * SR) + bell(f, 0.45, 0.12))
    return normalise(fade_edges(add(*parts)))


def gate():
    rng = random.Random(77)
    n = int(0.45 * SR)
    creak = []
    ph = 0.0
    for i in range(n):
        f = 140 + 60 * math.sin(2 * math.pi * 7 * i / SR) + 90 * (i / n)
        ph += 2 * math.pi * f / SR
        creak.append(math.sin(ph) * 0.6 + (rng.uniform(-1, 1) * 0.25))
    creak = mul(lowpass(creak, 900), env_ad(n, 0.05, 0.3))
    thunk = [0.0] * int(0.34 * SR) + mul(sweep(130, 60, int(0.1 * SR)), env_ad(int(0.1 * SR), 0.002, 0.05))
    return normalise(fade_edges(add(creak, thunk)))


def popcorn(seed):
    rng = random.Random(seed)
    n = int(0.06 * SR)
    click = mul(highpass(noise(rng, n), 1200), env_ad(n, 0.0005, 0.007))
    body = mul(sweep(1100 - 120 * seed, 640, n), env_ad(n, 0.001, 0.02))
    return normalise(fade_edges(add(scale(click, 0.7), body)))


def step(seed):
    rng = random.Random(100 + seed)
    n = int(0.085 * SR)
    return normalise(fade_edges(mul(lowpass(noise(rng, n), 1300 - 150 * seed), env_ad(n, 0.004, 0.03))), 0.45)


def ui(kind):
    f = {"tap": 880, "open": 740, "close": 620}[kind]
    return normalise(fade_edges(note(f, 0.07, 0.02, 0.003)), 0.5)


def leaf(seed):
    rng = random.Random(900 + seed)
    n = int(0.5 * SR)
    x = highpass(lowpass(noise(rng, n), 4200), 1800)
    e = [0.0] * n
    for _ in range(9):  # a handful of tiny rustles
        c = rng.randint(0, n - 4000)
        for i in range(2600):
            e[c + i] += math.exp(-i / 700.0) * rng.uniform(0.3, 1.0)
    return normalise(fade_edges(mul(x, e), 8), 0.35)


def wind_loop():
    """9 s seamless bed at 22.05 kHz: low-passed noise breathing slowly. The last
    second is crossfaded into the first (equal power) so the loop has no seam."""
    sr = 22050
    rng = random.Random(4242)
    total = 10 * sr
    x = [rng.uniform(-1, 1) for _ in range(total)]
    a = 1.0 - math.exp(-2 * math.pi * 520 / sr)
    s, lp = 0.0, []
    for v in x:
        s += a * (v - s)
        lp.append(s)
    lp = [v * (0.55 + 0.45 * math.sin(2 * math.pi * 0.11 * i / sr) * math.sin(2 * math.pi * 0.047 * i / sr + 1.0)) for i, v in enumerate(lp)]
    cf = sr  # 1 s crossfade
    keep = total - cf
    out = lp[:keep]
    for i in range(cf):
        t = i / cf
        g_in, g_out = math.sin(t * math.pi / 2), math.cos(t * math.pi / 2)
        out[i] = out[i] * g_in + lp[keep + i] * g_out
    m = max(abs(v) for v in out)
    out = [v * 0.12 / m for v in out]   # a quiet bed: peak ~ -18 dBFS
    return out, sr


def main():
    made = []
    for i in range(3):
        made.append(write(f"hit_{i + 1}", hit(i + 1)))
        made.append(write(f"pickup_{i + 1}", pickup(i)))
        made.append(write(f"step_{i + 1}", step(i + 1)))
    for i in range(2):
        made.append(write(f"drop_{i + 1}", drop(i + 1)))
        made.append(write(f"sale_{i + 1}", sale(i)))
        made.append(write(f"pop_{i + 1}", popcorn(i + 1)))
        made.append(write(f"leaf_{i + 1}", leaf(i + 1)))
    made.append(write("swing_1", swing(1)))
    made.append(write("swing_2", swing(2)))
    made.append(write("key", key()))
    made.append(write("upgrade", upgrade()))
    made.append(write("gate", gate()))
    for k in ("tap", "open", "close"):
        made.append(write("ui_" + k, ui(k)))
    wind, sr = wind_loop()
    made.append(write("wind_loop", wind, sr))
    for p in made:
        print(os.path.basename(p), os.path.getsize(p))


if __name__ == "__main__":
    main()

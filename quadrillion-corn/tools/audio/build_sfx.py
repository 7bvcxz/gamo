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


# --- one voice for each tool (#192). A swing lands 5 ticks (1/6 s) after it starts, so a tool that throws or fires has both halves in
# one file: the launch at 0 and the arrival at CONTACT. What is heard lands with what is seen.
CONTACT = 5.0 / 30.0


def at(sec, x):
    return [0.0] * int(sec * SR) + x


def band(rng, n, f0, f1):
    """Noise through a band whose centre moves from f0 to f1."""
    out, s1, s2 = [], 0.0, 0.0
    for i in range(n):
        a = 1.0 - math.exp(-2 * math.pi * (f0 + (f1 - f0) * i / n) / SR)
        s1 += a * (rng.uniform(-1, 1) - s1)
        s2 += a * (s1 - s2)
        out.append(s1 - s2)
    return out


def boom(rng, f0, f1, dur, decay, grit):
    n = int(dur * SR)
    e = env_ad(n, 0.003, decay)
    return add(mul(sweep(f0, f1, n), e), scale(mul(lowpass(noise(rng, n), 900), env_ad(n, 0.002, decay * 0.5)), grit))


def tool_pitchfork():
    rng = random.Random(201)
    n = int(0.17 * SR)
    stab = mul(band(rng, n, 900, 2600), env_ad(n, 0.05, 0.05))
    ring = add(note(1870, 0.22, 0.045, 0.001), scale(note(2790, 0.22, 0.03, 0.001), 0.5))
    return normalise(fade_edges(add(scale(stab, 1.4), at(CONTACT, scale(ring, 0.35)), at(CONTACT, scale(hit(1), 0.6)))), 0.6)


def tool_knife():
    rng = random.Random(202)
    n = int(0.18 * SR)
    slice_ = mul(highpass(band(rng, n, 5200, 2400), 1200), env_ad(n, 0.06, 0.05))
    zing = note(3300, 0.24, 0.05, 0.001, partials=((1.0, 1.0), (1.52, 0.5)))
    return normalise(fade_edges(add(scale(slice_, 2.0), at(CONTACT - 0.03, scale(zing, 0.22)))), 0.55)


def tool_boomerang():
    rng = random.Random(203)
    n = int(0.42 * SR)
    whirr = band(rng, n, 1300, 2100)
    beat = [0.25 + 0.75 * abs(math.sin(math.pi * 13.0 * i / SR)) for i in range(n)]
    return normalise(fade_edges(mul(mul(whirr, beat), env_ad(n, 0.05, 0.22)), 12.0), 0.5)


def tool_grenade():
    rng = random.Random(204)
    thoomp = boom(rng, 330, 120, 0.16, 0.05, 0.3)
    burst = boom(rng, 210, 80, 0.30, 0.09, 0.9)
    return normalise(fade_edges(add(scale(thoomp, 0.8), at(CONTACT, burst))))


def tool_cannon():
    rng = random.Random(205)
    shot = boom(rng, 150, 48, 0.40, 0.13, 1.0)
    fall = boom(rng, 110, 45, 0.45, 0.14, 0.7)
    return normalise(fade_edges(add(shot, at(CONTACT, scale(fall, 0.9)))))


def tool_laser():
    n0 = int(CONTACT * SR)
    charge = mul(sweep(420, 1700, n0), [0.35 * (i / n0) for i in range(n0)])
    n1 = int(0.30 * SR)
    ph, beam = 0.0, []
    for i in range(n1):
        f = 1500 - 900 * (i / n1) + 60 * math.sin(2 * math.pi * 38 * i / SR)
        ph += 2 * math.pi * f / SR
        beam.append(math.sin(ph) + 0.35 * math.sin(2 * ph) + 0.18 * math.sin(3 * ph))
    return normalise(fade_edges(add(charge, at(CONTACT, mul(beam, env_ad(n1, 0.004, 0.10))))), 0.55)


def tool_airstrike():
    rng = random.Random(207)
    n = int(0.62 * SR)
    drone, ph = [], 0.0
    for i in range(n):
        t = i / SR
        near = math.exp(-((t - CONTACT) / 0.16) ** 2)           # it passes overhead on the contact, and its note falls as it goes
        ph += 2 * math.pi * (122 - 26 * min(1.0, t / 0.4)) / SR
        drone.append(near * (math.sin(ph) + 0.6 * math.sin(2 * ph) + 0.4 * math.sin(3 * ph) + 0.25 * math.sin(5 * ph)))
    pops = [at(CONTACT + 0.028 * k, scale(boom(rng, 230 - 14 * k, 95, 0.20, 0.05, 0.8), 0.55)) for k in range(5)]
    return normalise(fade_edges(add(scale(lowpass(drone, 2200), 0.7), *pops)))


def tool_giant_bomb():
    rng = random.Random(208)
    n0 = int(CONTACT * SR)
    whistle = mul(sweep(1500, 620, n0), [0.22 * (1.0 - abs(2.0 * i / n0 - 1.0)) for i in range(n0)])
    blast = add(boom(rng, 96, 32, 0.78, 0.24, 1.3), scale(boom(rng, 60, 38, 0.78, 0.30, 0.0), 0.6))
    return normalise(fade_edges(add(whistle, at(CONTACT, blast)), 20.0))


def rake():
    rng = random.Random(209)
    parts = []
    for k in range(5):
        n = int(0.06 * SR)
        parts.append(at(0.038 * k, mul(highpass(band(rng, n, 2300 - 180 * k, 1500), 500), env_ad(n, 0.003, 0.016))))
    return normalise(fade_edges(add(*parts)), 0.45)


def vacuum():
    rng = random.Random(210)
    n = int(0.34 * SR)
    air = mul(band(rng, n, 500, 2400), [math.sin(math.pi * i / n) ** 0.7 for i in range(n)])
    hum = mul(sweep(150, 260, n), [0.12 * math.sin(math.pi * i / n) for i in range(n)])
    return normalise(fade_edges(add(scale(air, 1.3), hum), 12.0), 0.42)


def golden_found():
    # higher and longer than the key (C E G C) and the upgrade (A C# E): an open fifth that keeps ringing, with a shimmer over it
    parts = [scale(note(329.63, 0.95, 0.35, 0.03), 0.35)]
    for i, f in enumerate([1318.51, 1975.53, 2637.02, 3951.07]):
        parts.append(at(0.075 * i, scale(bell(f, 0.95 - 0.075 * i, 0.26), 1.0 - 0.14 * i)))
    x = add(*parts)
    return normalise(fade_edges([v * (0.86 + 0.14 * math.sin(2 * math.pi * 9.0 * i / SR)) for i, v in enumerate(x)], 25.0))


def golden_pickup():
    return normalise(fade_edges(add(bell(1975.53, 0.5, 0.12), at(0.09, bell(2637.02, 0.55, 0.18)), scale(note(659.25, 0.4, 0.12), 0.4)), 12.0))


def main():
    made = []
    for f in (tool_pitchfork, tool_knife, tool_boomerang, tool_grenade, tool_cannon, tool_laser, tool_airstrike, tool_giant_bomb, rake, vacuum, golden_found, golden_pickup):
        made.append(write(f.__name__, f()))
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

#!/usr/bin/env python3
"""Every sound of Quadrillion Corn (3D), made from nothing but the Python standard library: no samples and no downloads, so there is nothing to license.
Each sound has its own seed, so a rerun writes the same bytes.
  python3 quadrillion-corn-3d/tools/build_sfx.py [folder]
Every file peaks at PEAK; how loud each is played, and that all together never clip, is src/view/sound.gd's.
"""
import math, os, random, struct, sys, wave
SR = 44100
PEAK = 0.5
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds")

def n_of(s): return int(s * SR)
def fall(n, attack, decay):
    a = max(1, n_of(attack))
    return [(i / a if i < a else math.exp(-(i - a) / SR / decay)) for i in range(n)]
def tone(f0, f1, n, curve=1.0):
    out, ph = [], 0.0
    for i in range(n):
        ph += 2 * math.pi * (f0 + (f1 - f0) * (i / n) ** curve) / SR
        out.append(math.sin(ph))
    return out
def noise(rng, n): return [rng.uniform(-1, 1) for _ in range(n)]
def low(x, hz):
    a, s, out = 1 - math.exp(-2 * math.pi * hz / SR), 0.0, []
    for v in x: s += a * (v - s); out.append(s)
    return out
def band(x, lo, hi):
    y = low(low(x, hi), hi); z = low(y, lo)
    return [a - b for a, b in zip(y, z)]
def mul(x, e, g=1.0): return [a * b * g for a, b in zip(x, e)]
def mix(length, *parts):                     # parts: (start in seconds, samples)
    out = [0.0] * n_of(length)
    for at, x in parts:
        k = n_of(at)
        for i, v in enumerate(x):
            if k + i < len(out): out[k + i] += v
    return out
def save(name, x):
    top = max(abs(v) for v in x); tail = n_of(0.008)
    x = [v / top * PEAK * min(1.0, (len(x) - i) / tail) for i, v in enumerate(x)]
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(v * 32767)) for v in x))

def rustle(rng, length, lo, hi, grains):     # dry leaves: many short ticks of coloured noise
    parts = []
    for _ in range(grains):
        d = rng.uniform(0.008, 0.03); n = n_of(d)
        parts.append((rng.uniform(0, 1) ** 1.6 * (length - d), mul(band(noise(rng, n), lo, hi), fall(n, 0.002, d / 3), rng.uniform(0.3, 1))))
    return mix(length, *parts)

def wind():
    """Eight seconds that close: air that swells and falls, and dry leaves that answer it. At half the rate, for there is nothing high in it."""
    global SR
    full, SR = SR, 22050
    r = random.Random(1100); long, over = 8.0, 1.0
    n, m = n_of(long), n_of(over)
    air = band(noise(r, n + m), 120, 620); leaves = band(noise(r, n + m), 1500, 4200)
    out = []
    for i in range(n + m):
        t = 2 * math.pi * i / n              # whole waves in the loop, so that the swell closes too
        swell = 0.62 + 0.26 * math.sin(t + 0.6) + 0.12 * math.sin(3 * t + 2.0)
        out.append(air[i] * swell + 0.45 * leaves[i] * swell * swell * (0.75 + 0.25 * math.sin(11 * t)))
    for i in range(m):                       # the end runs into the beginning
        k = i / m
        out[i] = out[i] * math.sqrt(k) + out[n + i] * math.sqrt(1 - k)
    out = out[:n]; top = max(abs(v) for v in out)
    with wave.open(os.path.join(OUT, "wind.wav"), "wb") as w:      # not through save(): that lets the end die away
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(v / top * PEAK * 32767)) for v in out))
    SR = full

def round_and_round(name, long, rate, tones, noises, seed):
    """A sound that closes: every tone and every swell has whole waves in it, and the noise runs into its own beginning. A browser does not go round by itself:
    the engine begins the sound anew each time it has come to its end, some milliseconds late. So a round is several seconds long, and at its seam the tones
    pass through nought and the noise is between two swells: nothing is torn there. At a low rate: it is played softly, as fast as the thing it belongs to goes. tones: (hertz, how much); noises: (from, to, how much, swells a second, how sharp the swells are)."""
    global SR
    full, SR = SR, rate
    r = random.Random(seed); n, m = n_of(long), n_of(long * 0.25)
    out = [sum(g * math.sin(2 * math.pi * f * i / SR) for f, g in tones) for i in range(n)]
    for f, _ in tones: assert abs(f * long - round(f * long)) < 1e-6, (name, f)
    for lo, hi, g, swells, sharp in noises:
        assert abs(swells * long - round(swells * long)) < 1e-6, (name, swells)
        x = band(noise(r, n + m), lo, hi); top = max(abs(v) for v in x)
        for i in range(m): k = i / m; x[i] = x[i] * math.sqrt(k) + x[n + i] * math.sqrt(1 - k)
        for i in range(n): out[i] += g * x[i] / top * (0.5 - 0.5 * math.cos(2 * math.pi * swells * i / SR)) ** sharp
    top = max(abs(v) for v in out)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(v / top * PEAK * 32767)) for v in out))
    SR = full

def machines():
    """What works by itself (#283): a small cart that hums, its reel, and what it says of itself in chirps of two or three notes. Which is heard when, how loud and
    how far is data/voices.json's. Each has a moment of nothing before it: in a browser a sound that has a place is silent until the engine's next tick."""
    late = lambda parts: [(at + 0.03, x) for at, x in parts]
    round_and_round("motor", 6.0, 11025, [(75, 0.30), (150, 0.42), (225, 0.34), (300, 0.20), (450, 0.10)], [(500, 1900, 0.42, 10, 1.0), (1800, 4200, 0.14, 20, 3.0)], 1400)
    round_and_round("reel", 4.8, 16000, [(330, 0.05), (660, 0.04)], [(1600, 5200, 0.85, 17.5, 2.2), (500, 1500, 0.30, 17.5, 1.0)], 1410)
    for k in range(3):                       # its blades through a stalk: two small clicks close together, and a little husk
        r = random.Random(1420 + k); s = n_of(0.022)
        snap = lambda f, g: mul(band(noise(r, s), f, f * 3.2), fall(s, 0.0006, 0.005), g)
        save(f"snip_{k + 1}", mix(0.23, *late([(0, snap(1500 + 180 * k, 1.8)), (0.034 + 0.004 * k, snap(1900 + 140 * k, 2.2)), (0.03, [0.55 * v for v in rustle(r, 0.16, 1300, 4600, 18)])])))
    for k in range(3):                       # a cob on the others in a wooden crate
        r = random.Random(1430 + k); n = n_of(0.09); f = 215 + 34 * k
        save(f"crate_{k + 1}", mix(0.16, *late([(0, mul(tone(f, f * 0.66, n, 0.5), fall(n, 0.001, 0.018))), (0, mul(tone(f * 2.7, f * 2.5, n), fall(n, 0.0008, 0.010), 0.32)), (0, mul(band(noise(r, n), 600, 2600), fall(n, 0.0008, 0.007), 0.7))])))
    r = random.Random(1440)                  # the crate tips: wood on wood, and it comes to rest again
    save("tip", mix(0.62, (0, mul(tone(150, 235, n_of(0.17), 0.8), [math.sin(math.pi * i / n_of(0.17)) ** 2 * (0.6 + 0.4 * math.sin(2 * math.pi * 46 * i / SR)) for i in range(n_of(0.17))], 0.5)), (0.15, mul(tone(240, 150, n_of(0.09), 0.5), fall(n_of(0.09), 0.001, 0.02), 0.9)),
        (0.50, mul(tone(190, 128, n_of(0.10), 0.5), fall(n_of(0.10), 0.001, 0.022), 1.0)), (0.10, [0.30 * v for v in rustle(r, 0.30, 700, 2600, 40)])))
    def says(name, notes):                   # a round, small voice: each note slides a little and has its octave over it, softly
        parts = []
        for at, a, b, d in notes:
            n = n_of(d); w = [math.sin(math.pi * min(1.0, i / n)) ** 0.8 for i in range(n)]
            parts += [(at, mul(tone(a, b, n, 0.7), w)), (at, mul(tone(2 * a, 2 * b, n, 0.7), w, 0.22)), (at + 0.07, mul(tone(a, b, n, 0.7), w, 0.10))]
        save(name, mix(max(at + d for at, _, _, d in notes) + 0.15, *late(parts)))
    says("says_wakes", [(0.0, 494, 587, 0.09), (0.11, 659, 880, 0.13)])
    says("says_rests", [(0.0, 659, 587, 0.10), (0.13, 494, 392, 0.17)])
    says("says_full", [(0.0, 587, 622, 0.07), (0.085, 587, 622, 0.07), (0.17, 784, 830, 0.11)])
    says("says_waits", [(0.0, 523, 494, 0.10), (0.17, 523, 640, 0.15)])
    says("says_home", [(0.0, 784, 740, 0.09), (0.12, 587, 587, 0.09), (0.24, 494, 523, 0.14)])

def main():
    os.makedirs(OUT, exist_ok=True)
    machines()
    for k in range(3):                       # the hand on the stalk: a dull knock and leaves
        r = random.Random(100 + k); n = n_of(0.10)
        save(f"blow_{k + 1}", mix(0.24, (0, mul(tone(190 - 14 * k, 95, n, 0.5), fall(n, 0.002, 0.028), 0.9)), (0.0, [0.9 * v for v in rustle(r, 0.22, 1400, 5200, 34)])))
    for k in range(2):                       # the third blow: a crisp snap, a pop, leaves coming down
        r = random.Random(200 + k); s = n_of(0.03); p = n_of(0.12)
        save(f"cut_{k + 1}", mix(0.42, (0, mul(band(noise(r, s), 900, 7000), fall(s, 0.0008, 0.007), 2.2)), (0.018, mul(tone(330 + 30 * k, 720 + 40 * k, p, 0.6), fall(p, 0.003, 0.032), 0.75)), (0.05, [0.7 * v for v in rustle(r, 0.36, 1100, 4300, 46)])))
    r = random.Random(300)                   # cobs into the hopper: wood, one after another
    save("load", mix(0.34, *[(0.045 * i + r.uniform(0, 0.012), mul(tone(r.uniform(230, 330), 170, n_of(0.07), 0.5), fall(n_of(0.07), 0.001, 0.016), r.uniform(0.6, 1))) for i in range(6)]))
    for k in range(3):                       # one cob into the trough: a knock on tin with a husk round it (#281)
        r = random.Random(310 + k); n = n_of(0.075); f = 250 + 38 * k
        save(f"feed_{k + 1}", mix(0.10, (0, mul(tone(f, f * 0.72, n, 0.5), fall(n, 0.001, 0.014))), (0, mul(tone(f * 3.4, f * 3.3, n), fall(n, 0.0008, 0.009), 0.30)), (0, mul(band(noise(r, n), 900, 4200), fall(n, 0.0006, 0.006), 0.9))))
    for k in range(4):                       # one kernel
        r = random.Random(400 + k); p = n_of(0.055); f = 420 + 95 * k
        save(f"pop_{k + 1}", mix(0.09, (0, mul(tone(f, f * 2.1, p, 0.5), fall(p, 0.0012, 0.012), 1.0)), (0, mul(band(noise(r, p), 700, 6000), fall(p, 0.0005, 0.004), 1.1))))
    bell = lambda f, d: mix(d, (0, mul(tone(f, f, n_of(d)), fall(n_of(d), 0.002, d / 4.5))), (0, mul(tone(2.76 * f, 2.76 * f, n_of(d)), fall(n_of(d), 0.001, d / 14), 0.28)))
    save("done", mix(0.75, (0, bell(784, 0.5)), (0.12, bell(1047, 0.6))))                       # a batch is ready
    r = random.Random(600)
    save("collect", mix(0.30, (0, rustle(r, 0.26, 700, 3200, 60)), (0.02, mul(tone(300, 560, n_of(0.16)), fall(n_of(0.16), 0.02, 0.05), 0.35))))
    coins = [(0.0, 1568), (0.055, 2093), (0.11, 1760), (0.165, 2637)]
    save("coin", mix(0.20, (0, mul(tone(1568, 1568, n_of(0.19)), fall(n_of(0.19), 0.001, 0.045))), (0, mul(tone(4327, 4327, n_of(0.10)), fall(n_of(0.10), 0.0006, 0.014), 0.45))))      # one coin on others
    save("sale", mix(0.85, *[(t, [0.7 * v for v in bell(f, 0.42)]) for t, f in coins], (0.0, mul(tone(196, 196, n_of(0.12)), fall(n_of(0.12), 0.002, 0.03), 0.5))))
    notes = [(0.0, 523), (0.07, 659), (0.14, 784), (0.21, 1047)]
    save("buy", mix(0.80, *[(t, [0.8 * v for v in bell(f, 0.45)]) for t, f in notes]))         # an upgrade: a small run upwards
    save("no", mix(0.26, *[(t, mul(tone(f, f * 0.8, n_of(0.11)), fall(n_of(0.11), 0.003, 0.03))) for t, f in [(0.0, 210), (0.11, 165)]]))      # not enough money: two low knocks
    r = random.Random(700); p = n_of(0.34)   # a rake through many stalks: a broad rustle that comes and goes
    save("rake", mix(0.36, (0, [v * math.sin(math.pi * min(1.0, i / p)) ** 0.7 for i, v in enumerate(rustle(r, 0.34, 500, 3800, 150))]), (0, mul(band(noise(r, p), 240, 900), [math.sin(math.pi * i / p) ** 2 for i in range(p)], 0.8))))
    r = random.Random(800); p = n_of(0.42)   # a gulp of the vacuum: air that rises, and a hum under it
    save("suck", mix(0.44, (0, mul(band(noise(r, p), 500, 2600), [min(1.0, i / p * 3.0) * (1.0 - i / p) for i in range(p)], 1.0)), (0, mul(tone(120, 210, p, 0.5), [min(1.0, i / p * 5.0) * (1.0 - i / p) for i in range(p)], 0.35))))
    save("bonk", mix(0.30, (0, mul(tone(330, 250, n_of(0.10), 0.5), fall(n_of(0.10), 0.001, 0.025))), (0, mul(tone(905, 890, n_of(0.26)), fall(n_of(0.26), 0.001, 0.06), 0.35))))      # a bucket
    r = random.Random(900); p = n_of(0.50)   # the rocket leaves: a cork, and air that goes away
    save("launch", mix(0.55, (0, mul(tone(150, 60, n_of(0.12), 0.5), fall(n_of(0.12), 0.002, 0.04))), (0.01, mul(band(noise(r, p), 400, 3000), [min(1.0, i / p * 8.0) * (1.0 - i / p) ** 1.5 for i in range(p)], 0.9))))
    r = random.Random(1300); p = n_of(0.46)  # the solar lance (#297): a glass that is struck, a hum that rises through it, and air that closes behind the light
    save("beam", mix(0.62, (0, mul(tone(1760, 1710, n_of(0.30)), fall(n_of(0.30), 0.001, 0.07), 0.30)), (0, mul(tone(220, 660, p, 0.6), [min(1.0, i / p * 14.0) * (1.0 - i / p) ** 1.3 for i in range(p)], 0.55)),
                     (0, mul(tone(440, 1320, p, 0.6), [min(1.0, i / p * 14.0) * (1.0 - i / p) ** 2.0 for i in range(p)], 0.22)), (0.02, mul(band(noise(r, p), 1200, 5200), [min(1.0, i / p * 10.0) * (1.0 - i / p) ** 2.2 for i in range(p)], 0.40))))
    r = random.Random(1310); p = n_of(0.36)  # the orbit reapers are set going, or stop: blades that take the air, three to a turn
    save("whir", mix(0.40, (0, mul(band(noise(r, p), 500, 2400), [(0.45 + 0.55 * abs(math.sin(i / SR * math.pi * 18.0))) * min(1.0, i / p * 6.0) * (1.0 - i / p) for i in range(p)], 0.75)), (0, mul(tone(190, 300, p, 0.7), [min(1.0, i / p * 6.0) * (1.0 - i / p) for i in range(p)], 0.28))))
    r = random.Random(1320); p = n_of(0.11)  # and one of them goes through a stalk: short, thin and dry
    save("slice", mix(0.13, (0, mul(band(noise(r, p), 1800, 6500), [(1.0 - i / p) ** 2.4 for i in range(p)], 0.8)), (0, mul(tone(900, 500, n_of(0.05), 0.5), fall(n_of(0.05), 0.001, 0.012), 0.25))))
    r = random.Random(1330); p = n_of(0.26)  # the crescent scythe (#298): a long blade through the air, low to high and gone
    save("swish", mix(0.30, (0, mul(band(noise(r, p), 900, 5200), [math.sin(math.pi * i / p) ** 2.2 for i in range(p)], 0.9)), (0, mul(tone(320, 620, p, 0.6), [math.sin(math.pi * i / p) ** 3.0 for i in range(p)], 0.16))))
    r = random.Random(1340); p = n_of(0.30)  # the returning disc leaves the hand, or is caught: a ring of metal that turns
    save("fling", mix(0.34, (0, mul(tone(980, 1240, p, 0.4), [(0.5 + 0.5 * abs(math.sin(i / SR * math.pi * 26.0))) * min(1.0, i / p * 20.0) * (1.0 - i / p) ** 1.6 for i in range(p)], 0.34)),
                      (0, mul(band(noise(r, p), 1400, 4800), [min(1.0, i / p * 12.0) * (1.0 - i / p) ** 2.0 for i in range(p)], 0.55))))
    r = random.Random(1350); p = n_of(0.22)  # the chain spark: a dry crack, and a few smaller ones after it as it goes from plant to plant
    save("zap", mix(0.40, (0, mul(band(noise(r, n_of(0.05)), 2200, 7000), fall(n_of(0.05), 0.001, 0.012), 1.0)), (0, mul(tone(1900, 700, n_of(0.09), 0.4), fall(n_of(0.09), 0.001, 0.022), 0.32)),
                    *[(0.045 + 0.04 * k, mul(band(noise(r, n_of(0.03)), 2600, 7000), fall(n_of(0.03), 0.001, 0.008), 0.55 - 0.1 * k)) for k in range(4)]))
    r = random.Random(1360); p = n_of(0.60)  # the quake ring (#299): a low thud under the feet and the ground that goes on shaking a moment
    save("rumble", mix(0.70, (0, mul(tone(70, 38, n_of(0.40), 0.4), fall(n_of(0.40), 0.004, 0.12), 1.1)), (0, mul(band(noise(r, p), 40, 420), [min(1.0, i / p * 20.0) * (1.0 - i / p) ** 1.4 * (0.6 + 0.4 * abs(math.sin(i / SR * math.pi * 22.0))) for i in range(p)], 1.2))))
    r = random.Random(1370); p = n_of(0.34)  # the harvest roller is set going, or stops: a drum that takes up its turning
    save("trundle", mix(0.40, (0, mul(band(noise(r, p), 200, 1500), [(0.5 + 0.5 * abs(math.sin(i / SR * math.pi * 14.0))) * min(1.0, i / p * 8.0) * (1.0 - i / p) for i in range(p)], 0.8)), (0, mul(tone(110, 170, p, 0.6), [min(1.0, i / p * 8.0) * (1.0 - i / p) for i in range(p)], 0.35))))
    r = random.Random(1380); p = n_of(0.30)  # the petal burst: a handful of light things leaving at once, each a little later and higher
    save("flutter", mix(0.36, *[(0.018 * k, mul(tone(620 + 130 * k, 980 + 150 * k, n_of(0.12), 0.5), fall(n_of(0.12), 0.002, 0.03), 0.22)) for k in range(5)], (0, mul(band(noise(r, p), 1600, 5200), [min(1.0, i / p * 14.0) * (1.0 - i / p) ** 2.2 for i in range(p)], 0.45))))
    r = random.Random(950); p = n_of(0.90)   # and lands: low and soft at first, then a rain of popcorn
    pops = [(r.uniform(0.05, 0.75), mul(tone(r.uniform(420, 800), 1500, n_of(0.05), 0.5), fall(n_of(0.05), 0.001, 0.010), r.uniform(0.12, 0.35))) for _ in range(34)]
    save("boom", mix(0.95, (0, mul(tone(105, 38, n_of(0.45), 0.4), fall(n_of(0.45), 0.003, 0.13), 1.2)), (0, mul(band(noise(r, p), 60, 900), fall(p, 0.002, 0.10), 1.6)), *pops))
    run = [(0.0, 523), (0.11, 659), (0.22, 784), (0.33, 1047), (0.55, 784), (0.66, 1047), (0.66, 1319), (0.66, 1568)]
    r = random.Random(970)                   # a whole field is done: a run up, once more, and a chord with popcorn over it
    pops = [(r.uniform(0.7, 1.7), mul(tone(r.uniform(420, 800), 1500, n_of(0.05), 0.5), fall(n_of(0.05), 0.001, 0.010), r.uniform(0.1, 0.25))) for _ in range(26)]
    save("feast", mix(2.1, *[(t, [0.6 * v for v in bell(f, 0.5 if t < 0.6 else 1.4)]) for t, f in run], *pops))
    r = random.Random(1200)                  # the enclosure's key comes out of the ground: crumbs of earth, and steel that rings
    save("key_up", mix(0.95, (0, [0.7 * v for v in rustle(r, 0.22, 500, 2600, 40)]), *[(t, [g * v for v in bell(f, 0.62)]) for t, f, g in [(0.10, 880, 0.5), (0.19, 1319, 0.6), (0.30, 1760, 0.45)]]))
    r = random.Random(1210)                  # it goes in, turns, and the bolt falls: a scrape, a click, and something heavy that lets go
    click = lambda f, d: mul(band(noise(r, n_of(d)), f * 0.6, f * 1.8), fall(n_of(d), 0.0006, d / 6), 1.6)
    save("unlock", mix(0.95, (0.0, [0.5 * v for v in rustle(r, 0.20, 2200, 6000, 40)]), (0.22, click(2400, 0.05)), (0.36, [0.45 * v for v in rustle(r, 0.18, 1500, 4200, 50)]),
        (0.60, click(1500, 0.07)), (0.60, mul(tone(180, 82, n_of(0.26), 0.5), fall(n_of(0.26), 0.002, 0.06), 1.5)), (0.60, [0.3 * v for v in bell(612, 0.30)])))
    for k in range(3):                       # a broad piece of fence flat on the ground: a slap of boards, and the ground under it
        r = random.Random(1220 + k); n = n_of(0.30); s = n_of(0.05)
        rattle = [(0.03 + 0.028 * i + r.uniform(0, 0.012), mul(tone(r.uniform(240, 420), 190, n_of(0.05), 0.5), fall(n_of(0.05), 0.001, 0.010), r.uniform(0.12, 0.34))) for i in range(6)]
        save(f"plank_{k + 1}", mix(0.46, (0, mul(tone(112 - 9 * k, 48, n, 0.45), fall(n, 0.002, 0.070), 1.25)), (0, mul(band(noise(r, s), 300, 2600), fall(s, 0.0008, 0.012), 1.5)), (0.01, mul(band(noise(r, n), 120, 700), fall(n, 0.004, 0.06), 1.1)), *rattle))
    open_air = [(0.0, 392), (0.12, 523), (0.24, 659), (0.40, 784), (0.40, 1047), (0.40, 1319)]
    r = random.Random(1230); p = n_of(1.1)   # the last piece lies and the farm is open: a chord that rises, and air
    save("free", mix(1.9, *[(t, [0.55 * v for v in bell(f, 0.5 if t < 0.4 else 1.4)]) for t, f in open_air], (0.1, mul(band(noise(r, p), 500, 2600), [math.sin(math.pi * i / p) ** 2 for i in range(p)], 0.30))))
    for k in range(2):                       # leaves along a sleeve, a stride long
        r = random.Random(1000 + k)
        save(f"brush_{k + 1}", mix(0.36, (0, [v * math.sin(math.pi * min(1.0, i / n_of(0.34))) for i, v in enumerate(rustle(r, 0.34, 900, 4200, 80))])))
    r = random.Random(1010); n = n_of(0.09)  # a boot on grass and earth
    save("step", mix(0.16, (0, mul(low(noise(r, n), 260), fall(n, 0.006, 0.020), 3.0)), (0.01, [0.10 * v for v in rustle(r, 0.12, 900, 3000, 14)])))
    songs = [[(0.0, 3100, 3700, 0.07), (0.12, 3700, 3000, 0.09), (0.26, 3200, 3900, 0.07)],
             [(0.0, 2500, 2380, 0.16), (0.24, 2100, 2020, 0.24)],
             [(0.075 * i, 4000 - 110 * i, 3500 - 110 * i, 0.045) for i in range(7)]]
    for k, song in enumerate(songs):         # a bird over there: three small calls that are nobody's
        r = random.Random(1020 + k); parts = []
        for at, a, b, d in song:
            n = n_of(d); w = [math.sin(math.pi * i / n) ** 1.4 for i in range(n)]
            parts.append((at, mul(tone(a, b, n), w)))
            parts.append((at + 0.09, mul(tone(a, b, n), w, 0.16)))      # and its echo at the edge of the wood
        save(f"bird_{k + 1}", mix(0.95, *parts))
    wind()
    r = random.Random(1300)                  # the bag is full: two pats on a stuffed sack, and the dry husks in it settle
    save("brim", mix(0.44, *[(t, mul(tone(f, f * 0.72, n_of(0.12), 0.6), fall(n_of(0.12), 0.003, 0.030), 1.1)) for t, f in [(0.0, 196), (0.13, 262)]], (0.03, [0.55 * v for v in rustle(r, 0.30, 700, 3000, 60)])))
    save("tap", mix(0.05, (0, mul(tone(880, 700, n_of(0.045)), fall(n_of(0.045), 0.001, 0.010)))))
if __name__ == "__main__": main()

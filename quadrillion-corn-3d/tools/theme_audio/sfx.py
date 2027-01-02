"""The sounds of a theme (#291-#293). What each has to say is the same in every theme and is written here once: when its parts come, and whether they rise
or fall. What it is made of is the theme's: a Voice says what wood, tin, leaves, a bell and a word sound like there. No sample: everything is worked out."""
import math, os, wave
import numpy as np
import loud
MOST = 1.5                                   # decibels over the usual sound of that name, to an ear
FULL = 44100
PEAK = 0.5                                   # src/view/sound.gd: every file; how loud each is played is data/feel.json's

def n_of(s, sr=FULL): return max(1, int(round(s * sr)))
def ts(d): return np.arange(n_of(d)) / FULL
def fall(d, attack, decay): t = ts(d); return np.where(t < attack, t / max(attack, 1e-6), np.exp(-(t - attack) / decay))
def swell(d, power=1.0): return np.sin(np.pi * np.arange(n_of(d)) / n_of(d)) ** power
def tone(f0, f1, d, curve=1.0, shape=None):
    n = n_of(d); ph = 2 * np.pi * np.cumsum(f0 + (f1 - f0) * (np.arange(n) / n) ** curve) / FULL
    return np.sin(ph) if shape is None else shape(ph)
def square(ph): return sum(np.sin(k * ph) / k for k in (1, 3, 5, 7, 9)) * 0.9
def tri(ph): return np.sin(ph) - np.sin(3 * ph) / 9 + np.sin(5 * ph) / 25
def saw(ph): return sum(np.sin(k * ph) / k for k in range(1, 9)) * 0.7
def noise(r, d): return r.standard_normal(n_of(d)) * 0.4
def band(x, lo, hi, order=2):
    n = len(x) + 1024; X = np.fft.rfft(x, n); f = np.fft.rfftfreq(n, 1 / FULL)
    g = 1 / np.sqrt(1 + (f / hi) ** (2 * order)); g *= (f / lo) ** order / np.sqrt(1 + (f / lo) ** (2 * order)) if lo > 0 else 1
    return np.fft.irfft(X * g, n)[:len(x)]
def mix(length, *parts):
    out = np.zeros(n_of(length))
    for at, x in parts:
        k = n_of(at) if at > 0 else 0; m = min(len(x), len(out) - k)
        if m > 0: out[k:k + m] += x[:m]
    return out
def rate(x, sr):
    if sr == FULL: return x
    n = len(x); m = int(round(n * sr / FULL)); X = np.fft.rfft(x)[:m // 2 + 1].copy(); X[-8:] *= np.linspace(1, 0, 8); return np.fft.irfft(X, m) * m / n
def ring(d, seed, bands, sr=FULL):
    """Noise that closes: made in the ring itself. bands: (from, to, how much, swells a second, how sharp)."""
    n = n_of(d); f = np.fft.rfftfreq(n, 1 / FULL); out = np.zeros(n); t = np.arange(n) / FULL
    for i, (lo, hi, g, swells, sharp) in enumerate(bands):
        assert abs(swells * d - round(swells * d)) < 1e-6, (swells, d)
        x = np.fft.irfft(np.fft.rfft(np.random.default_rng([seed, i]).standard_normal(n)) * (f / lo) ** 2 / (1 + (f / lo) ** 2) / (1 + (f / hi) ** 4) ** 0.5, n); x /= np.abs(x).max()
        out += g * x * ((0.5 - 0.5 * np.cos(2 * np.pi * swells * t)) ** sharp if swells else 1.0)
    return out

class Voice:
    """A farm by day, unless a theme says otherwise. Hertz of its own: `run` four notes upwards, `two` a small yes, `chord` for what is large, `coins`."""
    run = (523, 659, 784, 1047); two = (784, 1047); chord = (523, 659, 784, 1047); coins = (1568, 2093, 1760, 2637); low = 1.0
    sr = 32000                                                            # nothing in them is higher than a phone's own speaker is good for
    def __init__(s, seed): s.seed = seed
    def r(s, k): return np.random.default_rng([s.seed, k])
    # what things are made of
    def body(s, f, d=0.10, g=1.0): return g * tone(f, f * 0.55, d, 0.5) * fall(d, 0.002, d * 0.26)                      # a hand or a boot on something that gives
    def wood(s, f, d=0.08, g=1.0): return g * (tone(f, f * 0.72, d, 0.5) + 0.32 * tone(f * 2.7, f * 2.5, d)) * fall(d, 0.001, d * 0.19)
    def tin(s, f, d=0.12, g=1.0): return g * (tone(f, f * 0.98, d) + 0.5 * tone(f * 2.76, f * 2.74, d) + 0.3 * tone(f * 5.4, f * 5.4, d)) * fall(d, 0.0008, d * 0.16)
    def leaves(s, r, d, lo=1200, hi=4800, grains=34, g=1.0):
        parts = []
        for _ in range(grains):
            k = r.uniform(0.008, 0.03); parts.append((r.uniform(0, 1) ** 1.6 * max(0.0, d - k), r.uniform(0.3, 1) * band(noise(r, k), lo, hi) * fall(k, 0.002, k / 3)))
        return g * mix(d, *parts)
    def snap(s, r, f=2400, g=1.0): return g * band(noise(r, 0.03), f * 0.4, f * 2.6) * fall(0.03, 0.0006, 0.006) * 2.2
    def bell(s, f, d, g=1.0): return g * (tone(f, f, d) * fall(d, 0.002, d / 4.5) + 0.28 * tone(2.76 * f, 2.76 * f, d) * fall(d, 0.001, d / 14))
    def pop(s, r, f, d=0.055, g=1.0): return g * (tone(f, f * 2.1, d, 0.5) * fall(d, 0.0012, 0.012) + 0.9 * band(noise(r, d), 700, 6000) * fall(d, 0.0005, 0.004))
    def air(s, r, d, lo, hi, g=1.0, up=3.0, down=1.0): t = np.arange(n_of(d)) / n_of(d); return g * band(noise(r, d), lo, hi) * np.minimum(1, t * up) * (1 - t) ** down
    def word(s, a, b, d, g=1.0): w = swell(d, 0.8); return g * (tone(a, b, d, 0.7) + 0.22 * tone(2 * a, 2 * b, d, 0.7)) * w
    def deep(s, f0, f1, d, g=1.0): return g * tone(f0, f1, d, 0.4) * fall(d, 0.003, d * 0.29)
    def call(s, k):                                                       # somebody far away who is nobody's
        songs = [[(0.0, 3100, 3700, 0.07), (0.12, 3700, 3000, 0.09), (0.26, 3200, 3900, 0.07)], [(0.0, 2500, 2380, 0.16), (0.24, 2100, 2020, 0.24)], [(0.075 * i, 4000 - 110 * i, 3500 - 110 * i, 0.045) for i in range(7)]]
        return mix(0.95, *[(at + e, g * tone(a, b, d) * swell(d, 1.4)) for at, a, b, d in songs[k] for e, g in ((0, 1.0), (0.09, 0.16))])
    def wind(s): x = ring(8.0, s.seed + 1, [(120, 620, 1.0, 0.125, 0.7), (1500, 4200, 0.35, 0.25, 1.4)]); return x + 0.45 * ring(8.0, s.seed + 2, [(120, 620, 1.0, 0, 1)])
    def motor(s): t = ts(6.0); return sum(g * np.sin(2 * np.pi * f * t) for f, g in ((75, 0.30), (150, 0.42), (225, 0.34), (300, 0.20), (450, 0.10))) + ring(6.0, s.seed + 3, [(500, 1900, 0.42, 10, 1.0), (1800, 4200, 0.14, 20, 3.0)])
    def reel(s): return ring(4.8, s.seed + 4, [(1600, 5200, 0.85, 17.5, 2.2), (500, 1500, 0.30, 17.5, 1.0)])

    def sheet(s):
        """Every sound of the game by its name (data/theme_slots.json): what it says, in this voice."""
        o = {}; L = s.low; late = lambda parts: [(at + 0.03, x) for at, x in parts]      # (a sound with a place is silent in a browser until the engine's next tick)
        for k in range(3): r = s.r(100 + k); o["blow_%d" % (k + 1)] = mix(0.24, (0, s.body((190 - 14 * k) * L, 0.10, 0.9)), (0, s.leaves(r, 0.22, 1400, 5200, 34, 0.9)))
        for k in range(2): r = s.r(200 + k); o["cut_%d" % (k + 1)] = mix(0.42, (0, s.snap(r)), (0.018, s.pop(r, (330 + 30 * k) * L, 0.12, 0.75)), (0.05, s.leaves(r, 0.34, 900, 4600, 60, 0.7)))
        r = s.r(300); o["load"] = mix(0.34, *[(0.045 * i + r.uniform(0, 0.012), s.wood(r.uniform(230, 330) * L, 0.07, r.uniform(0.6, 1))) for i in range(6)])
        for k in range(3): r = s.r(310 + k); o["feed_%d" % (k + 1)] = mix(0.10, (0, s.tin((250 + 38 * k) * L, 0.085)), (0, 0.5 * s.snap(r, 1800)))
        for k in range(4): r = s.r(400 + k); o["pop_%d" % (k + 1)] = mix(0.09, (0, s.pop(r, 420 + 95 * k)))
        o["done"] = mix(0.75, (0, s.bell(s.two[0], 0.5)), (0.12, s.bell(s.two[1], 0.6)))
        r = s.r(600); o["collect"] = mix(0.30, (0, s.leaves(r, 0.26, 700, 3200, 50)), (0.02, 0.35 * tone(s.run[0] * 0.55, s.run[0] * 1.05, 0.16) * fall(0.16, 0.02, 0.05)))
        o["coin"] = mix(0.20, (0, s.bell(s.coins[0], 0.19)))
        o["sale"] = mix(0.85, *[(0.055 * i, s.bell(f, 0.42, 0.7)) for i, f in enumerate(s.coins)], (0, s.body(196 * L, 0.12, 0.5)))
        o["buy"] = mix(0.80, *[(0.07 * i, s.bell(f, 0.45, 0.8)) for i, f in enumerate(s.run)])
        o["no"] = mix(0.26, (0, s.wood(210 * L, 0.11)), (0.11, s.wood(165 * L, 0.11)))
        r = s.r(700); o["rake"] = mix(0.36, (0, s.leaves(r, 0.34, 500, 3800, 140) * swell(0.34, 0.7)), (0, 0.5 * band(noise(r, 0.34), 240, 900) * swell(0.34, 2)))
        r = s.r(800); o["suck"] = mix(0.44, (0, s.air(r, 0.42, 500, 2600)), (0, 0.45 * tone(120 * L, 210 * L, 0.42, 0.5) * np.minimum(1, np.arange(n_of(0.42)) / n_of(0.42) * 5) * (1 - np.arange(n_of(0.42)) / n_of(0.42))))
        o["bonk"] = mix(0.30, (0, s.body(330 * L, 0.10)), (0, s.tin(905 * L, 0.26, 0.35)))
        r = s.r(900); o["launch"] = mix(0.55, (0, s.deep(150 * L, 60 * L, 0.14)), (0.01, s.air(r, 0.50, 400, 3000, 0.9, 8.0, 1.5)))
        r = s.r(950); pops = lambda a, b, n, g: [(r.uniform(a, b), s.pop(r, r.uniform(420, 800), 0.05, r.uniform(0.12, 0.35) * g)) for _ in range(n)]
        o["boom"] = mix(0.95, (0, s.deep(105, 38, 0.45, 1.2)), (0, 1.5 * band(noise(r, 0.9), 60, 900) * fall(0.9, 0.002, 0.10)), *pops(0.05, 0.75, 34, 1.0))
        c = s.chord; o["feast"] = mix(2.1, *[(t, s.bell(f, 0.5 if t < 0.6 else 1.4, 0.6)) for t, f in ((0.0, c[0]), (0.11, c[1]), (0.22, c[2]), (0.33, c[3]), (0.55, c[2]), (0.66, c[3]), (0.66, c[1] * 2), (0.66, c[2] * 2))], *pops(0.7, 1.7, 26, 0.7))
        r = s.r(1200); o["key_up"] = mix(0.95, (0, s.leaves(r, 0.22, 500, 2600, 40, 0.7)), *[(t, s.bell(f, 0.62, g)) for t, f, g in ((0.10, s.run[1] * 1.335, 0.5), (0.19, s.run[2] * 1.68, 0.6), (0.30, s.run[3] * 1.68, 0.45))])
        r = s.r(1210); o["unlock"] = mix(0.95, (0, s.leaves(r, 0.20, 2200, 6000, 40, 0.5)), (0.22, 0.8 * s.snap(r, 2400)), (0.36, s.leaves(r, 0.18, 1500, 4200, 50, 0.45)), (0.60, 0.8 * s.snap(r, 1500)), (0.60, s.deep(180, 82, 0.26, 1.5)), (0.60, s.tin(612, 0.30, 0.3)))
        for k in range(3): r = s.r(1220 + k); o["plank_%d" % (k + 1)] = mix(0.46, (0, s.deep(112 - 9 * k, 48, 0.30, 1.25)), (0, 1.3 * band(noise(r, 0.05), 300, 2600) * fall(0.05, 0.0008, 0.012)), *[(0.03 + 0.028 * i + r.uniform(0, 0.012), s.wood(r.uniform(240, 420), 0.05, r.uniform(0.12, 0.34))) for i in range(6)])
        r = s.r(1230); o["free"] = mix(1.9, *[(t, s.bell(f, 0.5 if t < 0.4 else 1.4, 0.55)) for t, f in ((0.0, c[0] * 0.75), (0.12, c[0]), (0.24, c[1]), (0.40, c[2]), (0.40, c[3]), (0.40, c[1] * 2))], (0.1, 0.30 * band(noise(r, 1.1), 500, 2600) * swell(1.1, 2)))
        for k in range(2): r = s.r(1000 + k); o["brush_%d" % (k + 1)] = mix(0.36, (0, s.leaves(r, 0.34, 900, 4200, 80) * swell(0.34)))
        r = s.r(1010); o["step"] = mix(0.16, (0, 3.0 * band(noise(r, 0.09), 30, 260) * fall(0.09, 0.006, 0.020)), (0.01, s.leaves(r, 0.12, 900, 3000, 14, 0.10)))
        for k in range(3): o["bird_%d" % (k + 1)] = s.call(k)
        r = s.r(1300); o["brim"] = mix(0.44, (0, s.body(196 * L, 0.12, 1.1)), (0.13, s.body(262 * L, 0.12, 1.1)), (0.03, s.leaves(r, 0.30, 700, 3000, 60, 0.55)))
        o["tap"] = mix(0.05, (0, tone(880, 700, 0.045) * fall(0.045, 0.001, 0.010)))
        # the tools beyond the first five (#297). The solar lance: a glass that is struck, a hum that rises through it, air that closes behind the light
        r = s.r(1500); t46 = np.arange(n_of(0.46)) / n_of(0.46)
        o["beam"] = mix(0.62, (0, s.bell(s.run[3] * 1.68, 0.30, 0.45)), (0, 0.8 * tone(220 * L, 660 * L, 0.46, 0.6) * np.minimum(1, t46 * 14) * (1 - t46) ** 1.3), (0.02, s.air(r, 0.46, 1200, 5200, 0.55, 10.0, 2.2)))
        # the orbit reapers set going or stopped: blades that take the air, three to a turn; and one of them through a stalk
        r = s.r(1510); t36 = np.arange(n_of(0.36)) / FULL
        o["whir"] = mix(0.40, (0, s.air(r, 0.36, 500, 2400, 1.0, 6.0, 1.0) * (0.45 + 0.55 * np.abs(np.sin(np.pi * 18.0 * t36)))), (0, 0.35 * tone(190 * L, 300 * L, 0.36, 0.7) * swell(0.36)))
        r = s.r(1520); o["slice"] = mix(0.13, (0, s.snap(r, 3000, 0.9)), (0.004, s.leaves(r, 0.10, 1800, 6000, 10, 0.5)))
        # (#298) the scythe's long blade through the air; the disc that leaves the hand or is caught; the spark's crack and its smaller ones after
        r = s.r(1530); o["swish"] = mix(0.30, (0, s.air(r, 0.26, 900, 5200, 0.9, 3.0, 1.6)), (0, 0.2 * tone(320 * L, 620 * L, 0.26, 0.6) * swell(0.26)))
        r = s.r(1540); o["fling"] = mix(0.34, (0, s.bell(s.run[2] * 1.5, 0.28, 0.32)), (0, s.air(r, 0.30, 1400, 4800, 0.55, 12.0, 2.0)))
        r = s.r(1550); o["zap"] = mix(0.40, (0, s.snap(r, 4200, 1.0)), *[(0.045 + 0.04 * k, (0.55 - 0.1 * k) * s.snap(r, 4600 + 300 * k)) for k in range(4)], (0, 0.3 * tone(1900 * L, 700 * L, 0.09, 0.4) * fall(0.09, 0.001, 0.022)))
        # (#299) the quake's thud and the ground that shakes on; the roller's drum taking up its turning; the petals leaving at once
        r = s.r(1560); o["rumble"] = mix(0.70, (0, s.body(62 * L, 0.40, 1.3)), (0, 1.1 * s.air(r, 0.60, 40, 420, 1.0, 20.0, 1.4)))
        r = s.r(1570); t34 = np.arange(n_of(0.34)) / FULL
        o["trundle"] = mix(0.40, (0, s.air(r, 0.34, 200, 1500, 1.0, 8.0, 1.0) * (0.5 + 0.5 * np.abs(np.sin(np.pi * 14.0 * t34)))), (0, 0.35 * tone(110 * L, 170 * L, 0.34, 0.6) * swell(0.34)))
        r = s.r(1580); o["flutter"] = mix(0.36, *[(0.018 * k, s.bell(s.run[k % len(s.run)] * 1.2, 0.12, 0.22)) for k in range(5)], (0, s.air(r, 0.30, 1600, 5200, 0.45, 14.0, 2.2)))
        for k in range(3): r = s.r(1420 + k); o["snip_%d" % (k + 1)] = mix(0.23, *late([(0, 0.8 * s.snap(r, 2600 + 200 * k)), (0.034 + 0.004 * k, s.snap(r, 3200 + 200 * k)), (0.03, s.leaves(r, 0.16, 1300, 4600, 18, 0.55))]))
        for k in range(3): r = s.r(1430 + k); o["crate_%d" % (k + 1)] = mix(0.16, *late([(0, s.wood((215 + 34 * k) * L, 0.09)), (0, 0.3 * s.snap(r, 1400))]))
        r = s.r(1440); o["tip"] = mix(0.62, (0, 0.5 * tone(150 * L, 235 * L, 0.17, 0.8) * swell(0.17, 2)), (0.15, s.wood(240 * L, 0.10, 0.9)), (0.24, s.wood(205 * L, 0.10, 0.6)), (0.50, s.wood(190 * L, 0.10, 1.0)), (0.10, s.leaves(r, 0.30, 700, 2600, 40, 0.30)))
        def says(notes): return mix(max(at + d for at, _, _, d in notes) + 0.15, *late([(at + e, s.word(a, b, d, g)) for at, a, b, d in notes for e, g in ((0, 1.0), (0.07, 0.10))]))
        o["says_wakes"] = says([(0.0, 494, 587, 0.09), (0.11, 659, 880, 0.13)]); o["says_rests"] = says([(0.0, 659, 587, 0.10), (0.13, 494, 392, 0.17)])
        o["says_full"] = says([(0.0, 587, 622, 0.07), (0.085, 587, 622, 0.07), (0.17, 784, 830, 0.11)]); o["says_waits"] = says([(0.0, 523, 494, 0.10), (0.17, 523, 640, 0.15)])
        o["says_home"] = says([(0.0, 784, 740, 0.09), (0.12, 587, 587, 0.09), (0.24, 494, 523, 0.14)])
        return o

ROUND = {"wind": 22050, "motor": 11025, "reel": 16000}                     # what goes round: no end that dies away, and nothing high in it

def write(voice, folder):
    os.makedirs(folder, exist_ok=True); total = 0; every = voice.sheet(); every.update({k: getattr(voice, k)() for k in ROUND})
    for name, x in every.items():
        sr = ROUND.get(name, voice.sr); x = rate(np.asarray(x, float), sr)
        if name not in ROUND: m = min(len(x), n_of(0.008, sr)); x[-m:] *= np.linspace(1, 0, m)
        x = x / np.abs(x).max() * PEAK; over = loud.heard(x, sr)[0] - loud.heard(*loud.read(os.path.join(loud.USUAL, name + ".wav")))[0]
        if over > MOST: x *= 10 ** ((MOST - over) / 20)      # as high as the others on paper, and to an ear louder than what it stands for
        data = (x * 32767).astype("<i2").tobytes(); total += len(data)
        with wave.open(os.path.join(folder, name + ".wav"), "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr); w.writeframes(data)
    print("%d sounds, %d KB" % (len(every), total // 1024)); return every

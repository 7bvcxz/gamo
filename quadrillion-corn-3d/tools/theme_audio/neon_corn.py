"""Neon Corn (#291): a farm under lamps, a long time from now. Bright strings of electricity, a bass that runs, air that bows to the drum."""
from kit import *

def arp(R, bar, chord, order, loud, how=pluck, steps=16, pan=0.35, room=0.3, hard=0.5, only=None):
    for i in range(steps):
        if only is None or i % len(only) in [k for k, c in enumerate(only) if c != "."]:
            R.note(how, chord[order[i % len(order)]], bar * 4 + i * 4 / steps, 0.3, loud * (1.0 if i % 4 == 0 else 0.68), pan=pan if i % 2 else -pan, room=room, hard=hard, loose=0.0015)

def title():
    """"Grow Lights": B minor, 102 to the minute, 40 bars, 94 seconds. The lamps come on one row after another."""
    B1 = Ring(40, 102); D1 = Ring(40, 102)             # what bows to the drum, and what does not
    BM, G, D, A, EM, FM = ["B3", "D4", "F#4", "B4", "D5"], ["B3", "D4", "G4", "B4", "D5"], ["A3", "D4", "F#4", "A4", "D5"], ["A3", "C#4", "E4", "A4", "C#5"], ["B3", "E4", "G4", "B4", "E5"], ["A#3", "C#4", "F#4", "A#4", "C#5"]
    low = {id(BM): "B1", id(G): "G1", id(D): "D2", id(A): "A1", id(EM): "E1", id(FM): "F#1"}
    a = [BM, G, D, A]; song = a + a + a + a + [EM, G, BM, A, EM, G, FM, FM] + a + a + a + [BM, G, D, D]
    assert len(song) == 40
    up = [0, 1, 2, 3, 4, 3, 2, 1]
    for bar, ch in enumerate(song):
        middle = 16 <= bar < 24
        arp(B1, bar, ch, up if not middle else [0, 2, 1, 3], 0.115 if bar >= 4 else 0.15, hard=0.25 + 0.4 * min(1, bar / 12), only=None if bar >= 4 else "x.x.")
        for i, n in enumerate(ch[:4]): B1.note(pad, n, bar * 4, 4.0, 0.10 if bar >= 4 else 0.13, pan=(-0.6, -0.2, 0.2, 0.6)[i], room=0.4, hard=0.35, loose=0)
        if bar >= 4:
            for q in range(8): B1.note(abass, hz(low[id(ch)]) * (2 if q % 2 else 1), bar * 4 + q * 0.5, 0.40, 0.25 if q % 2 else 0.33, room=0.03, hard=0.5, loose=0)
        if bar >= 8 and not (middle and bar < 20):
            for q in range(4): D1.note(kick, 52, bar * 4 + q, 0.3, 0.34, room=0.03, hard=0.5, loose=0)
            for q in (1, 3): D1.note(snare, 44, bar * 4 + q, 0.3, 0.20, room=0.35, hard=0.7, loose=0)
            beats(D1, hat, bar, "..x...x...x...x.", 0.045, f=41, pan=0.3, room=0.1, hard=0.35)
    L = "F#5:1.5 E5:.5 D5:1 B4:1 D5:2 B4:1 G4:1 A4:1.5 B4:.5 D5:1 F#5:1 E5:3 -:1 F#5:1.5 G5:.5 A5:1 F#5:1 G5:1.5 F#5:.5 D5:2 F#5:1 E5:1 D5:1 A4:1 C#5:2 E5:2"
    M_ = "B4:1 E5:1 G5:2 F#5:1 D5:1 B4:2 D5:1.5 F#5:.5 B5:2 A5:3 -:1 G5:1 E5:1 B4:2 B4:1 D5:1 G5:2 F#5:2 A#5:2 C#6:3 -:1"
    how = dict(pan=0.0, room=0.42, loose=0.003)
    D1.line(lead, 32, L, 0.17, hard=0.35, **how); D1.line(glass, 64, M_, 0.15, hard=0.5, **how)
    D1.line(lead, 96, L, 0.18, hard=0.5, **how); D1.line(glass, 96, L.replace("5:", "6:").replace("4:", "5:"), 0.045, hard=0.35, pan=0.4, room=0.6)
    D1.line(lead, 128, "F#5:1.5 E5:.5 D5:1 B4:1 D5:2 B4:1 G4:1 A4:1.5 B4:.5 D5:1 F#5:1 E5:3 -:1 F#5:4 D5:4 A4:4 D5:4", 0.15, hard=0.35, **how)
    return bright(duck(B1.done(2.0, 6500), B1.beat, 0.42) + D1.done(1.6, 7000), 6000, 0.25)

def rows():
    """"Hydroponics": E minor, 92 to the minute, 72 bars, 188 seconds. Water, light, and a pulse nobody has to follow."""
    B1 = Ring(72, 92); D1 = Ring(72, 92)
    EM, C, G, D, AM, BM = ["G3", "B3", "D4", "F#4", "B4"], ["G3", "B3", "C4", "E4", "B4"], ["G3", "A3", "B3", "D4", "A4"], ["F#3", "A3", "D4", "E4", "A4"], ["G3", "A3", "C4", "E4", "B4"], ["F#3", "A3", "B3", "D4", "A4"]
    low = {id(EM): "E2", id(C): "C2", id(G): "G1", id(D): "D2", id(AM): "A1", id(BM): "B1"}
    one = [EM, EM, C, C, G, G, D, D]; two = [AM, AM, EM, EM, C, C, BM, D]
    song = one + one + two + one + [EM, EM, C, C, AM, AM, BM, BM] + one + two + one + [EM, EM, C, C, G, D, EM, EM]
    assert len(song) == 72
    for bar, ch in enumerate(song):
        still = 32 <= bar < 40
        for i, n in enumerate(ch[:4]): B1.note(pad, n, bar * 4, 4.0, 0.085 if not still else 0.12, pan=(-0.6, -0.2, 0.2, 0.6)[i], room=0.45, hard=0.18 if not still else 0.28, loose=0)
        if bar >= 2: arp(B1, bar, ch, [0, 2, 4, 1, 3, 2, 4, 3] if bar % 2 else [4, 2, 0, 3, 1, 2, 4, 1], 0.066 if not still else 0.045, steps=16, hard=0.18, room=0.45, only="x.xx.x.x" if bar % 4 < 2 else "x.x.xx.x")
        if bar >= 4 and not still:
            for at, d, g in ((0, 0.8, 1.0), (1.5, 0.4, 0.6), (2.5, 0.4, 0.7), (3.5, 0.3, 0.45)): B1.note(abass, low[id(ch)], bar * 4 + at, d, 0.29 * g, room=0.03, hard=0.3, loose=0)
        if bar >= 8 and not still:
            D1.note(kick, 50, bar * 4, 0.3, 0.27, room=0.03, hard=0.25, loose=0); D1.note(kick, 50, bar * 4 + 2.5, 0.3, 0.17, room=0.03, hard=0.25, loose=0)
            D1.note(rim, 60, bar * 4 + 1, 0.1, 0.055, pan=0.25, room=0.4); D1.note(rim, 60, bar * 4 + 3, 0.1, 0.055, pan=0.25, room=0.4)
            if bar >= 16: beats(D1, hat, bar, "..x...xo..x...x.", 0.020, f=41, pan=-0.3, room=0.12, hard=0.2)
    W = ["-:1 B4:1 D5:1 F#5:1 E5:3 -:1", "-:.5 G5:.5 F#5:1 D5:2 B4:3 -:1", "-:2 E5:1 G5:1 F#5:2 D5:2", "-:1 A4:.5 B4:.5 D5:2 E5:3 -:1"]
    for bar, i in ((10, 0), (14, 1), (20, 2), (26, 3), (33, 0), (37, 2), (43, 1), (50, 3), (54, 0), (58, 2), (64, 1)): D1.line(glass, bar * 4, W[i], 0.105, pan=0.25, room=0.6, hard=0.35, loose=0.004)
    for bar, i in ((18, 3), (24, 0), (30, 1), (46, 2), (56, 1), (61, 3)): D1.line(lead, bar * 4, W[i], 0.070, pan=-0.2, room=0.6, hard=0.12, loose=0.004)
    return duck(B1.done(2.6, 5200), B1.beat * 2, 0.30) + D1.done(2.0, 6000)

# ---- what is heard of the farm: glass, short currents, and lamps that say yes in E minor ---------------------------------------------------------
import sfx
from sfx import tone, fall, band, noise, mix, swell, ts, ring, n_of, square, saw

class Neon(sfx.Voice):
    run = (659, 784, 988, 1319); two = (988, 1319); chord = (659, 784, 988, 1319); coins = (1976, 2637, 2349, 3136); low = 1.12
    def body(s, f, d=0.10, g=1.0): return g * (tone(f * 1.5, f * 0.45, d, 0.35) * fall(d, 0.0015, d * 0.24) + 0.18 * tone(f * 6, f * 2, d, 0.3, square) * fall(d, 0.001, d * 0.06))
    def wood(s, f, d=0.08, g=1.0): return g * (tone(f * 1.25, f, d, 0.4) + 0.30 * tone(f * 4.0, f * 3.6, d, 0.5)) * fall(d, 0.001, d * 0.17)      # what everything is poured of
    def tin(s, f, d=0.12, g=1.0): t = ts(d); return g * np.sin(2 * np.pi * f * 2 * t + 1.6 * np.exp(-t / 0.02) * np.sin(2 * np.pi * f * 7 * t)) * fall(d, 0.0008, d * 0.17)
    def snap(s, r, f=2400, g=1.0): return g * (1.3 * band(noise(r, 0.03), f * 0.8, f * 3.4) * fall(0.03, 0.0004, 0.0035) + 0.7 * tone(f * 1.9, f * 0.5, 0.03, 0.35) * fall(0.03, 0.0006, 0.006))      # a spark
    def bell(s, f, d, g=1.0):                                              # glass that is struck
        t = ts(d); w = 2 * np.pi * f * t; return g * (np.sin(w + 1.1 * np.exp(-t / (d / 7)) * np.sin(3.5 * w)) * fall(d, 0.0015, d / 4.6) + 0.22 * np.sin(2 * w) * fall(d, 0.001, d / 9) + 0.10 * np.sin(1.003 * w) * fall(d, 0.03, d / 3))
    def pop(s, r, f, d=0.055, g=1.0): f *= 1.18; return g * (tone(f, f * 2.4, d, 0.45) * fall(d, 0.001, 0.011) + 0.22 * tone(f * 2, f * 4.8, d, 0.45, square) * fall(d, 0.0008, 0.006) + 0.35 * band(noise(r, d), 2000, 9000) * fall(d, 0.0004, 0.003))
    def word(s, a, b, d, g=1.0): a *= 1.12; b *= 1.12; t = ts(d); return g * tone(a, b, d, 0.5, lambda ph: np.sin(ph + 0.9 * np.sin(2 * ph))) * swell(d, 0.45)
    def leaves(s, r, d, lo=1200, hi=4800, grains=34, g=1.0): return super().leaves(r, d, lo * 1.25, hi * 1.35, max(6, int(grains * 0.7)), g)      # clean leaves, that never saw dust
    def call(s, k):                                                        # small machines on their way overhead
        songs = [[(0.0, 1976, 1976, 0.05), (0.09, 2637, 2637, 0.05), (0.40, 1976, 1976, 0.05)], [(0.0, 1480, 1980, 0.34)], [(0.10 * i, 2960 - 220 * (i % 2), 2960 - 220 * (i % 2), 0.035) for i in range(6)]]
        return mix(0.95, *[(at + e, g * tone(a, b, d, 1.0) * swell(d, 0.8)) for at, a, b, d in songs[k] for e, g in ((0, 1.0), (0.11, 0.30), (0.22, 0.10))])
    def wind(s): t = ts(8.0); hum = sum(g * np.sin(2 * np.pi * f * t + p) * (0.6 + 0.4 * np.cos(2 * np.pi * k / 8.0 * t + p)) for f, g, k, p in ((123.5, 0.10, 1, 0), (185, 0.07, 2, 1), (247, 0.05, 1, 2), (370, 0.025, 3, 3))); return ring(8.0, s.seed + 1, [(200, 900, 0.9, 0.125, 0.8), (2200, 5200, 0.16, 0.25, 1.4)]) + 0.5 * ring(8.0, s.seed + 2, [(200, 900, 0.8, 0, 1)]) + hum      # fans, and the lamps
    def motor(s): t = ts(6.0); return sum(g * np.sin(2 * np.pi * f * t) for f, g in ((110, 0.42), (220, 0.40), (330, 0.16), (440, 0.18), (660, 0.10))) * (0.86 + 0.14 * np.cos(2 * np.pi * 8 * t)) + ring(6.0, s.seed + 3, [(900, 2600, 0.20, 8, 1.0), (2600, 4800, 0.08, 0, 1)])
    def reel(s): t = ts(4.8); return ring(4.8, s.seed + 4, [(2200, 6200, 0.7, 20, 1.6), (700, 1800, 0.25, 20, 1.0)]) + 0.10 * np.sin(2 * np.pi * 440 * t) * (0.5 - 0.5 * np.cos(2 * np.pi * 20 * t))
    def sheet(s):
        o = super().sheet(); r = s.r(9)
        o["tap"] = mix(0.06, (0, tone(1760, 1320, 0.05, 0.6) * fall(0.05, 0.001, 0.011)), (0, 0.3 * s.snap(r, 4200)))
        o["no"] = mix(0.28, *[(at, band(tone(f, f * 0.94, 0.10, 1.0, square) * swell(0.10, 0.4), 100, 1600)) for at, f in ((0.0, 196), (0.12, 147))])
        o["launch"] = mix(0.60, (0, s.deep(190, 60, 0.16)), (0.0, 0.55 * tone(300, 1500, 0.50, 0.6, saw) * swell(0.50, 1.2) * np.linspace(1, 0.1, n_of(0.50))), (0.01, s.air(r, 0.55, 700, 4800, 0.8, 8.0, 1.5)))
        o["boom"] = mix(1.05, (0, o["boom"][:n_of(0.95)]), (0.0, 0.8 * tone(420, 60, 0.35, 0.35) * fall(0.35, 0.002, 0.10)), (0.05, 0.25 * s.bell(494, 0.9)), (0.05, 0.2 * s.bell(740, 0.9)))
        o["suck"] = mix(0.44, (0, s.air(r, 0.42, 900, 4200, 0.8)), (0, 0.5 * tone(165, 495, 0.42, 1.2) * swell(0.42, 0.8)))
        o["step"] = mix(0.14, (0, 2.0 * band(noise(r, 0.07), 60, 420) * fall(0.07, 0.004, 0.014)), (0.004, 0.10 * tone(620, 480, 0.03) * fall(0.03, 0.001, 0.007)))      # a sole on a clean floor
        return o

def sounds(folder): sfx.write(Neon(59), folder)

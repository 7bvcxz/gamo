"""Corn Sketchbook (#292): a morning at a desk by the window. A piano that is in no hurry, a flute and a reed that answer it, and the paper."""
from kit import *

def title():
    """"First Page": A major, three to the bar, 108 to the minute, 54 bars, 90 seconds. A waltz for somebody who draws."""
    B1 = Ring(54, 108, 3); D1 = Ring(54, 108, 3)
    A, FM, D, E, BM, CM = ["A2", "E3", "A3", "C#4", "E4"], ["F#2", "C#3", "F#3", "A3", "C#4"], ["D3", "A3", "D4", "F#4", "A4"], ["E3", "B3", "E4", "G#4", "B4"], ["B2", "F#3", "B3", "D4", "F#4"], ["C#3", "G#3", "C#4", "E4", "G#4"]
    a = [A, A, FM, FM, D, D, E, E]; b = [BM, BM, E, E, CM, CM, FM, FM, D, D, E, E]
    song = a + a + b + a + b + [A, A, D, E, A, A]
    assert len(song) == 54
    for bar, ch in enumerate(song):
        soft = bar < 8 or bar >= 48
        B1.note(piano, ch[0], bar * 3, 2.6, 0.20 if not soft else 0.16, pan=-0.25, room=0.35, hard=0.35, loose=0.006)
        for q in (1, 2):
            for i, n in enumerate(ch[2:5]): B1.note(piano, n, bar * 3 + q + 0.01 * i, 0.8, 0.075 if not soft else 0.06, pan=0.1 + 0.1 * i, room=0.35, hard=0.25, loose=0.006)
        if 16 <= bar < 48 and bar % 2 == 0:
            for i, n in enumerate(ch[1:4]): B1.note(strings, n, bar * 3, 6.0, 0.035, pan=(-0.5, 0.0, 0.5)[i], room=0.5, hard=0.2, loose=0)
    L = "E5:2 C#5:1 A4:2 B4:1 C#5:2 A4:1 F#4:3 F#5:2 E5:1 D5:2 A4:1 B4:2 D5:1 E5:3"
    M_ = "D5:2 F#5:1 B4:3 G#4:1 B4:1 E5:1 D5:3 E5:2 G#5:1 C#5:3 A4:1 C#5:1 F#5:1 E5:3 F#5:2 A5:1 D5:3 B4:1 D5:1 G#5:1 E5:3"
    D1.line(piano, 24, L, 0.19, pan=0.15, room=0.4, hard=0.45, loose=0.006)
    D1.line(flute, 48, M_, 0.12, pan=-0.2, room=0.5, hard=0.3, loose=0.006)
    D1.line(piano, 84, L, 0.18, pan=0.15, room=0.4, hard=0.45, loose=0.006); D1.line(reed, 84, L.replace("5:", "4:").replace("4:", "4:"), 0.05, pan=-0.35, room=0.5, hard=0.2, loose=0.006)
    D1.line(flute, 108, M_, 0.11, pan=-0.2, room=0.5, hard=0.3, loose=0.006); D1.line(piano, 108, M_, 0.09, pan=0.2, room=0.4, hard=0.3, loose=0.008)
    D1.line(piano, 144, "E5:2 C#5:1 A4:3 D5:2 B4:1 G#4:3 A4:6", 0.16, pan=0.1, room=0.45, hard=0.35, loose=0.006)
    return B1.done(2.0, 5200) + D1.done(2.0, 5600)

def rows():
    """"Margins": F major, 66 to the minute, 52 bars, 189 seconds. What one hums while colouring in a field."""
    B1 = Ring(52, 66); D1 = Ring(52, 66)
    F, DM, BB, C, AM, GM = ["F2", "C3", "F3", "A3", "C4"], ["D3", "A3", "D4", "F4", "A4"], ["A#2", "F3", "A#3", "D4", "F4"], ["C3", "G3", "C4", "E4", "G4"], ["A2", "E3", "A3", "C4", "E4"], ["G2", "D3", "G3", "A#3", "D4"]
    one = [F, F, DM, DM, BB, BB, C, C]; two = [AM, AM, DM, DM, GM, GM, C, C]
    song = one + two + one + [BB, BB, F, F] + one + two + [F, BB, F, C, F, F, F, F]
    assert len(song) == 52
    for bar, ch in enumerate(song):
        still = 24 <= bar < 28
        B1.note(piano, ch[0], bar * 4, 3.6, 0.17, pan=-0.25, room=0.4, hard=0.3, loose=0.008)
        order = [1, 2, 3, 4, 3, 2] if bar % 2 == 0 else [2, 3, 4, 3, 2, 1]
        for i in range(6 if not still else 3): B1.note(piano, ch[order[i]], bar * 4 + 0.5 + i * (0.5 if not still else 1.0), 1.2, 0.070 * (1.0 if i % 2 == 0 else 0.8), pan=0.05 + 0.08 * i, room=0.4, hard=0.22, loose=0.008)
        if bar >= 8 and bar % 2 == 0 and not still:
            for i, n in enumerate(ch[2:5]): B1.note(strings, n, bar * 4, 8.0, 0.030, pan=(-0.5, 0.0, 0.5)[i], room=0.55, hard=0.15, loose=0)
        if bar >= 16 and not still and bar % 4 == 1: B1.note(pizz, ch[0].replace("2", "3"), bar * 4 + 3, 0.5, 0.08, pan=0.4, room=0.3, hard=0.4, loose=0.006)
    W = ["-:1 A4:1 C5:1 F5:1 E5:3 -:1", "-:.5 D5:.5 C5:1 A4:2 G4:3 -:1", "-:2 F4:1 G4:1 A4:2 C5:2", "-:1 C5:.5 D5:.5 F5:2 G5:3 -:1"]
    for bar, i in ((5, 0), (9, 1), (14, 2), (19, 3), (25, 0), (30, 2), (35, 1), (41, 3), (45, 0)): D1.line(flute, bar * 4, W[i], 0.105, pan=-0.2, room=0.55, hard=0.3, loose=0.006)
    for bar, i in ((7, 3), (12, 0), (17, 1), (22, 2), (33, 0), (38, 2), (43, 1), (47, 2)): D1.line(reed, bar * 4, W[i].replace("5:", "4:").replace("4:", "4:"), 0.075, pan=0.3, room=0.5, hard=0.2, loose=0.006)
    return B1.done(2.4, 4800) + D1.done(2.4, 5200)

# ---- what is heard of the farm: pencil on paper, a finger on the desk, and a piano that says yes in F major -----------------------------------
import sfx
from sfx import tone, fall, band, noise, mix, swell, ts, ring, n_of, square, saw, tri

class Pencil(sfx.Voice):
    run = (698, 880, 1047, 1397); two = (1047, 1397); chord = (698, 880, 1047, 1319); coins = (2093, 2794, 2349, 3136); low = 0.94
    def body(s, f, d=0.10, g=1.0): return g * (tone(f, f * 0.6, d, 0.5) * fall(d, 0.004, d * 0.22) + 0.5 * band(np.random.default_rng(int(f)).standard_normal(n_of(d)) * 0.4, 300, 2200) * fall(d, 0.002, d * 0.10))      # a hand on paper
    def wood(s, f, d=0.08, g=1.0): return g * (tone(f * 1.1, f * 0.9, d, 0.5) + 0.25 * tone(f * 3.1, f * 2.9, d)) * fall(d, 0.0015, d * 0.16)      # a pencil laid down
    def tin(s, f, d=0.12, g=1.0): return g * (tone(f * 1.2, f * 1.2, d) + 0.30 * tone(f * 3.3, f * 3.3, d)) * fall(d, 0.001, d * 0.14)
    def snap(s, r, f=2400, g=1.0): return g * band(noise(r, 0.03), f * 0.5, f * 2.0) * fall(0.03, 0.0008, 0.0055) * 2.0      # a point that breaks
    def bell(s, f, d, g=1.0): t = ts(d); return g * (np.sin(2 * np.pi * f * t) * fall(d, 0.003, d / 5.0) + 0.30 * np.sin(2 * np.pi * 2 * f * t) * fall(d, 0.002, d / 9) + 0.10 * np.sin(2 * np.pi * 3.01 * f * t) * fall(d, 0.001, d / 14))      # one key of the piano
    def pop(s, r, f, d=0.055, g=1.0): return g * (tone(f * 0.9, f * 1.8, d, 0.5) * fall(d, 0.0015, 0.012) + 1.0 * band(noise(r, d), 500, 4500) * fall(d, 0.0006, 0.005))
    def word(s, a, b, d, g=1.0): return g * (tone(a, b, d, 0.7) + 0.30 * tone(3 * a, 3 * b, d, 0.7) + 0.10 * tone(5 * a, 5 * b, d, 0.7)) * swell(d, 0.7)      # a reed says it
    def leaves(s, r, d, lo=1200, hi=4800, grains=34, g=1.0): return super().leaves(r, d, lo * 0.85, hi * 0.8, grains, g)      # paper, more than leaves
    def sheet(s):
        o = super().sheet(); r = s.r(9)
        o["tap"] = mix(0.06, (0, 0.8 * s.wood(900, 0.05)), (0, 0.5 * s.snap(r, 2600)))
        o["no"] = mix(0.30, *[(at, s.word(f, f * 0.97, 0.12)) for at, f in ((0.0, 233), (0.13, 175))])
        o["step"] = mix(0.14, (0, 1.9 * band(noise(r, 0.08), 200, 1500) * fall(0.08, 0.006, 0.016)))
        return o

def sounds(folder): sfx.write(Pencil(71), folder)

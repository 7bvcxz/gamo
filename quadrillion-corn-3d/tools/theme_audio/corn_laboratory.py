"""Corn Laboratory (#292): a bright room where corn is measured. Clean tones with air round them, small clicks in place of drums, nothing in a hurry."""
from kit import *

def drops(R, bar, chord, order, loud, how=glass, pattern="x..x..x.", pan=0.55, room=0.55, hard=0.3):
    k = 0
    for i, c in enumerate(pattern):
        if c != ".":
            R.note(how, chord[order[k % len(order)]], bar * 4 + i * 4 / len(pattern), 0.5, loud, pan=pan if k % 2 else -pan, room=room, hard=hard, loose=0.002); k += 1

def title():
    """"Clean Room": F lydian, 84 to the minute, 32 bars, 91 seconds. A door of glass opens, and what is in there hums."""
    B1 = Ring(32, 84); D1 = Ring(32, 84)
    F, GF, AM, C, DM, EM = ["F3", "A3", "C4", "E4", "G4"], ["F3", "G3", "B3", "D4", "G4"], ["E3", "A3", "C4", "E4", "G4"], ["E3", "G3", "B3", "C4", "E4"], ["D3", "F3", "A3", "C4", "E4"], ["E3", "G3", "B3", "D4", "G4"]
    low = {id(F): "F2", id(GF): "F2", id(AM): "A1", id(C): "C2", id(DM): "D2", id(EM): "E2"}
    a = [F, GF, AM, C]; b = [DM, EM, F, GF]; song = a + a + b + a + b + a + a + [F, GF, F, F]
    assert len(song) == 32
    for bar, ch in enumerate(song):
        for i, n in enumerate(ch[:4]): B1.note(pad, n, bar * 4, 4.0, 0.075, pan=(-0.7, -0.25, 0.25, 0.7)[i], room=0.5, hard=0.12, loose=0)
        for at in (0, 2.5):
            for i, n in enumerate(ch[1:]): B1.note(epiano, n, bar * 4 + at + 0.012 * i, 1.6, 0.085 if bar >= 2 else 0.11, pan=-0.3 + 0.2 * i, room=0.4, hard=0.3, loose=0.002)
        if bar >= 4:
            drops(D1, bar, [n.replace("4", "5").replace("3", "4") for n in ch], [4, 2, 3, 1, 4, 3] if bar % 2 else [1, 3, 2, 4, 3, 2], 0.060, pattern="x..x..x." if bar % 4 != 3 else "x.x.x.xx")
            B1.note(abass, low[id(ch)], bar * 4, 2.2, 0.26, room=0.05, hard=0.15, loose=0); B1.note(abass, low[id(ch)], bar * 4 + 2.5, 1.2, 0.18, room=0.05, hard=0.15, loose=0)
        if bar >= 8:
            beats(D1, relay, bar, "x.....x...x.....", 0.050, f=60, pan=-0.4, room=0.45, hard=0.3)
            beats(D1, rim, bar, "....x.......x...", 0.045, f=60, pan=0.4, room=0.5, hard=0.3)
            if bar >= 16: beats(D1, hat, bar, "..x...x...x...x.", 0.016, f=41, pan=0.2, room=0.2, hard=0.2)
    L = "C5:1.5 E5:.5 G5:2 A5:1 G5:1 E5:2 B4:1.5 D5:.5 G5:2 E5:3 -:1 A4:1 C5:1 E5:2 G5:1.5 E5:.5 C5:2 D5:1 E5:1 G5:1 B5:1 A5:3 -:1"
    M_ = "F5:2 E5:1 C5:1 D5:2 B4:2 C5:1 E5:1 A5:2 G5:3 -:1 A5:1.5 G5:.5 E5:2 D5:1 B4:1 G4:2 A4:1 C5:1 E5:2 D5:3 -:1"
    D1.line(kalimba, 32, L, 0.17, pan=0.0, room=0.5, hard=0.4, loose=0.003)
    D1.line(flute, 64, M_, 0.085, pan=-0.15, room=0.6, hard=0.3, loose=0.004)
    D1.line(kalimba, 80, L, 0.16, pan=0.1, room=0.5, hard=0.45, loose=0.003); D1.line(glass, 80, L.replace("5:", "6:").replace("4:", "5:"), 0.035, pan=-0.4, room=0.7, hard=0.3)
    D1.line(kalimba, 112, "C5:1.5 E5:.5 G5:2 A5:1 G5:1 E5:2 C5:4 A4:4", 0.14, pan=0.0, room=0.55, hard=0.35, loose=0.003)
    return bright(B1.done(2.6, 7000) + D1.done(2.2, 7500), 6500, 0.18)

def rows():
    """"Growth Chamber": C major, 76 to the minute, 60 bars, 189 seconds. Lamps, water that is counted in drops, and time."""
    B1 = Ring(60, 76); D1 = Ring(60, 76)
    C, AM, F, G, EM, DM = ["C3", "G3", "D4", "E4", "G4"], ["A2", "E3", "B3", "C4", "E4"], ["F3", "A3", "C4", "G4", "A4"], ["G3", "B3", "D4", "A4", "B4"], ["E3", "G3", "B3", "D4", "F#4"], ["D3", "A3", "C4", "E4", "F4"]
    low = {id(C): "C2", id(AM): "A1", id(F): "F1", id(G): "G1", id(EM): "E2", id(DM): "D2"}
    one = [C, C, AM, AM, F, F, G, G]; two = [EM, EM, F, F, DM, DM, G, G]
    song = one + one + two + one + [AM, AM, F, F] + one + two + [C, C, F, F, G, G, C, C]
    assert len(song) == 60
    for bar, ch in enumerate(song):
        still = 32 <= bar < 36
        for i, n in enumerate(ch[:4]): B1.note(pad, n, bar * 4, 4.0, 0.070 if not still else 0.10, pan=(-0.7, -0.25, 0.25, 0.7)[i], room=0.55, hard=0.10, loose=0)
        if bar % 2 == 0:
            for i, n in enumerate(ch[1:]): B1.note(epiano, n, bar * 4 + 0.05 * i, 3.0, 0.075, pan=-0.35 + 0.22 * i, room=0.45, hard=0.22, loose=0.003)
        if bar >= 2: drops(D1, bar, [n.replace("4", "5").replace("3", "4").replace("2", "3") for n in ch], [2, 4, 3, 1] if bar % 2 else [3, 1, 4, 2], 0.050 if not still else 0.038, pattern="x...x..x" if bar % 4 < 2 else "..x..x.x", room=0.65)
        if bar >= 4 and not still:
            B1.note(abass, low[id(ch)], bar * 4, 2.4, 0.24, room=0.05, hard=0.12, loose=0); B1.note(abass, low[id(ch)], bar * 4 + 3, 0.8, 0.13, room=0.05, hard=0.12, loose=0)
        if bar >= 8 and not still:
            beats(D1, relay, bar, "x.......x.....x.", 0.034, f=60, pan=-0.45, room=0.5, hard=0.25)
            if bar >= 16: beats(D1, rim, bar, "....x.......x...", 0.030, f=60, pan=0.45, room=0.55, hard=0.25)
    W = ["-:1 E5:1 G5:1 D5:1 C5:3 -:1", "-:.5 A5:.5 G5:1 E5:2 D5:3 -:1", "-:2 C5:1 D5:1 E5:2 G5:2", "-:1 G4:.5 A4:.5 C5:2 D5:3 -:1"]
    for bar, i in ((9, 0), (13, 1), (19, 2), (25, 3), (33, 0), (38, 2), (43, 1), (49, 3), (53, 0), (56, 1)): D1.line(kalimba, bar * 4, W[i], 0.12, pan=0.2, room=0.6, hard=0.3, loose=0.004)
    for bar, i in ((17, 3), (23, 0), (29, 1), (41, 2), (47, 0), (51, 2)): D1.line(flute, bar * 4, W[i], 0.060, pan=-0.25, room=0.65, hard=0.2, loose=0.004)
    return B1.done(2.8, 6000) + D1.done(2.4, 7000)

# ---- what is heard of the farm: sines, soft plastic, a fan, and instruments that say what they found in C major ---------------------------------
import sfx
from sfx import tone, fall, band, noise, mix, swell, ts, ring, n_of, square, saw, tri

class Lab(sfx.Voice):
    run = (523, 659, 784, 1047); two = (784, 1047); chord = (523, 659, 784, 988); coins = (2093, 2637, 2349, 3136); low = 1.0
    def body(s, f, d=0.10, g=1.0): return g * (tone(f * 1.1, f * 0.7, d, 0.5) * fall(d, 0.003, d * 0.22) + 0.10 * tone(f * 3.0, f * 2.8, d) * fall(d, 0.001, d * 0.08))      # rubber on a clean floor
    def wood(s, f, d=0.08, g=1.0): return g * (tone(f * 1.5, f * 1.42, d, 0.5) + 0.22 * tone(f * 4.1, f * 4.0, d)) * fall(d, 0.0008, d * 0.12)      # a case of hard plastic
    def tin(s, f, d=0.12, g=1.0): return g * (tone(f * 1.5, f * 1.5, d) + 0.40 * tone(f * 3.6, f * 3.6, d) + 0.12 * tone(f * 6.3, f * 6.3, d)) * fall(d, 0.0006, d * 0.22)      # a beaker that is touched
    def snap(s, r, f=2400, g=1.0): return g * (1.1 * band(noise(r, 0.025), f * 0.9, f * 2.8) * fall(0.025, 0.0004, 0.0030) + 0.5 * tone(f * 1.2, f * 1.0, 0.025) * fall(0.025, 0.0005, 0.005))      # a switch
    def bell(s, f, d, g=1.0): t = ts(d); return g * (np.sin(2 * np.pi * f * t) * fall(d, 0.004, d / 4.0) + 0.16 * np.sin(2 * np.pi * f * 2.0 * t) * fall(d, 0.002, d / 8) + 0.14 * np.sin(2 * np.pi * f * 1.004 * t) * fall(d, 0.04, d / 3))
    def pop(s, r, f, d=0.055, g=1.0): return g * (tone(f * 1.05, f * 2.0, d, 0.5) * fall(d, 0.0012, 0.013) + 0.5 * band(noise(r, d), 1200, 7000) * fall(d, 0.0005, 0.0035))
    def word(s, a, b, d, g=1.0): return g * (tone(a, b, d, 0.5) + 0.12 * tone(3 * a, 3 * b, d, 0.5)) * swell(d, 0.5)      # an instrument says a number
    def leaves(s, r, d, lo=1200, hi=4800, grains=34, g=1.0): return super().leaves(r, d, lo * 1.1, hi * 1.15, max(6, int(grains * 0.8)), g)
    def call(s, k):                                                        # a sensor somewhere that has measured something
        songs = [[(0.0, 1568, 1568, 0.06), (0.16, 2093, 2093, 0.09)], [(0.0, 1319, 1319, 0.05), (0.10, 1319, 1319, 0.05), (0.20, 1760, 1760, 0.12)], [(0.0, 2349, 1760, 0.22)]]
        return mix(0.95, *[(at + e, g * tone(a, b, d, 1.0) * swell(d, 0.7)) for at, a, b, d in songs[k] for e, g in ((0, 1.0), (0.13, 0.22), (0.26, 0.07))])
    def wind(s): t = ts(8.0); fan = sum(g * np.sin(2 * np.pi * f * t + p) * (0.8 + 0.2 * np.cos(2 * np.pi * k / 8.0 * t + p)) for f, g, k, p in ((98, 0.07, 1, 0), (196, 0.045, 2, 1), (294, 0.02, 3, 2))); return ring(8.0, s.seed + 1, [(300, 1400, 0.9, 0.125, 0.5), (2400, 6200, 0.22, 0.25, 1.0)]) + 0.4 * ring(8.0, s.seed + 2, [(300, 1400, 1.0, 0, 1)]) + fan
    def motor(s): t = ts(6.0); return sum(g * np.sin(2 * np.pi * f * t) for f, g in ((165, 0.30), (330, 0.42), (495, 0.20), (660, 0.14), (990, 0.06))) * (0.92 + 0.08 * np.cos(2 * np.pi * 6 * t)) + ring(6.0, s.seed + 3, [(1200, 3200, 0.16, 6, 1.0)])
    def reel(s): t = ts(4.8); return ring(4.8, s.seed + 4, [(1800, 5600, 0.7, 17.5, 1.8), (600, 1600, 0.25, 17.5, 1.0)]) + 0.08 * np.sin(2 * np.pi * 660 * t) * (0.5 - 0.5 * np.cos(2 * np.pi * 17.5 * t))
    def sheet(s):
        o = super().sheet(); r = s.r(9)
        o["tap"] = mix(0.07, (0, tone(1568, 1568, 0.06) * fall(0.06, 0.001, 0.013)), (0, 0.25 * s.snap(r, 3600)))
        o["no"] = mix(0.30, *[(at, tone(f, f, 0.11) * swell(0.11, 0.35)) for at, f in ((0.0, 330), (0.14, 262))])
        o["step"] = mix(0.14, (0, 1.8 * band(noise(r, 0.07), 80, 520) * fall(0.07, 0.004, 0.013)), (0.004, 0.12 * tone(880, 760, 0.03) * fall(0.03, 0.001, 0.006)))
        o["suck"] = mix(0.44, (0, s.air(r, 0.42, 700, 3600, 0.8)), (0, 0.4 * tone(220, 440, 0.42, 1.0) * swell(0.42, 0.8)))
        return o

def sounds(folder): sfx.write(Lab(61), folder)

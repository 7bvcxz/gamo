"""Tiny Clay Farm (#293): a toy farm on a kitchen table. Wooden bars struck with soft mallets, a small guitar, and hands that clap when it goes well."""
from kit import *

def bars_of(R, bar, chord, order, loud, steps=8, pan=0.3, how=marimba):
    for i in range(steps): R.note(how, chord[order[i % len(order)]], bar * 4 + i * 4 / steps, 0.5, loud * (1.0 if i % 2 == 0 else 0.72), pan=pan if i % 2 else -pan, room=0.25, hard=0.45, loose=0.004)

def title():
    """"Thumbprints": C major, 96 to the minute, 36 bars, 90 seconds."""
    B1 = Ring(36, 96); D1 = Ring(36, 96)
    C, AM, F, G, DM, EM = ["C3", "G3", "C4", "E4", "G4"], ["A2", "E3", "A3", "C4", "E4"], ["F2", "C3", "F3", "A3", "C4"], ["G2", "D3", "G3", "B3", "D4"], ["D3", "A3", "D4", "F4", "A4"], ["E3", "B3", "E4", "G4", "B4"]
    a = [C, C, AM, AM, F, F, G, G]; b = [DM, DM, EM, EM, F, F, G, G]
    song = a + a + b + a + [C, F, C, C]
    assert len(song) == 36
    for bar, ch in enumerate(song):
        bars_of(B1, bar, ch, [0, 2, 3, 4, 2, 3, 1, 3] if bar % 2 == 0 else [0, 3, 2, 4, 3, 2, 4, 1], 0.125 if bar >= 2 else 0.15)
        if bar >= 4:
            for i, at in enumerate((0, 1.5, 2, 3.5)): B1.note(guitar, ch[(1, 3, 2, 4)[i]], bar * 4 + at, 0.9, 0.085, pan=-0.35, room=0.25, hard=0.4, loose=0.006)
            B1.note(bass, ch[0], bar * 4, 1.5, 0.22, room=0.05, hard=0.3, loose=0.003); B1.note(bass, ch[0], bar * 4 + 2.5, 1.0, 0.15, room=0.05, hard=0.3, loose=0.003)
        if bar >= 8:
            beats(D1, shaker, bar, "x.x.x.x.x.x.x.x.", 0.026, f=50, pan=0.3, room=0.15, hard=0.3)
            beats(D1, wood, bar, "....x.......x.x.", 0.06, f=60, pan=-0.25, room=0.25, hard=0.4)
            if bar % 4 == 3: beats(D1, clap, bar, "........x...x...", 0.07, f=50, pan=0.1, room=0.3)
    L = "E5:1 G5:1 C6:1.5 B5:.5 A5:1 G5:1 E5:2 F5:1 A5:1 C6:1 A5:1 G5:1.5 F5:.5 D5:2 E5:1 G5:1 C6:1.5 D6:.5 E6:1 D6:1 C6:2 A5:1 F5:1 G5:1 B5:1 C6:3 -:1"
    M_ = "F5:1.5 E5:.5 D5:1 A4:1 D5:2 F5:2 G5:1 E5:1 B4:1 E5:1 G5:1.5 A5:.5 B5:2 A5:1.5 G5:.5 F5:1 C5:1 F5:1 A5:1 C6:2 B5:1 A5:1 G5:1 D5:1 G5:1 B5:1 D6:2"
    D1.line(kalimba, 32, L, 0.16, pan=0.1, room=0.3, hard=0.5, loose=0.004)
    D1.line(whistle, 64, M_, 0.085, pan=-0.1, room=0.4, hard=0.35, loose=0.006)
    D1.line(kalimba, 96, L, 0.16, pan=0.1, room=0.3, hard=0.5, loose=0.004); D1.line(marimba, 96, L.replace("6:", "7:").replace("5:", "6:"), 0.035, pan=0.45, room=0.35, hard=0.3)
    D1.line(kalimba, 128, "E5:1 G5:1 C6:2 G5:1 E5:1 C5:2 C5:4", 0.14, pan=0.1, room=0.35, hard=0.4, loose=0.004)
    return B1.done(1.4, 6000) + D1.done(1.3, 6500)

def rows():
    """"Little Rows": F major, 84 to the minute, 66 bars, 189 seconds."""
    B1 = Ring(66, 84); D1 = Ring(66, 84)
    F, DM, BB, C, GM, AM = ["F2", "C3", "F3", "A3", "C4"], ["D3", "A3", "D4", "F4", "A4"], ["A#2", "F3", "A#3", "D4", "F4"], ["C3", "G3", "C4", "E4", "G4"], ["G2", "D3", "G3", "A#3", "D4"], ["A2", "E3", "A3", "C4", "E4"]
    one = [F, F, DM, DM, BB, BB, C, C]; two = [GM, GM, C, C, AM, AM, DM, DM, BB, BB, C, C]
    song = one + one + two + one + [BB, BB, F, F, BB, BB, C, C] + one + two + [F, F]
    assert len(song) == 66, len(song)
    for bar, ch in enumerate(song):
        still = 36 <= bar < 40
        bars_of(B1, bar, ch, [0, 2, 3, 2, 4, 2, 3, 1] if bar % 2 == 0 else [1, 3, 2, 4, 3, 2, 1, 2], 0.095 if not still else 0.07, steps=8 if not still else 4)
        if bar >= 4 and not still:
            B1.note(bass, ch[0], bar * 4, 1.6, 0.22, room=0.05, hard=0.25, loose=0.003); B1.note(bass, ch[0], bar * 4 + 2.5, 1.0, 0.14, room=0.05, hard=0.25, loose=0.003)
            for i, at in enumerate((1, 3)): B1.note(guitar, ch[3 + i], bar * 4 + at, 1.0, 0.07, pan=-0.35, room=0.25, hard=0.35, loose=0.006)
        if bar >= 8 and not still:
            beats(D1, shaker, bar, "x.x.x.x.x.x.x.x.", 0.018, f=50, pan=0.3, room=0.15, hard=0.25)
            beats(D1, wood, bar, "....x.......x...", 0.045, f=60, pan=-0.25, room=0.25, hard=0.35)
    W = ["-:1 A5:1 C6:1 F5:1 G5:3 -:1", "-:.5 C6:.5 A5:1 F5:2 D5:3 -:1", "-:2 F5:1 G5:1 A5:2 C6:2", "-:1 C5:.5 D5:.5 F5:2 G5:3 -:1"]
    for bar, i in ((10, 0), (14, 1), (20, 2), (26, 3), (30, 0), (42, 2), (46, 1), (52, 3), (56, 0), (60, 2)): D1.line(kalimba, bar * 4, W[i], 0.11, pan=0.15, room=0.35, hard=0.4, loose=0.004)
    for bar, i in ((18, 3), (24, 0), (34, 1), (37, 2), (50, 0), (58, 1)): D1.line(whistle, bar * 4, W[i], 0.07, pan=-0.2, room=0.45, hard=0.3, loose=0.006)
    return B1.done(1.6, 5600) + D1.done(1.5, 6000)

# ---- what is heard of the farm: soft thumps, plops, and wooden bars in F major -------------------------------------------------------------------
import sfx
from sfx import tone, fall, band, noise, mix, swell, ts, ring, n_of, square, saw, tri

class Clay(sfx.Voice):
    run = (698, 880, 1047, 1397); two = (1047, 1397); chord = (698, 880, 1047, 1397); coins = (2093, 2794, 2637, 3520); low = 0.92
    def body(s, f, d=0.10, g=1.0): return g * tone(f * 0.8, f * 0.45, d, 0.45) * fall(d, 0.006, d * 0.24)      # a thumb into clay
    def wood(s, f, d=0.08, g=1.0): return g * (tone(f, f * 0.96, d) + 0.25 * tone(f * 4.0, f * 3.9, d) * fall(d, 0.001, d * 0.05)) * fall(d, 0.001, d * 0.22)      # a wooden bar
    def tin(s, f, d=0.12, g=1.0): return g * (tone(f * 1.0, f * 1.0, d) + 0.22 * tone(f * 3.9, f * 3.9, d)) * fall(d, 0.001, d * 0.18)
    def snap(s, r, f=2400, g=1.0): return g * (band(noise(r, 0.03), f * 0.3, f * 1.2) * fall(0.03, 0.001, 0.006) * 1.6 + 0.6 * tone(f * 0.3, f * 0.18, 0.03) * fall(0.03, 0.001, 0.006))
    def bell(s, f, d, g=1.0): t = ts(d); return g * (np.sin(2 * np.pi * f * t) * fall(d, 0.002, d / 6.0) + 0.30 * np.sin(2 * np.pi * 4 * f * t) * fall(d, 0.001, d / 22) + 0.10 * np.sin(2 * np.pi * 10 * f * t) * fall(d, 0.001, d / 40))      # marimba
    def pop(s, r, f, d=0.055, g=1.0): return g * (tone(f * 0.7, f * 1.9, d, 0.4) * fall(d, 0.003, 0.016) + 0.35 * band(noise(r, d), 500, 3500) * fall(d, 0.001, 0.005))      # a plop
    def word(s, a, b, d, g=1.0): return g * (tone(a, b, d, 0.6, tri)) * swell(d, 0.7)
    def leaves(s, r, d, lo=1200, hi=4800, grains=34, g=1.0): return super().leaves(r, d, lo * 0.9, hi * 0.8, max(6, int(grains * 0.8)), g)
    def sheet(s):
        o = super().sheet(); r = s.r(9)
        o["tap"] = mix(0.07, (0, s.bell(1397, 0.07)))
        o["no"] = mix(0.30, *[(at, s.bell(f, 0.16)) for at, f in ((0.0, 262), (0.13, 208))])
        o["step"] = mix(0.14, (0, 3.4 * tone(170, 80, 0.09, 0.4) * fall(0.09, 0.006, 0.022)), (0, 2.2 * band(noise(r, 0.06), 120, 900) * fall(0.06, 0.005, 0.013)))
        return o

def sounds(folder): sfx.write(Clay(83), folder)

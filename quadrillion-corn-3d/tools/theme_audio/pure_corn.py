"""Pure Corn (#293): a field, air, and room to think. Long soft chords, a few notes of glass, and nothing that keeps time for you."""
from kit import *

def title():
    """"Still Air": D major, 60 to the minute, 24 bars, 96 seconds."""
    B1 = Ring(24, 60); D1 = Ring(24, 60)
    D, G, BM, A, EM = ["D3", "A3", "D4", "F#4", "A4", "E5"], ["G2", "D3", "B3", "D4", "F#4", "A4"], ["B2", "F#3", "B3", "D4", "F#4", "A4"], ["A2", "E3", "A3", "C#4", "E4", "B4"], ["E3", "B3", "E4", "G4", "B4", "D5"]
    song = [D, D, G, G, BM, BM, A, A, D, D, G, G, EM, EM, A, A, BM, BM, G, G, D, A, D, D]
    assert len(song) == 24
    for bar, ch in enumerate(song):
        if bar % 2 == 0 or ch is not song[bar - 1]:
            for i, n in enumerate(ch[:5]): B1.note(pad, n, bar * 4, 8.0 if bar + 1 < len(song) and song[bar + 1] is ch else 4.0, 0.085, pan=(-0.7, -0.35, 0.0, 0.35, 0.7)[i], room=0.6, hard=0.10, loose=0)
        B1.note(epiano, ch[2], bar * 4 + 0.5, 3.0, 0.07, pan=-0.2, room=0.5, hard=0.15, loose=0.01); B1.note(epiano, ch[4], bar * 4 + 2.0, 2.0, 0.06, pan=0.25, room=0.5, hard=0.15, loose=0.01)
        if bar >= 4 and bar % 2 == 1: D1.note(glass, ch[5], bar * 4 + 1.5, 2.0, 0.055, pan=0.45, room=0.75, hard=0.2, loose=0.01)
    L = "-:2 F#5:2 A5:3 E5:1 D5:4 -:4 B4:2 D5:2 F#5:3 E5:1 C#5:4 -:4"
    D1.line(glass, 16, L, 0.085, pan=-0.1, room=0.7, hard=0.25, loose=0.01); D1.line(flute, 48, L, 0.05, pan=0.2, room=0.7, hard=0.15, loose=0.01); D1.line(glass, 64, L.replace("F#5:2 A5:3", "A5:2 D6:3"), 0.075, pan=-0.1, room=0.7, hard=0.25, loose=0.01)
    return B1.done(3.2, 5200) + D1.done(3.0, 6000)

def rows():
    """"Open Field": G major, 56 to the minute, 44 bars, 189 seconds."""
    B1 = Ring(44, 56); D1 = Ring(44, 56)
    G, EM, C, D, AM = ["G2", "D3", "B3", "D4", "A4", "B4"], ["E3", "B3", "E4", "G4", "B4", "F#5"], ["C3", "G3", "E4", "G4", "B4", "D5"], ["D3", "A3", "D4", "F#4", "A4", "E5"], ["A2", "E3", "C4", "E4", "G4", "B4"]
    one = [G, G, EM, EM, C, C, D, D]
    song = one + one + [AM, AM, C, C, G, G, D, D] + one + [EM, EM, C, C] + [G, G, C, D, G, G, G, G]
    assert len(song) == 44
    for bar, ch in enumerate(song):
        if bar % 2 == 0 or ch is not song[bar - 1]:
            for i, n in enumerate(ch[:5]): B1.note(pad, n, bar * 4, 8.0 if bar + 1 < len(song) and song[bar + 1] is ch else 4.0, 0.075, pan=(-0.7, -0.35, 0.0, 0.35, 0.7)[i], room=0.6, hard=0.08, loose=0)
        if bar >= 2: B1.note(epiano, ch[3], bar * 4 + 1.0, 3.0, 0.055, pan=-0.25, room=0.55, hard=0.12, loose=0.012)
        if bar >= 6 and bar % 2 == 0: B1.note(abass, ch[0], bar * 4, 6.0, 0.16, room=0.1, hard=0.05, loose=0)
        if bar >= 4 and bar % 4 in (1, 2): D1.note(glass, ch[5 if bar % 4 == 1 else 4], bar * 4 + (2.5 if bar % 4 == 1 else 0.5), 2.0, 0.045, pan=0.5 if bar % 8 < 4 else -0.5, room=0.8, hard=0.18, loose=0.012)
    W = ["-:1 B4:2 D5:1 A4:4", "-:2 G5:1 F#5:1 D5:4", "-:1 E5:1 D5:2 B4:4", "-:3 A4:1 B4:4"]
    for bar, i in ((8, 0), (12, 1), (18, 2), (22, 3), (26, 0), (30, 2), (34, 1), (38, 3)): D1.line(flute, bar * 4, W[i], 0.06, pan=-0.15, room=0.7, hard=0.15, loose=0.012)
    return B1.done(3.4, 4800) + D1.done(3.2, 5600)

# ---- what is heard of the farm: soft round tones, felt, and breath --------------------------------------------------------------------------------
import sfx
from sfx import tone, fall, band, noise, mix, swell, ts, ring, n_of, square, saw, tri

class Pure(sfx.Voice):
    run = (587, 740, 880, 1109); two = (880, 1109); chord = (587, 740, 880, 1109); coins = (1760, 2217, 2349, 2960); low = 0.96
    def body(s, f, d=0.10, g=1.0): return g * tone(f * 0.9, f * 0.6, d, 0.5) * fall(d, 0.005, d * 0.24)
    def wood(s, f, d=0.08, g=1.0): return g * (tone(f * 1.2, f * 1.05, d, 0.5) + 0.12 * tone(f * 3.0, f * 2.9, d)) * fall(d, 0.002, d * 0.18)
    def tin(s, f, d=0.12, g=1.0): return g * (tone(f * 1.5, f * 1.5, d) + 0.2 * tone(f * 3.0, f * 3.0, d)) * fall(d, 0.002, d * 0.2)
    def snap(s, r, f=2400, g=1.0): return g * band(noise(r, 0.03), f * 0.5, f * 1.8) * fall(0.03, 0.001, 0.006) * 1.8
    def bell(s, f, d, g=1.0): t = ts(d); return g * (np.sin(2 * np.pi * f * t) * fall(d, 0.006, d / 3.6) + 0.12 * np.sin(2 * np.pi * 2 * f * t) * fall(d, 0.004, d / 7))
    def pop(s, r, f, d=0.055, g=1.0): return g * (tone(f * 0.95, f * 1.7, d, 0.5) * fall(d, 0.002, 0.014) + 0.45 * band(noise(r, d), 900, 5000) * fall(d, 0.0008, 0.004))
    def word(s, a, b, d, g=1.0): return g * tone(a, b, d, 0.6) * swell(d, 0.9)
    def leaves(s, r, d, lo=1200, hi=4800, grains=34, g=1.0): return super().leaves(r, d, lo, hi * 0.85, max(6, int(grains * 0.8)), g)
    def sheet(s):
        o = super().sheet(); r = s.r(9)
        o["tap"] = mix(0.07, (0, tone(1175, 1175, 0.06) * fall(0.06, 0.002, 0.014)))
        o["no"] = mix(0.30, *[(at, tone(f, f, 0.12) * swell(0.12, 0.5)) for at, f in ((0.0, 294), (0.14, 247))])
        return o

def sounds(folder): sfx.write(Pure(73), folder)

"""Monochrome (#293): an old upright in the next room, heard through a wall and a tape. Few notes, soft hammers, and a brush on a drum now and then."""
from kit import *

def title():
    """"Silver Print": C minor, 72 to the minute, 28 bars, 93 seconds."""
    B1 = Ring(28, 72); D1 = Ring(28, 72)
    CM, AB, EB, BB, FM, G = ["C3", "G3", "C4", "D#4", "G4"], ["G#2", "D#3", "G#3", "C4", "D#4"], ["D#3", "A#3", "D#4", "G4", "A#4"], ["A#2", "F3", "A#3", "D4", "F4"], ["F2", "C3", "F3", "G#3", "C4"], ["G2", "D3", "G3", "B3", "D4"]
    a = [CM, CM, AB, AB, EB, EB, BB, BB]; b = [FM, FM, CM, CM, AB, AB, G, G]
    song = a + b + a + [CM, AB, CM, CM]
    assert len(song) == 28
    for bar, ch in enumerate(song):
        B1.note(piano, ch[0], bar * 4, 3.5, 0.19, pan=-0.2, room=0.35, hard=0.30, loose=0.012)
        for i, at in enumerate((1, 1.5, 2.5, 3)): B1.note(piano, ch[(2, 3, 4, 3)[i]], bar * 4 + at, 1.2, 0.085 * (1.0 if i % 2 == 0 else 0.8), pan=0.1 + 0.08 * i, room=0.35, hard=0.22, loose=0.014)
        if 8 <= bar < 24:
            beats(D1, brush, bar, "x..x..x.x..x..x.", 0.035, f=50, pan=0.2, room=0.3, hard=0.3, swing=0.12)
            D1.note(kick, 48, bar * 4, 0.3, 0.16, room=0.1, hard=0.2, loose=0.004); D1.note(kick, 48, bar * 4 + 2.5, 0.3, 0.10, room=0.1, hard=0.2, loose=0.004)
    L = "G4:1.5 D#5:.5 D5:2 C5:1 A#4:1 G4:2 G#4:1.5 C5:.5 D#5:2 D5:3 -:1 A#4:1.5 D#5:.5 G5:2 F5:1 D#5:1 D5:2 C5:1 D5:1 D#5:1 F5:1 D5:3 -:1"
    D1.line(piano, 16, L, 0.17, pan=0.15, room=0.4, hard=0.40, loose=0.012)
    D1.line(piano, 64, L, 0.16, pan=0.15, room=0.4, hard=0.38, loose=0.012)
    D1.line(piano, 96, "G4:2 D#5:2 D5:3 C5:1 C5:4 C5:4", 0.14, pan=0.1, room=0.45, hard=0.3, loose=0.012)
    return hiss(tape(dull(B1.done(1.8, 3800) + D1.done(1.8, 4200), 4200), 0.0018), 0.0045)

def rows():
    """"Contact Sheet": A minor, 68 to the minute, 54 bars, 191 seconds."""
    B1 = Ring(54, 68); D1 = Ring(54, 68)
    AM, F, C, G, DM, E = ["A2", "E3", "A3", "C4", "E4"], ["F2", "C3", "F3", "A3", "C4"], ["C3", "G3", "C4", "E4", "G4"], ["G2", "D3", "G3", "B3", "D4"], ["D3", "A3", "D4", "F4", "A4"], ["E2", "B2", "E3", "G#3", "B3"]
    one = [AM, AM, F, F, C, C, G, G]; two = [DM, DM, AM, AM, F, F, E, E]
    song = one + one + two + one + [F, F, C, C, G, G] + two + [AM, F, AM, E, AM, AM, AM, AM]
    assert len(song) == 54
    for bar, ch in enumerate(song):
        still = 32 <= bar < 38
        B1.note(piano, ch[0].replace("2", "3"), bar * 4, 3.6, 0.11, pan=-0.2, room=0.4, hard=0.25, loose=0.014)      # (an octave up and softer: the tape's dullness had left little but bass, and the map was 4.8 dB over the usual farm)
        order = (2, 4, 3, 2) if bar % 2 == 0 else (3, 2, 4, 3)
        for i in range(4 if not still else 2): B1.note(piano, ch[order[i]], bar * 4 + 1 + i * (0.75 if not still else 1.5), 1.4, 0.075 * (1.0 if i % 2 == 0 else 0.8), pan=0.1 + 0.1 * i, room=0.4, hard=0.2, loose=0.016)
        if bar >= 8 and not still:
            beats(D1, brush, bar, "x..x..x.x..x..x.", 0.028, f=50, pan=0.25, room=0.3, hard=0.25, swing=0.12)
            D1.note(kick, 46, bar * 4, 0.3, 0.08, room=0.1, hard=0.15, loose=0.004)
            if bar % 2 == 1: D1.note(rim, 60, bar * 4 + 3, 0.1, 0.035, pan=-0.3, room=0.4)
    W = ["-:1 E5:1 C5:1 A4:1 B4:3 -:1", "-:.5 A4:.5 C5:1 E5:2 D5:3 -:1", "-:2 G4:1 A4:1 C5:2 B4:2", "-:1 C5:.5 B4:.5 A4:2 E4:3 -:1"]
    for bar, i in ((6, 0), (10, 1), (14, 2), (18, 3), (22, 0), (26, 1), (30, 2), (38, 3), (42, 0), (46, 1), (49, 2)): D1.line(piano, bar * 4, W[i], 0.13, pan=0.2, room=0.45, hard=0.32, loose=0.014)
    return hiss(tape(dull(B1.done(2.0, 4200) + D1.done(2.0, 4600), 5200), 0.0018), 0.0040)

# ---- what is heard of the farm: felt hammers, a shutter, paper and a dull drum ------------------------------------------------------------------
import sfx
from sfx import tone, fall, band, noise, mix, swell, ts, ring, n_of, square, saw, tri

class Print(sfx.Voice):
    run = (523, 622, 784, 1047); two = (784, 1047); chord = (523, 622, 784, 932); coins = (1568, 2093, 1865, 2489); low = 0.9
    def body(s, f, d=0.10, g=1.0): return g * tone(f * 0.85, f * 0.5, d, 0.5) * fall(d, 0.004, d * 0.26)
    def wood(s, f, d=0.08, g=1.0): return g * (tone(f * 0.9, f * 0.66, d, 0.5) + 0.2 * tone(f * 2.4, f * 2.2, d)) * fall(d, 0.002, d * 0.18)
    def tin(s, f, d=0.12, g=1.0): return g * (tone(f, f * 0.98, d) + 0.3 * tone(f * 2.76, f * 2.74, d)) * fall(d, 0.001, d * 0.13)
    def snap(s, r, f=2400, g=1.0): return g * (band(noise(r, 0.03), f * 0.3, f * 1.4) * fall(0.03, 0.0006, 0.005) * 2.0 + 0.5 * tone(f * 0.5, f * 0.3, 0.03) * fall(0.03, 0.0005, 0.004))      # a shutter
    def bell(s, f, d, g=1.0): t = ts(d); return g * (np.sin(2 * np.pi * f * t) * fall(d, 0.004, d / 5.5) + 0.22 * np.sin(2 * np.pi * 2 * f * t) * fall(d, 0.003, d / 11))
    def pop(s, r, f, d=0.055, g=1.0): return g * (tone(f * 0.8, f * 1.5, d, 0.5) * fall(d, 0.002, 0.013) + 0.8 * band(noise(r, d), 400, 3200) * fall(d, 0.0008, 0.005))
    def word(s, a, b, d, g=1.0): return g * (tone(a * 0.5, b * 0.5, d, 0.7) + 0.4 * tone(a, b, d, 0.7)) * swell(d, 0.8)
    def leaves(s, r, d, lo=1200, hi=4800, grains=34, g=1.0): return super().leaves(r, d, lo * 0.8, hi * 0.7, grains, g)
    def sheet(s):
        o = super().sheet(); r = s.r(9)
        o["tap"] = mix(0.06, (0, s.snap(r, 1800)))
        o["no"] = mix(0.30, *[(at, s.word(f, f * 0.97, 0.12)) for at, f in ((0.0, 311), (0.13, 233))])
        return o

def sounds(folder): sfx.write(Print(79), folder)

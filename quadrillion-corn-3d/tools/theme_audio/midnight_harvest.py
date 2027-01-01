"""Midnight Harvest (#291): a night shift. Relays, a large thing that hums two floors down, an electric piano on a tired tape, iron a long way off."""
from kit import *

def title():
    """"Sodium Lamps": D minor, 69 to the minute, 28 bars, 97 seconds. The yard at night before anybody has come: a hum, a few lamps, and a reed that knows the tune."""
    R = Ring(28, 69)
    DM, BB, GM, AS, FM, EH, A7 = ["D2", "A2", "F3", "C4", "D4"], ["Bb1", "F2", "D3", "A3", "D4"], ["G1", "D2", "Bb2", "F3", "G3"], ["A1", "E2", "G3", "D4", "E4"], ["F1", "C2", "A2", "E3", "G3"], ["E2", "Bb2", "G3", "D4"], ["A1", "E2", "G3", "C#4", "E4"]
    a = [DM, BB, GM, AS, DM, FM, GM, A7]; b = [BB, FM, GM, DM, BB, FM, EH, A7]
    song = [DM, DM] + a + b + a + [DM, DM]
    assert len(song) == 28
    for bar in range(0, 28, 4): R.note(drone, 36.71, bar * 4, 16, 0.30, room=0.2, loose=0)
    for bar, ch in enumerate(song):
        for i, n in enumerate(ch): R.note(epiano, n, bar * 4 + (0, 0.5, 1.5, 2.0, 3.0)[i], 3.4 - 0.4 * i, 0.30 if i == 0 else 0.20, pan=(-0.1, -0.35, 0.2, 0.4, -0.2)[i], room=0.34, hard=0.28)
        if bar >= 2:
            beats(R, relay, bar, "..o...o...o..o..", 0.055, f=60 + bar % 3, pan=0.45, room=0.3); R.note(heart, 60, bar * 4, 0.3, 0.20, room=0.1); R.note(heart, 60, bar * 4 + 2.5, 0.3, 0.09, room=0.1)
        if bar % 4 == 3: R.note(clank, 208 + 23 * (bar % 3), bar * 4 + 2, 1.5, 0.055, pan=-0.6, room=0.9); R.note(steam, 9 + bar, bar * 4 + 3, 1.4, 0.05, pan=0.6, room=0.6)
        if 10 <= bar < 26:
            for i, n in enumerate(ch[2:]): R.note(pad, n, bar * 4, 4.0, 0.075, pan=(-0.6, 0.1, 0.6)[i % 3], room=0.45, hard=0.22, loose=0.02)
    A = "A4:1.5 G4:.5 F4:2 F4:1 D4:1 A3:2 Bb3:1.5 C4:.5 D4:1 F4:1 E4:3 -:1 F4:1.5 G4:.5 A4:2 G4:1 E4:1 C4:2 D4:1.5 C4:.5 Bb3:1 D4:1 C#4:3 -:1"
    B = "D4:2 F4:1 A4:1 C5:1.5 A4:.5 G4:2 Bb4:1.5 A4:.5 G4:1 F4:1 E4:1 F4:1 D4:2 D4:1 F4:1 A4:2 C5:1 A4:1 G4:2 G4:1 F4:1 E4:1 D4:1 E4:3 -:1"
    R.line(reed, 8, A, 0.17, pan=0.10, room=0.55, hard=0.4, loose=0.012)
    R.line(epiano, 40, B, 0.24, pan=-0.12, room=0.42, hard=0.5, loose=0.010)
    R.line(reed, 72, A, 0.17, pan=0.10, room=0.55, hard=0.45, loose=0.012); R.line(glass, 72 + 4, "-:2 A5:1 F5:1 -:4 -:2 G5:1 E5:1 -:4 -:2 E5:1 C5:1 -:4 -:2 E5:1 C#5:1", 0.055, pan=-0.4, room=0.7, hard=0.3)
    return hiss(tape(dull(R.done(2.8, 3000), 5200), 0.0019, 19), 0.0011)

def rows():
    """"Night Shift": D dorian, 84 to the minute, 64 bars, 183 seconds. A line of machines that keeps its own time, and somebody who hums to himself beside it."""
    R = Ring(64, 84)
    DM, G9, CM, AM, BB, FM = ["F3", "A3", "C4", "E4"], ["F3", "A3", "B3", "E4"], ["E3", "G3", "B3", "D4"], ["E3", "G3", "C4", "D4"], ["F3", "A3", "D4", "E4"], ["E3", "A3", "C4", "G4"]
    low = {id(DM): "D2", id(G9): "G1", id(CM): "C2", id(AM): "A1", id(BB): "Bb1", id(FM): "F1"}
    one = [DM, DM, G9, G9, DM, DM, CM, AM]; two = [BB, BB, FM, FM, G9, G9, AM, AM]
    song = one + one + two + one + [DM, DM, BB, BB, DM, DM, AM, AM] + two + one + one
    assert len(song) == 64
    walk = ((0, 1.0), (1.5, 0.6), (2.0, 0.8), (3.25, 0.5))
    for bar in range(0, 64, 4): R.note(drone, 36.71, bar * 4, 16, 0.15, room=0.2, loose=0)
    for bar, ch in enumerate(song):
        still = 32 <= bar < 40
        if not still:
            for i, (at, g) in enumerate(walk): R.note(abass, hz(low[id(ch)]) * (1.5 if i == 3 and bar % 2 else 1), bar * 4 + at, 0.42, 0.34 * g, room=0.05, hard=0.25)
        if bar >= 4 and not still:
            beats(R, relay, bar, "x.o.x.oox.o.x.o." if bar % 4 != 3 else "x.o.x.oox.oox.oo", 0.050, f=70, pan=0.42, room=0.18, swing=0.02)
            R.note(kick, 50, bar * 4, 0.3, 0.26, room=0.05, hard=0.2); R.note(kick, 50, bar * 4 + 2.5, 0.3, 0.16, room=0.05, hard=0.2)
            if bar >= 8: R.note(brush, 33, bar * 4 + 1, 0.2, 0.075, pan=-0.2, room=0.3); R.note(brush, 34, bar * 4 + 3, 0.2, 0.075, pan=-0.2, room=0.3)
        if bar % 8 == 7: R.note(steam, 20 + bar, bar * 4 + 2, 1.7, 0.045, pan=0.7, room=0.6)
        if bar % 8 == 4: R.note(clank, 185, bar * 4 + 3, 1.5, 0.036, pan=-0.7, room=0.9)
        # the chord: two short words of the electric piano in a bar, and in the middle a long one
        if still: 
            for i, n in enumerate(ch): R.note(epiano, n, bar * 4 + 0.25 * i, 3.6, 0.17, pan=(-0.4, -0.1, 0.2, 0.4)[i], room=0.5, hard=0.2)
        elif bar >= 2:
            for at, g in (((0.5, 1.0), (2.5, 0.7)) if bar % 2 else ((0.0, 1.0), (1.75, 0.6))):
                for i, n in enumerate(ch): R.note(epiano, n, bar * 4 + at, 0.9, 0.125 * g, pan=(-0.4, -0.1, 0.2, 0.4)[i], room=0.3, hard=0.25)
        if 16 <= bar < 24 or 32 <= bar < 48:
            for i, n in enumerate(ch[:3]): R.note(pad, n, bar * 4, 4.0, 0.060, pan=(-0.6, 0.0, 0.6)[i], room=0.4, hard=0.15, loose=0.02)
    W = ["-:1 A4:.5 C5:.5 D5:1.5 C5:.5 A4:2 -:2", "-:.5 F4:.5 G4:.5 A4:1 G4:.5 F4:1 D4:2 -:2", "-:1 E5:1 D5:.5 C5:.5 A4:1 B4:2 -:2", "-:2 D4:.5 F4:.5 G4:1 A4:2 -:2"]
    for bar, i in ((8, 0), (12, 1), (18, 2), (26, 0), (30, 3), (44, 2), (50, 1), (56, 0), (60, 3)): R.line(reed, bar * 4, W[i], 0.115, pan=0.2, room=0.5, hard=0.3, loose=0.014)
    for bar, i in ((10, 3), (15, 1), (22, 2), (33, 0), (36, 2), (42, 3), (53, 0), (58, 1)): R.line(glass, bar * 4, W[i], 0.060, pan=-0.35, room=0.6, hard=0.25, loose=0.010)
    return hiss(tape(dull(R.done(2.2, 3000), 5600), 0.0012, 31), 0.0009, k=6)

# ---- what is heard of the farm: iron, relays, old paper, and small lamps that say yes in D minor -------------------------------------------------
import sfx
from sfx import tone, fall, band, noise, mix, swell, ts, ring, n_of, tri

class Night(sfx.Voice):
    run = (587, 698, 880, 1175); two = (880, 1175); chord = (587, 698, 880, 1175); coins = (1760, 1397, 2093, 1760); low = 0.86
    def body(s, f, d=0.10, g=1.0): return g * (tone(f, f * 0.5, d, 0.45) * fall(d, 0.002, d * 0.30) + 0.25 * tone(f * 3.1, f * 3.0, d) * fall(d, 0.001, d * 0.10))
    def wood(s, f, d=0.08, g=1.0): return g * (tone(f, f * 0.8, d, 0.5) + 0.45 * tone(f * 2.09, f * 2.05, d) + 0.30 * tone(f * 3.41, f * 3.4, d)) * fall(d, 0.0008, d * 0.17)      # a crate of iron
    def tin(s, f, d=0.12, g=1.0): d = max(d, 0.09); return g * sum(k * tone(f * m, f * m * 0.995, d) for m, k in ((1, 0.8), (1.47, 0.55), (2.09, 0.45), (3.41, 0.3))) * fall(d, 0.0008, d * 0.20)
    def snap(s, r, f=2400, g=1.0): a = band(noise(r, 0.03), f * 0.35, f * 1.7) * fall(0.03, 0.0005, 0.003); return g * 2.2 * (a + 0.6 * np.roll(a, n_of(0.009)))      # a switch goes over
    def bell(s, f, d, g=1.0):                                              # a tine under felt
        t = ts(d); w = 2 * np.pi * f / 2 * t; return g * (np.sin(w * 2 + 0.9 * np.exp(-t / 0.05) * np.sin(w)) * fall(d, 0.002, d / 4.2) + 0.30 * np.sin(w) * fall(d, 0.004, d / 5) + 0.10 * tone(f * 7.01, f * 7.01, d) * fall(d, 0.001, 0.025))
    def pop(s, r, f, d=0.055, g=1.0): f *= 0.86; return g * (tone(f, f * 1.7, d, 0.5) * fall(d, 0.0012, 0.014) + 0.7 * band(noise(r, d), 500, 3800) * fall(d, 0.0005, 0.004))
    def word(s, a, b, d, g=1.0): a *= 0.63; b *= 0.63; x = tone(a, b, d, 0.7, tri); return g * band(x * (1 + 0.5 * np.sin(2 * np.pi * 57 * ts(d))) * swell(d, 0.6), 200, 1900)      # through a small round loudspeaker
    def leaves(s, r, d, lo=1200, hi=4800, grains=34, g=1.0): return super().leaves(r, d, lo * 0.8, hi * 0.8, int(grains * 1.2), g)      # dry, and the dew on them
    def call(s, k):                                                        # crickets, and something that hoots a long way off
        if k == 1: return mix(0.95, *[(at + e, g * (tone(f, f * 0.94, d) + 0.12 * tone(2 * f, 1.88 * f, d)) * swell(d, 1.2)) for at, f, d in ((0.0, 392, 0.20), (0.30, 392, 0.13), (0.46, 370, 0.36)) for e, g in ((0, 1.0), (0.12, 0.25))])
        f = (4300, 0, 3900)[k]; return mix(0.95, *[(0.30 * j + 0.022 * i, tone(f, f * 0.99, 0.016) * swell(0.016, 1.0) * (0.5 + 0.12 * i)) for j in range(3) for i in range(5 if k == 0 else 4)])
    def wind(s): t = ts(8.0); hum = sum(g * np.sin(2 * np.pi * f * t) for f, g in ((60, 0.10), (120, 0.16), (180, 0.05), (240, 0.04))); return ring(8.0, s.seed + 1, [(90, 420, 1.0, 0.125, 0.8), (900, 2600, 0.22, 0.25, 1.6)]) + 0.35 * ring(8.0, s.seed + 2, [(90, 420, 1.0, 0, 1)]) + hum      # and the mains hum in the wires
    def motor(s): t = ts(6.0); x = sum(g * np.sin(2 * np.pi * f * t) for f, g in ((50, 0.40), (100, 0.46), (150, 0.30), (200, 0.22), (350, 0.12))); return x * (0.78 + 0.22 * np.cos(2 * np.pi * 5 * t)) + ring(6.0, s.seed + 3, [(300, 1200, 0.50, 5, 4.0), (1200, 3000, 0.22, 10, 6.0)])
    def reel(s): return ring(4.8, s.seed + 4, [(1200, 3800, 0.8, 12.5, 4.0), (300, 1100, 0.45, 12.5, 2.0)])
    def sheet(s):
        o = super().sheet(); r = s.r(9)
        o["tap"] = mix(0.05, (0, s.snap(r, 1700)), (0, 0.9 * tone(620, 480, 0.045) * fall(0.045, 0.001, 0.009)))      # every button is a switch
        o["no"] = mix(0.30, *[(at, band(tone(98, 96, 0.10, 1.0, sfx.saw) * swell(0.10, 0.35), 80, 900)) for at in (0.0, 0.14)])      # a buzzer behind a grille
        o["step"] = mix(0.16, (0, 2.4 * band(noise(r, 0.09), 30, 220) * fall(0.09, 0.005, 0.020)), (0.012, 0.25 * band(noise(r, 0.05), 900, 2600) * fall(0.05, 0.004, 0.010)))      # gravel
        o["done"] = mix(0.80, (0, s.snap(r, 1800, 0.5)), (0.03, s.bell(880, 0.5)), (0.17, s.bell(1175, 0.6)))
        o["sale"] = mix(0.85, (0, s.snap(r, 1500, 0.7)), (0.02, s.tin(420, 0.12, 0.4)), *[(0.06 + 0.06 * i, s.bell(f, 0.42, 0.62)) for i, f in enumerate(s.coins)])      # a till: the drawer, then the bells
        return o

def sounds(folder): sfx.write(Night(58), folder)

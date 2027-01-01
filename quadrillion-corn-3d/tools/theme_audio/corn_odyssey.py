"""Corn Odyssey (#292): the first village of an adventure. A square wave that whistles, a guitar that dances under it, and a drum that never doubts."""
from kit import *

LEAD = chip(0.5); THIN = chip(0.25)

def strum(R, bar, chord, loud, pattern="x.xxx.xx", pan=-0.3):
    for i, c in enumerate(pattern):
        if c != ".":
            for k, n in enumerate(chord[:4]): R.note(guitar, n, bar * 4 + i * 0.5 + 0.012 * k * (1 if i % 2 == 0 else -1), 0.45, loud * (1.0 if i % 2 == 0 else 0.7), pan=pan, room=0.2, hard=0.5, loose=0.003)

def blips(R, bar, chord, order, loud, steps=16, pan=0.4):
    for i in range(steps): R.note(THIN, chord[order[i % len(order)]], bar * 4 + i * 4 / steps, 0.2, loud * (1.0 if i % 4 == 0 else 0.7), pan=pan if i % 2 else -pan, room=0.18, hard=0.4, loose=0.001)

def title():
    """"Road to the Mill": D major, 132 to the minute, 52 bars, 95 seconds. Somebody sets out with a rake over the shoulder."""
    B1 = Ring(52, 132); D1 = Ring(52, 132)
    D, G, A, BM, EM, C = ["D3", "A3", "D4", "F#4", "A4"], ["D3", "G3", "B3", "D4", "G4"], ["E3", "A3", "C#4", "E4", "A4"], ["D3", "F#3", "B3", "D4", "F#4"], ["E3", "G3", "B3", "E4", "G4"], ["E3", "G3", "C4", "E4", "G4"]
    low = {id(D): "D2", id(G): "G1", id(A): "A1", id(BM): "B1", id(EM): "E2", id(C): "C2"}
    a = [D, D, G, A]; b = [BM, G, D, A]; c = [C, C, G, G, C, C, A, A]
    song = a + a + b + a + b + b + c + a + b + a + a + [D, G, D, D]
    assert len(song) == 52
    for bar, ch in enumerate(song):
        far = 24 <= bar < 32
        strum(B1, bar, ch, 0.11 if bar >= 4 else 0.13, "x.xxx.xx" if not far else "x...x.x.")
        if bar >= 4:
            for q in range(4): B1.note(bass, hz(low[id(ch)]) * (1.5 if q == 2 else 1), bar * 4 + q, 0.8, 0.30 if q % 2 == 0 else 0.22, room=0.05, hard=0.5, loose=0.002)
        if bar >= 8: blips(B1, bar, [n.replace("4", "5").replace("3", "4") for n in ch], [0, 2, 4, 2, 1, 3, 4, 3] if bar % 2 else [4, 3, 2, 1, 2, 3, 4, 2], 0.040 if not far else 0.030)
        if bar >= 4 and not far:
            for q in (0, 2): D1.note(kick, 54, bar * 4 + q, 0.3, 0.30, room=0.04, hard=0.5, loose=0)
            for q in (1, 3): D1.note(snare, 46, bar * 4 + q, 0.3, 0.17, room=0.3, hard=0.6, loose=0)
            beats(D1, hat, bar, "x.x.x.x.x.x.x.xx", 0.030, f=41, pan=0.25, room=0.1, hard=0.3)
            if bar % 4 == 3: beats(D1, clap, bar, "............x.x.", 0.09, f=50, pan=-0.2, room=0.3)
    L = "F#5:1 A5:1 D6:1.5 C#6:.5 B5:1 A5:1 F#5:2 G5:1 B5:1 D6:1 B5:1 A5:1.5 G5:.5 E5:2 F#5:1 A5:1 D6:1.5 E6:.5 F#6:1 E6:1 D6:2 B5:1 G5:1 A5:1 C#6:1 D6:3 -:1"
    M_ = "B5:1.5 A5:.5 F#5:1 D5:1 G5:2 B5:2 A5:1 F#5:1 D5:1 F#5:1 E5:1.5 F#5:.5 A5:2 B5:1.5 C#6:.5 D6:1 B5:1 G5:1 B5:1 D6:2 F#6:1 E6:1 D6:1 A5:1 C#6:1 E6:1 A5:2"
    N = "E5:2 G5:1 C6:1 E6:2 D6:1 C6:1 B5:2 D6:2 G5:3 -:1 E5:2 G5:1 C6:1 G6:2 E6:1 C6:1 E6:2 C#6:2 A5:3 -:1"
    how = dict(pan=0.05, room=0.22, loose=0.002)
    D1.line(LEAD, 16, L, 0.105, hard=0.5, **how); D1.line(LEAD, 48, M_, 0.105, hard=0.5, **how); D1.line(whistle, 48, M_, 0.05, pan=-0.3, room=0.4, hard=0.4)
    D1.line(LEAD, 64, L, 0.11, hard=0.6, **how); D1.line(LEAD, 80, M_, 0.10, hard=0.5, **how)
    D1.line(whistle, 96, N, 0.11, pan=0.0, room=0.45, hard=0.4, loose=0.004)
    D1.line(LEAD, 128, L, 0.115, hard=0.6, **how); D1.line(THIN, 128, L.replace("6:", "7:").replace("5:", "6:"), 0.022, pan=0.5, room=0.3, hard=0.3)
    D1.line(LEAD, 160, M_, 0.11, hard=0.6, **how); D1.line(LEAD, 176, L, 0.11, hard=0.6, **how)
    D1.line(LEAD, 192, "F#5:1 A5:1 D6:2 A5:1 F#5:1 D5:2 D5:4", 0.10, hard=0.5, **how)
    return B1.done(1.4, 6000) + D1.done(1.2, 6500)

def rows():
    """"Long Furrow": G major, 104 to the minute, 72 bars, 166 seconds. The walk between two villages, with work on the way."""
    B1 = Ring(72, 104); D1 = Ring(72, 104)
    G, C, D, EM, AM, BM = ["D3", "G3", "B3", "D4", "G4"], ["E3", "G3", "C4", "E4", "G4"], ["D3", "F#3", "A3", "D4", "F#4"], ["E3", "G3", "B3", "E4", "G4"], ["E3", "A3", "C4", "E4", "A4"], ["D3", "F#3", "B3", "D4", "F#4"]
    low = {id(G): "G1", id(C): "C2", id(D): "D2", id(EM): "E2", id(AM): "A1", id(BM): "B1"}
    one = [G, G, C, C, G, G, D, D]; two = [EM, EM, C, C, AM, AM, D, D]
    song = one + one + two + one + [EM, EM, BM, BM, C, C, D, D] + one + two + one + [G, C, G, D, G, G, G, G]
    assert len(song) == 72
    for bar, ch in enumerate(song):
        still = 32 <= bar < 40
        strum(B1, bar, ch, 0.085, "x..xx.x." if bar % 2 == 0 else "x.x.x..x")
        for i, n in enumerate(ch[1:4]): B1.note(marimba, n, bar * 4 + 1 + i * 0.5, 0.5, 0.06, pan=0.35, room=0.3, hard=0.4, loose=0.003)
        if bar >= 4 and not still:
            B1.note(bass, low[id(ch)], bar * 4, 1.4, 0.27, room=0.05, hard=0.4, loose=0.002); B1.note(bass, low[id(ch)], bar * 4 + 2.5, 0.9, 0.18, room=0.05, hard=0.4, loose=0.002)
        if bar >= 8 and not still:
            D1.note(kick, 52, bar * 4, 0.3, 0.24, room=0.04, hard=0.35, loose=0); D1.note(kick, 52, bar * 4 + 2, 0.3, 0.16, room=0.04, hard=0.35, loose=0)
            D1.note(rim, 60, bar * 4 + 1, 0.1, 0.06, pan=0.2, room=0.3); D1.note(rim, 60, bar * 4 + 3, 0.1, 0.06, pan=0.2, room=0.3)
            if bar >= 16: beats(D1, shaker, bar, "x.x.x.x.x.x.x.x.", 0.022, f=50, pan=-0.3, room=0.15, hard=0.3)
        if bar >= 16 and not still and bar % 4 >= 2: blips(B1, bar, [n.replace("4", "5").replace("3", "4") for n in ch], [0, 2, 4, 2], 0.022, steps=8)
    W = ["-:1 B5:1 D6:1 G5:1 A5:3 -:1", "-:.5 D6:.5 B5:1 G5:2 E5:3 -:1", "-:2 G5:1 A5:1 B5:2 D6:2", "-:1 D5:.5 E5:.5 G5:2 A5:3 -:1"]
    for bar, i in ((10, 0), (14, 1), (20, 2), (26, 3), (42, 0), (46, 2), (52, 1), (58, 3), (62, 0), (66, 1)): D1.line(LEAD, bar * 4, W[i], 0.070, pan=0.1, room=0.3, hard=0.4, loose=0.002)
    for bar, i in ((18, 3), (24, 0), (30, 1), (33, 2), (37, 0), (50, 2), (56, 1)): D1.line(whistle, bar * 4, W[i], 0.085, pan=-0.2, room=0.45, hard=0.3, loose=0.004)
    return B1.done(1.6, 5600) + D1.done(1.4, 6000)

# ---- what is heard of the farm: short square notes, wood, and small fanfares in D major ---------------------------------------------------------
import sfx
from sfx import tone, fall, band, noise, mix, swell, ts, ring, n_of, square, saw, tri

class Quest(sfx.Voice):
    run = (587, 740, 880, 1175); two = (880, 1175); chord = (587, 740, 880, 1175); coins = (1760, 2349, 2093, 2794); low = 1.06
    def body(s, f, d=0.10, g=1.0): return g * (tone(f * 1.3, f * 0.5, d, 0.4) * fall(d, 0.002, d * 0.24) + 0.14 * tone(f * 2.6, f * 1.0, d, 0.4, square) * fall(d, 0.001, d * 0.08))
    def wood(s, f, d=0.08, g=1.0): return g * (tone(f, f * 0.70, d, 0.5) + 0.40 * tone(f * 2.7, f * 2.4, d)) * fall(d, 0.001, d * 0.20)
    def tin(s, f, d=0.12, g=1.0): return g * (0.8 * tone(f * 2, f * 2, d, 1.0, tri) + 0.4 * tone(f * 5.4, f * 5.4, d)) * fall(d, 0.0008, d * 0.15)
    def bell(s, f, d, g=1.0): return g * (0.55 * tone(f, f, d, 1.0, square) * fall(d, 0.002, d / 7) + tone(f, f, d) * fall(d, 0.002, d / 4.5) + 0.2 * tone(2 * f, 2 * f, d) * fall(d, 0.001, d / 10))      # a coin of eight bits
    def pop(s, r, f, d=0.055, g=1.0): return g * (tone(f, f * 2.3, d, 0.5, tri) * fall(d, 0.001, 0.012) + 0.7 * band(noise(r, d), 800, 6500) * fall(d, 0.0005, 0.004))
    def word(s, a, b, d, g=1.0): return g * (0.6 * tone(a, b, d, 0.7, square) + 0.5 * tone(a, b, d, 0.7)) * swell(d, 0.6)
    def call(s, k):                                                        # a bird that knows three notes
        songs = [[(0.0, 1480, 1760, 0.08), (0.12, 1760, 1760, 0.06), (0.22, 2217, 2217, 0.10)], [(0.0, 2217, 1760, 0.12), (0.18, 2217, 1760, 0.12)], [(0.07 * i, 1976 + 180 * (i % 3), 1976 + 180 * (i % 3), 0.04) for i in range(6)]]
        return mix(0.95, *[(at, tone(a, b, d, 1.0, tri) * swell(d, 0.7)) for at, a, b, d in songs[k]])
    def sheet(s):
        o = super().sheet(); r = s.r(9)
        o["tap"] = mix(0.06, (0, 0.7 * tone(1175, 1175, 0.05, 1.0, square) * fall(0.05, 0.001, 0.010)), (0, 0.3 * s.snap(r, 3000)))
        o["no"] = mix(0.28, *[(at, band(tone(f, f * 0.96, 0.10, 1.0, square) * swell(0.10, 0.4), 80, 1800)) for at, f in ((0.0, 220), (0.12, 165))])
        return o

def sounds(folder): sfx.write(Quest(67), folder)

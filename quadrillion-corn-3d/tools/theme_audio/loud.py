#!/usr/bin/env python3
"""How loud each sound of a theme is to an ear beside the usual one: python3 tools/theme_audio/loud.py FOLDER [USUAL]. A-weighted, the loudest 50 ms of each, in decibels; and where
the middle of what is heard of it lies (hertz). A theme is not louder than the game: what is more than 3 dB over the usual is said, and so is what is far under it."""
import glob, os, sys, wave
import numpy as np
def read(p):
    w = wave.open(p); x = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float) / 32768; return x, w.getframerate()
def heard(x, sr):
    n = len(x) + 4096; X = np.fft.rfft(x, n); f = np.maximum(np.fft.rfftfreq(n, 1 / sr), 1.0); f2 = f * f
    A = 1.2589 * 12194 ** 2 * f2 * f2 / ((f2 + 20.6 ** 2) * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194 ** 2)); Y = X * A; y = np.fft.irfft(Y, n)[:len(x)]
    k = int(0.05 * sr); e = np.convolve(y * y, np.ones(k) / k)[: len(x) + k]; P = np.abs(Y) ** 2; return 10 * np.log10(e.max() + 1e-12), float((f * P).sum() / P.sum())
USUAL = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "sounds")
usual = sys.argv[2] if __name__ == "__main__" and len(sys.argv) > 2 else USUAL
for p in [] if __name__ != "__main__" else sorted(glob.glob(os.path.join(sys.argv[1], "*.wav"))):
    a, c = heard(*read(p)); b, d = heard(*read(os.path.join(usual, os.path.basename(p)))); print("%-12s %6.1f dB (%+5.1f)  %5d Hz (usual %5d) %s" % (os.path.basename(p)[:-4], a, a - b, c, d, "LOUDER" if a - b > 3 else "softer" if a - b < -5 else ""))

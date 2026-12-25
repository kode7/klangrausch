"""Synthesises the bundled demo track (own composition, no samples)."""
import subprocess, sys
import numpy as np
SR, BPM, BARS = 44100, 122, 48
beat = 60 / BPM
n = int(SR * beat * 4 * BARS)
mix = np.zeros((n + SR * 4, 2))
rng = np.random.default_rng(3)
hz = lambda m: 440 * 2 ** ((m - 69) / 12)
def put(sig, t, gain=1.0, pan=0.0):
    i = int(t * SR); sig = sig[: len(mix) - i]
    mix[i:i + len(sig), 0] += sig * gain * (1 - pan) ; mix[i:i + len(sig), 1] += sig * gain * (1 + pan)
def T(d): return np.arange(int(SR * d)) / SR
def saw(f, t, k): return sum(np.sin(2 * np.pi * f * h * t) / h * np.exp(-h / k) for h in range(1, 16) if f * h < 16000)
t = T(.35); kick = np.sin(2 * np.pi * (48 * t + 7 * (1 - np.exp(-t * 32)))) * np.exp(-t * 9)
t = T(.07); hat = np.diff(rng.normal(size=len(t)), prepend=0) * np.exp(-t * 70)
t = T(.25); clap = np.diff(rng.normal(size=len(t)), prepend=0) * np.exp(-t * 20)
chords = [(45, [57, 60, 64, 67]), (41, [57, 60, 65, 69]), (48, [55, 60, 64, 71]), (43, [55, 59, 62, 69])]
for b in range(BARS):
    t0 = b * 4 * beat; root, ch = chords[(b // 2) % 4]
    brk = 24 <= b < 28
    for q in range(4):
        if b >= 4 and not brk: put(kick, t0 + q * beat, .55)
        if b >= 12 and q % 2 and not brk: put(clap, t0 + q * beat, .10)
    for e in range(16):
        s = t0 + e * beat / 4
        if b >= 8 and e % 4 == 2: put(hat, s, .16, .2)
        if b >= 16 and e % 2: put(hat, s, .05, -.3)
        if b >= 4 and e % 4: tt = T(beat / 4); put(saw(hz(root - 12), tt, 3) * np.exp(-tt * 9), s, .28)
        if b >= 8 or b < 4:
            tt = T(.5); note = ch[(e * 3 + b) % 4] + 12 * (1 + (e % 3 == 0))
            a = saw(hz(note), tt, 2.5 + 3 * np.sin(b / 5) ** 2) * np.exp(-tt * 8)
            put(a, s, .10, .5 * np.sin(e)); put(a, s + beat * .75, .045, -.5 * np.sin(e))
    if b % 2 == 0:
        tt = T(8 * beat); env = np.minimum(tt / 1.2, 1) * np.minimum((8 * beat - tt) / .8, 1)
        for i, m in enumerate(ch): put((saw(hz(m) * 1.003, tt, 2) + saw(hz(m) * .997, tt, 2)) * env, t0, .035, .4 - .27 * i)
mix = np.tanh(mix * 1.1)
mix[-SR * 3:] *= np.linspace(1, 0, SR * 3)[:, None]
pcm = (mix / np.abs(mix).max() * .89 * 32767).astype("<i2").tobytes()
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libmp3lame", "-b:a", "192k", sys.argv[1]], input=pcm, check=True)

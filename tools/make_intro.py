"""Makes the opening's sound and the relief of its name: tools/make_intro.py app/intro
Own composition, no samples. Same key and tempo as the demo track, which follows it."""
import subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import distance_transform_edt, gaussian_filter
from scipy.signal import butter, fftconvolve, sosfilt

OUT, SR, BEAT, BEATS = sys.argv[1], 48000, 60 / 122, 24  # app/scripts/intro.gd counts the same beats
NAME, FONT = "KLANGRAUSCH", "app/fonts/ChakraPetch-SemiBold.ttf"
rng = np.random.default_rng(7)
n = int(SR * BEAT * BEATS)
dry, wet = np.zeros((n, 2)), np.zeros((n, 2))
hz = lambda m: 440 * 2 ** ((m - 69) / 12)
T = lambda beats: np.arange(int(SR * BEAT * beats)) / SR
band = lambda x, lo, hi: sosfilt(butter(2, [lo, hi], "band", fs=SR, output="sos"), x)


def put(sig, beat, gain, pan=0.0, room=0.4):
    i = int(beat * BEAT * SR)
    edge = np.minimum(np.minimum(np.arange(len(sig)) / 96, 1), np.arange(len(sig))[::-1] / (len(sig) * .15)).clip(0, 1)  # no clicks
    sig = sig * (edge if sig.ndim == 1 else edge[:, None])
    sig = np.stack([sig * (1 - pan), sig * (1 + pan)], 1)[: n - i] * gain if sig.ndim == 1 else sig[: n - i] * gain
    dry[i:i + len(sig)] += sig
    wet[i:i + len(sig)] += sig * room


def saw(f, t, soft):
    return sum(np.sin(2 * np.pi * f * h * t + h) / h * np.exp(-h / soft) for h in range(1, 24) if f * h < 15000)


# The drop hovers and falls.
t = T(4.2)
put(sum(np.sin(2 * np.pi * hz(m) * t + m) for m in (81, 88, 93)) * np.minimum(t / .8, 1) * np.exp(-np.maximum(t - 2 * BEAT, 0) * 4), 0, .035, 0, 1.2)
t = T(2)
fall = 1500 * np.exp(-1.5 * (t / t[-1]) ** 2)
put(np.sin(2 * np.pi * np.cumsum(fall) / SR) * (t / t[-1]) ** 2, 2, .05, 0, .8)
# It hits: a plop, and something large below answers.
t = T(3)
put(np.sin(2 * np.pi * np.cumsum(420 + 900 * np.minimum(t / .09, 1) ** 2) / SR) * np.exp(-t * 22), 4, .42, 0, 1.0)
put(np.sin(2 * np.pi * (46 * t + 3 * (1 - np.exp(-t * 12)))) * np.exp(-t * 1.9), 4, .50, 0, .1)
# The line sounds, first alone, then with all the others.
t = T(12)
grow = t / t[-1]
for i, m in enumerate((33, 40, 45, 52, 57)):
    for side in (-1, 1):
        put(saw(hz(m) * (1 + side * .0022), t, 2.2 + 1.2 * i) * np.clip(grow * 5 - i * .75, 0, 1) ** 1.5 * (.55 + .45 * np.sin(t * (.9 + .3 * i)) ** 2), 4, .050, side * .55)
# Rushing: noise that climbs, and stops for a breath before the hit.
t = T(7.6)
u = t / t[-1]
noise = rng.normal(size=(2, len(t)))
rush = sum(np.stack([band(noise[s], lo, lo * 2.2) for s in (0, 1)], 1) * np.exp(-((u - at) / .28) ** 2)[:, None] for lo, at in ((300, .25), (700, .55), (1600, .8), (3600, 1.0)))
put(rush * (u ** 1.6)[:, None], 8, .30, 0, .35)
# One note for every letter.
for i, m in enumerate((57, 60, 64, 67, 69, 72, 76, 79, 81, 84, 88)):
    t = T(3)
    pluck = saw(hz(m), t, 3.5) * np.exp(-t * 6) + .5 * np.sin(2 * np.pi * hz(m + 12) * t) * np.exp(-t * 9)
    for echo in range(4):
        put(pluck, 10 + i * .5 + echo * .75, .15 * .42 ** echo, (-1) ** echo * (i / 10 - .5), .7)
# The name stands.
t = T(8)
put(np.sin(2 * np.pi * (41 * t + 9 * (1 - np.exp(-t * 14)))) * np.exp(-t * 1.5), 16, .85, 0, .05)
crash = np.stack([band(rng.normal(size=len(t)), 2500, 11000) for _ in (0, 1)], 1) * np.exp(-t * 2.6)[:, None]
put(crash, 16, .16, 0, .7)
for i, m in enumerate((45, 52, 57, 60, 64, 67, 71, 76)):
    for side in (-1, 1):
        put(saw(hz(m) * (1 + side * .003), t, 3.4) * np.exp(-t * .55) * np.minimum(t / .015, 1), 16, .052, side * (.2 + .08 * i), .7)
for i in range(14):
    t = T(2)
    m = (81, 88, 84, 91, 93, 88, 96)[i % 7]
    put(np.sin(2 * np.pi * hz(m) * t + 1.2 * np.sin(2 * np.pi * hz(m) * 3.5 * t) * np.exp(-t * 12)) * np.exp(-t * 7), 16.5 + i * .5, .045 * (1 - i / 16), np.sin(i * 2.1) * .8, 1.2)

t = np.arange(int(SR * 2.6)) / SR
room = np.stack([band(rng.normal(size=len(t)), 180, 7500) for _ in (0, 1)], 1) * np.exp(-t * 2.4)[:, None]
room /= np.sqrt((room ** 2).sum(0))
mix = dry + .55 * np.stack([fftconvolve(wet[:, s], room[:, s])[:n] for s in (0, 1)], 1)
mix[-int(SR * BEAT * 3):] *= np.linspace(1, 0, int(SR * BEAT * 3))[:, None] ** 1.5  # the demo track takes over
mix = np.tanh(mix * 1.25)
pcm = (mix / np.abs(mix).max() * .84 * 32767).astype("<i2").tobytes()
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-", "-map_metadata", "-1", "-c:a", "libmp3lame", "-b:a", "192k", OUT + "/intro.mp3"], input=pcm, check=True)

# The relief. Red: how high the lines rise; green: which letter; blue: its sharp shape.
W, H, FINE = 1024, 192, 4
font = ImageFont.truetype(FONT, 128 * FINE)
gap = 16 * FINE
wide = [font.getlength(c) for c in NAME]
total = sum(wide) + gap * (len(NAME) - 1)
scale = .94 * W * FINE / total
font = ImageFont.truetype(FONT, int(128 * FINE * scale))
wide, gap = [font.getlength(c) for c in NAME], gap * scale
x = (W * FINE - sum(wide) - gap * (len(NAME) - 1)) / 2
flat, which = np.zeros((H * FINE, W * FINE)), np.zeros((H * FINE, W * FINE))
top, bottom = font.getbbox("H")[1], font.getbbox("H")[3]
for i, c in enumerate(NAME):
    img = Image.new("L", (W * FINE, H * FINE))
    ImageDraw.Draw(img).text((x, H * FINE / 2 - (top + bottom) / 2), c, 255, font)
    flat = np.maximum(flat, np.asarray(img) / 255)
    which[:, int(x - gap / 2):] = i / (len(NAME) - 1)
    x += wide[i] + gap
print("cap height / width of the texture: %.3f" % ((bottom - top) / (W * FINE)))
inside = distance_transform_edt(flat > .5)
relief = gaussian_filter(np.clip(inside / (5 * FINE), 0, 1) ** .6, 1.6 * FINE)
small = lambda a: a.reshape(H, FINE, W, FINE).mean((1, 3))
rgb = np.stack([small(relief / relief.max()), small(which), small(flat)], 2)
Image.fromarray((rgb * 255 + .5).astype("u1")).save(OUT + "/name.png", optimize=True)

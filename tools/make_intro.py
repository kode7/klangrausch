"""Makes the relief of the opening's name, and cuts its music when given the song:
tools/make_intro.py app/intro [junglone.mp3]
The song: "junglone" by cinameng, CC0, 118 BPM, from https://opengameart.org/content/junglone"""
import subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import distance_transform_edt, gaussian_filter, gaussian_filter1d, maximum_filter1d
from scipy.signal import butter, sosfilt, sosfiltfilt

OUT, SR, BEAT, BEATS = sys.argv[1], 48000, 60 / 118, 24  # app/scripts/intro.gd counts the same beats
HIT, NAMED = 4, 16  # beats: the drop hits, the name stands
CLIMAX = 77.333  # seconds into the song, falls on NAMED: eight beats before the snares, which stay out
BASS = 0.0  # dB, at most, compared with all the rest (the song has +9). Headphones make more of it than speakers
LOUD = -16.0  # LUFS
PEAK = .8
NAME, FONT = "KLANGRAUSCH", "app/fonts/ChakraPetch-SemiBold.ttf"
RAW = ["-f", "f32le", "-ar", str(SR), "-ac", "2"]


def ffmpeg(args, data=None):
    return subprocess.run(["ffmpeg", "-y", "-hide_banner", "-nostats", *args], input=data, capture_output=True, check=True)


def level(y):
    return 20 * np.log10(np.sqrt((y ** 2).mean()) + 1e-9)


def loudness(y):
    said = ffmpeg([*RAW, "-i", "-", "-af", "ebur128=framelog=quiet", "-f", "null", "-"], y.astype("<f4").tobytes()).stderr.decode()
    return float([l for l in said.splitlines() if l.strip().startswith("I:")][-1].split()[1])


def music(song):
    n = int(SR * BEAT * BEATS)
    x = np.frombuffer(ffmpeg(["-ss", str(CLIMAX - NAMED * BEAT), "-t", str(BEATS * BEAT + .2), "-i", song, *RAW, "-"]).stdout, "<f4")
    x = x.reshape(-1, 2)[:n].astype(float)
    beat = np.arange(n) / SR / BEAT
    low = sosfiltfilt(butter(4, 110, "low", fs=SR, output="sos"), x, axis=0)
    rest = x - low
    full = (beat > NAMED) & (beat < NAMED + 4)
    low *= 10 ** (min(BASS - level(low[full]) + level(rest[full]), 0) / 20)
    x = low + rest
    far = sosfilt(butter(2, 900, "low", fs=SR, output="sos"), x, axis=0) * .8
    near = np.clip((beat - HIT + .1) / .15, 0, 1)[:, None]  # it opens when the drop hits
    x = far * (1 - near) + x * near
    x *= (np.clip(beat / 1.5, 0, 1) ** 1.5 * np.clip((BEATS - beat) / 4, 0, 1) ** 1.3)[:, None]  # the first track takes over
    x *= 10 ** ((LOUD - loudness(x)) / 20)
    # A few hits stand far above the rest: they are turned down for a moment, 5 ms ahead.
    over = maximum_filter1d(np.abs(x).max(1), int(.01 * SR)) / PEAK
    x /= np.maximum(gaussian_filter1d(np.maximum(over, 1), .0025 * SR), over.clip(1))[:, None]
    print("turned down at most %.1f dB, %.1f %% of the time" % (20 * np.log10(max(over.max(), 1)), 100 * (over > 1).mean()))
    ffmpeg([*RAW, "-i", "-", "-map_metadata", "-1", "-c:a", "libmp3lame", "-b:a", "192k", OUT + "/intro.mp3"], x.astype("<f4").tobytes())


if len(sys.argv) > 2:
    music(sys.argv[2])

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

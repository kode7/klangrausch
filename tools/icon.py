#!/usr/bin/env python3
"""Draws app/icon.png: a neon drop with level bars, above the rings it makes."""
import sys
import numpy as np
from PIL import Image

N, FINE = 512, 3
y, x = np.mgrid[0:N * FINE, 0:N * FINE] / (N * FINE) * 2 - 1
mix = lambda a, b, t: a + (b - a) * t[..., None]
step = lambda a, b, v: (lambda t: t * t * (3 - 2 * t))(np.clip((v - a) / (b - a), 0, 1))
CYAN, PINK, AMBER = np.array([.05, .85, 1.]), np.array([1., .10, .55]), np.array([1., .55, .12])

# Rounded square, dark violet, lighter towards the bottom.
q = np.maximum(np.abs(np.stack([x, y])) - .72, 0)
box = np.hypot(*q) + np.minimum(np.maximum(np.abs(x) - .72, np.abs(y) - .72), 0) - .25
img = mix(np.array([.010, .008, .035]), np.array([.10, .015, .13]), step(-.9, 1., y))

# The drop: a circle and the two tangents that meet above it.
cx, cy, r, tip = 0., .12, .40, -.72
d = np.hypot(x - cx, y - cy) - r
far = cy - tip
sin = r / far
cos = np.sqrt(1 - sin * sin)
side = np.abs(x) * cos + (tip - y) * sin          # distance from the tangent
along = (y - tip) * cos + np.abs(x) * sin
cone = (along > 0) & (along < far * cos)
d = np.where(cone, np.maximum(side, -9) * 1., d)
d = np.where((along <= 0), np.hypot(x, y - tip), d)
d = np.where(cone & (np.hypot(x - cx, y - cy) < r), np.minimum(d, np.hypot(x - cx, y - cy) - r), d)

tone = mix(CYAN, PINK, step(-.45, .45, x * .8 + y * .7))
tone = tone + (AMBER - tone) * step(.15, .75, x * .5 + y)[..., None] * .55
tube = np.abs(d)
img += tone * (np.exp(-tube / .035) * .55 + np.exp(-tube / .15) * .20)[..., None]
img += (tone * .35 + .65) * step(.030, .016, tube)[..., None]

# Level bars inside.
for i, tall in enumerate([.10, .21, .30, .17, .08]):
    bx = (i - 2) * .125
    b = np.hypot(x - bx, np.maximum(np.abs(y - .13) - tall, 0)) - .030
    c = CYAN + (PINK - CYAN) * i / 4
    img += c * (np.exp(-np.maximum(b, 0) / .035) * .45)[..., None]
    img += (c * .45 + .55) * step(.008, -.006, b)[..., None]

# Rings on the water below.
for k, (rx, power) in enumerate([(.30, .8), (.52, .42), (.74, .2)]):
    e = np.abs(np.hypot(x / rx, (y - .74) / (rx * .16)) - 1) * rx * .3
    outside = step(-.005, .03, d)
    img += tone * ((np.exp(-e / .010) * power + np.exp(-e / .05) * power * .25) * outside)[..., None]

img = 1 - np.exp(-img * 1.25)
alpha = step(.006, -.006, box)
img += np.array([.4, .3, .8]) * (step(.02, 0, np.abs(box + .012)) * .25)[..., None]
out = np.dstack([np.clip(img, 0, 1) ** (1 / 1.35), alpha])
out = out.reshape(N, FINE, N, FINE, 4).mean((1, 3))
Image.fromarray((out * 255).astype(np.uint8), "RGBA").save(sys.argv[1])

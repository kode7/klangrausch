#!/usr/bin/env python3
"""Counts flashes per second in the films written by `-- --flash` (32x20 RGB, 30 fps).

Follows the WCAG general-flash definition: a flash is a pair of opposing changes in
relative luminance of at least 0.1 with the darker state below 0.8. More than three a
second over a quarter of the view is the limit. A screening aid, not a certified test.
"""
import sys
W, H, FPS = 32, 20, 30
LIN = [((c / 255 + .055) / 1.055) ** 2.4 if c > 10 else c / 255 / 12.92 for c in range(256)]
for path in sys.argv[1:]:
    d = open(path, 'rb').read()
    n = len(d) // (W * H * 3)
    if len(d) != 180 * W * H * 3:
        print(f"{path[-6:-4]}  UNGÜLTIG: Aufnahme unvollständig ({n} von 180 Bildern)")
        continue
    flips = []  # per cell: frame numbers of opposing transitions
    for cell in range(W * H):
        y = [0.2126 * LIN[d[o]] + 0.7152 * LIN[d[o + 1]] + 0.0722 * LIN[d[o + 2]]
             for o in range(cell * 3, len(d), W * H * 3)]
        lo = hi = y[0]; way = 0; at = []
        for f, v in enumerate(y):
            lo, hi = min(lo, v), max(hi, v)
            if way <= 0 and v - lo >= .1 and lo < .8: at.append(f); way = 1; hi = v; lo = v
            elif way >= 0 and hi - v >= .1 and v < .8: at.append(f); way = -1; lo = v; hi = v
            elif way > 0: lo = hi
            elif way < 0: hi = lo
        flips.append(at)
    worst_rate = worst_area = 0
    for s in range(0, max(n - FPS, 1), 3):
        per = [sum(s <= f < s + FPS for f in at) / 2 for at in flips]
        worst_area = max(worst_area, sum(p > 3 for p in per) / len(per))
        worst_rate = max(worst_rate, sorted(per)[int(len(per) * .75)])  # reached by a quarter of the view
    print(f"{path[-6:-4]}  Blitze/s auf 1/4 des Bildes: {worst_rate:4.1f}   Fläche über 3/s: {worst_area:4.0%}   {'ÜBER GRENZE' if worst_area >= .25 else 'ok'}")

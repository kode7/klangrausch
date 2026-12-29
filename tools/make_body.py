#!/usr/bin/env python3
"""Models hand and arm of the listener and writes them as raw numbers; tools/make_body.sh turns them
into app/meshes/*.res. A right hand, seen from its wrist as in figure.gd: -z along the fingers, y
towards the thumb, x out of the palm. The arm lies the same way, its shoulder at 0. The left ones
are their mirror images.

The skin is where a distance field is zero: rounded cones around the bones, melted into each other,
with the balls of the hand, finger pads, webs and knuckles on top. Needs numpy.
"""
import sys
import numpy as np

np.seterr(all="ignore")  # numpy 2.0 on a Mac warns about every product of matrices

# Joints as the headset names them: 0 palm, 1 wrist, 2-5 thumb, then five each for index to little finger.
J = np.zeros((26, 3))
J[0] = (0, 0, -0.05)
J[2:6] = [(0.010, 0.024, -0.026), (0.021, 0.046, -0.058), (0.027, 0.062, -0.086), (0.031, 0.074, -0.110)]
FAN = np.radians([9.0, 2.0, -5.5, -14.0])
for f in range(4):
    y = (0.030, 0.008, -0.013, -0.032)[f]
    long = (0.90, 1.0, 0.93, 0.74)[f]
    at = np.array([(-0.001, -0.003, -0.002, 0.002)[f], y, -0.088 + abs(f - 1.0) * 0.004])
    first = 6 + f * 5
    J[first] = (0, y * 0.6, -0.025)
    J[first + 1] = at
    bend = 0.10
    for n in range(3):
        way = np.array([np.sin(bend), np.cos(bend) * np.sin(FAN[f]), -np.cos(bend) * np.cos(FAN[f])])
        at = at + way * (0.043, 0.027, 0.021)[n] * long
        J[first + 2 + n] = at
        bend += 0.09
THICK = np.array([1.0, 1.03, 0.96, 0.83])
CHAINS = [[2, 3, 4, 5]] + [[6 + f * 5 + n for n in range(5)] for f in range(4)]
PALM = np.array([1.0, 0, 0])


def smin(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0.0) / k
    return np.minimum(a, b) - h * h * k * 0.25


def cone(p, a, b, ra, rb, flat=1.0, side=PALM):
    """Round cone from a to b; flat < 1 makes it thinner along `side`."""
    if flat != 1.0:
        s = side / np.linalg.norm(side)
        scale = lambda v: v + np.outer(v @ s, s) * (1.0 / flat - 1.0) if v.ndim > 1 else v + (v @ s) * s * (1.0 / flat - 1.0)
        p, a, b = scale(p), scale(a), scale(b)
    ab = b - a
    t = np.clip(((p - a) @ ab) / (ab @ ab), 0, 1)
    d = np.linalg.norm(p - a - t[:, None] * ab, axis=1) - (ra + (rb - ra) * t)
    return d * min(flat, 1.0) if flat != 1.0 else d


def ball(p, c, r, axes=None):
    """Ellipsoid, near enough to a distance."""
    q = p - np.asarray(c)
    if axes is not None:
        q = q @ np.asarray(axes).T
    r = np.asarray(r)
    k0 = np.linalg.norm(q / r, axis=1)
    k1 = np.linalg.norm(q / (r * r), axis=1)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-9)


def unit(v):
    return v / np.linalg.norm(v)


def frame(a, b):
    """Axes of a phalanx: along it, out of its palm side, across."""
    w = unit(b - a)
    x = unit(PALM - w * (PALM @ w))
    return w, x, np.cross(w, x)


def finger(p, f):
    c = [J[n] for n in CHAINS[f + 1]]
    t = THICK[f]
    d = cone(p, c[1], c[2], 0.0105 * t, 0.0095 * t)
    d = smin(d, cone(p, c[2], c[3], 0.0093 * t, 0.0084 * t), 0.005)
    end = c[4] - unit(c[4] - c[3]) * 0.0060 * t
    d = smin(d, cone(p, c[3], end, 0.0084 * t, 0.0069 * t, 0.90), 0.005)
    # Soft pads on the inner side, thinner where it bends.
    for n, (r, l) in enumerate([(0.0085, 0.0180), (0.0077, 0.0115), (0.0073, 0.0100)]):
        w, x, y = frame(c[n + 1], c[n + 2])
        m = c[n + 1] + (c[n + 2] - c[n + 1]) * (0.50, 0.50, 0.56)[n] + x * 0.0027 * t
        d = smin(d, ball(p, m, np.array([l, r * 0.86, r]) * t, [w, x, y]), 0.006)
    # The knuckles stand out on the back, a little.
    w, x, y = frame(c[1], c[3])
    d = smin(d, ball(p, c[2] - x * 0.0021 * t, np.array([0.0092, 0.0073, 0.0080]) * t, [w, x, y]), 0.007)
    return d


def thumb(p):
    c = [J[n] for n in CHAINS[0]]
    side = unit(np.array([0.45, 0.9, 0.1]))  # it looks across the palm
    d = cone(p, c[0], c[1], 0.0135, 0.0112)
    d = smin(d, cone(p, c[1], c[2], 0.0108, 0.0098), 0.004)
    w = unit(c[3] - c[2])
    out = unit(np.cross(w, np.cross(side, w)))
    d = smin(d, cone(p, c[2], c[3] - w * 0.0068, 0.0098, 0.0077, 0.80, out), 0.004)
    d = smin(d, ball(p, c[2] + (c[3] - c[2]) * 0.52 + THUMB_IN * 0.0032, [0.0125, 0.0070, 0.0094], [w, THUMB_IN, np.cross(w, THUMB_IN)]), 0.004)
    d = smin(d, ball(p, c[2] - THUMB_IN * 0.0032, [0.0080, 0.0075, 0.0092], [w, THUMB_IN, np.cross(w, THUMB_IN)]), 0.005)
    return d


_w = unit(J[5] - J[4])
THUMB_IN = unit(np.array([0.80, -0.60, 0.0]) - _w * (np.array([0.80, -0.60, 0.0]) @ _w))  # the side of its pad


def palm(p):
    d = np.full(len(p), 9.0)
    for f in range(4):
        a, b = J[6 + f * 5], J[7 + f * 5]
        t = THICK[f]
        d = smin(d, cone(p, a, b, 0.0145, 0.0116 * t), 0.010 if f else 1e-6)
    # Knuckles, and the sinews that lead to them.
    for f in range(4):
        b = J[7 + f * 5]
        d = smin(d, ball(p, b + np.array([-0.0046, 0, 0.0015]), np.array([0.0082, 0.0086, 0.0110]) * THICK[f]), 0.009)
        d = smin(d, cone(p, np.array([-0.0105, J[6 + f * 5][1] * 0.75, -0.030]), b + np.array([-0.0080, 0, 0.004]), 0.0030, 0.0026), 0.011)
    d = smin(d, ball(p, [0.0125, 0.0235, -0.040], [0.0145, 0.0165, 0.0290], TILT), 0.012)  # ball of the thumb
    d = smin(d, ball(p, [0.0100, -0.0215, -0.040], [0.0125, 0.0140, 0.0310]), 0.012)  # and across from it
    d = smin(d, ball(p, [0.0085, -0.002, -0.080], [0.0090, 0.0330, 0.0110]), 0.010)  # below the fingers
    # Skin between the fingers, and from the thumb to the index finger.
    for f in range(3):
        m = (J[7 + f * 5] + J[12 + f * 5]) * 0.5 + np.array([0.002, 0, -0.0085])
        d = smin(d, ball(p, m, [0.0062, 0.0105, 0.0090]), 0.006)
    d = smin(d, cone(p, J[3] * 0.72 + J[7] * 0.28 + np.array([-0.002, -0.004, 0.012]), J[7] + np.array([0.002, 0.004, 0.012]), 0.0070, 0.0062), 0.016)
    # The wrist: broad and flat, and on into the arm.
    d = smin(d, cone(p, np.array([0, 0.0, -0.016]), np.array([0, 0.0, 0.070]), 0.0262, 0.0275, 0.66), 0.018)
    return smin(d, ball(p, [-0.0115, -0.0165, 0.010], [0.0066, 0.0066, 0.0090]), 0.010)  # the little bone on the outside


_a = np.radians(-24)
TILT = np.array([[1, 0, 0], [0, np.cos(_a), -np.sin(_a)], [0, np.sin(_a), np.cos(_a)]])


def skin(p):
    d = palm(p)
    for f in range(4):
        d = smin(d, finger(p, f), 0.0055)
    d = smin(d, thumb(p), 0.011)
    # The lines of the palm: shallow, just enough to catch light.
    for a, m, b in [((0.020, 0.030, -0.066), (0.022, 0.004, -0.060), (0.020, -0.018, -0.040)), ((0.020, 0.022, -0.074), (0.022, -0.006, -0.071), (0.020, -0.034, -0.064)),
                    ((0.022, 0.026, -0.064), (0.026, 0.008, -0.042), (0.024, 0.006, -0.014))]:
        a, m, b = map(np.array, (a, m, b))
        near = np.full(len(p), 9.0)
        last = a
        for t in np.linspace(0, 1, 7)[1:]:
            q = a * (1 - t) ** 2 + 2 * m * t * (1 - t) + b * t * t
            now = np.stack([p[:, 1], p[:, 2]], 1)
            u, v = last[1:], q[1:]
            s = np.clip(((now - u) @ (v - u)) / ((v - u) @ (v - u)), 0, 1)
            near = np.minimum(near, np.linalg.norm(now - u - s[:, None] * (v - u), axis=1))
            last = q
        d += 0.0011 * np.exp(-(near / 0.0017) ** 2) * np.clip(p[:, 0] / 0.008, 0, 1)
    return d


def surface(skin, lo, hi, STEP):
    """Surface nets: a point in every cell the skin passes through, then pulled onto the skin. STEP is
    how many metres lie between two points of the grid."""
    lo, hi = np.array(lo), np.array(hi)
    n = np.ceil((hi - lo) / STEP).astype(int)
    axes = [lo[i] + STEP * np.arange(n[i]) for i in range(3)]
    grid = np.stack(np.meshgrid(*axes, indexing="ij"), -1).reshape(-1, 3)
    d = np.concatenate([skin(part) for part in np.array_split(grid, 40)]).reshape(n)
    inside = d < 0
    corners = np.stack([inside[i:n[0] - 1 + i, j:n[1] - 1 + j, k:n[2] - 1 + k] for i in (0, 1) for j in (0, 1) for k in (0, 1)])
    cell = corners.any(0) & ~corners.all(0)
    index = np.full(cell.shape, -1)
    index[cell] = np.arange(cell.sum())
    points = lo + (np.argwhere(cell) + 0.5) * STEP
    faces = []
    for axis in range(3):
        u, v = (axis + 1) % 3, (axis + 2) % 3
        a = np.take(inside, range(0, n[axis] - 1), axis)
        b = np.take(inside, range(1, n[axis]), axis)
        for flip, cross in ((False, a & ~b), (True, ~a & b)):
            at = np.argwhere(cross)
            at = at[(at[:, u] > 0) & (at[:, v] > 0) & (at[:, u] < n[u] - 1) & (at[:, v] < n[v] - 1)]
            quad = []
            for du, dv in ((1, 1), (0, 1), (0, 0), (1, 0)):
                c = at.copy()
                c[:, u] -= du
                c[:, v] -= dv
                quad.append(index[tuple(c.T)])
            q = np.stack(quad, 1)
            q = q[(q >= 0).all(1)]
            if not flip:  # clockwise seen from outside, as Godot wants it
                q = q[:, ::-1]
            faces += [q[:, [0, 1, 2]], q[:, [0, 2, 3]]]
    faces = np.concatenate(faces)
    # Even out the cells, then back onto the skin.
    for turn in range(6):
        total, count = np.zeros_like(points), np.zeros(len(points))
        for i, j in ((0, 1), (1, 2), (2, 0)):
            np.add.at(total, faces[:, i], points[faces[:, j]])
            np.add.at(count, faces[:, i], 1)
        points = points * 0.5 + 0.5 * total / np.maximum(count, 1)[:, None]
        for again in range(2):
            g = slope(skin, points)
            points -= g * (skin(points) / np.maximum((g * g).sum(1), 0.05))[:, None]
    g = slope(skin, points)
    return points, g / np.linalg.norm(g, axis=1)[:, None], faces


def slope(skin, p, e=0.0005):
    return np.stack([skin(p + np.eye(3)[i] * e) - skin(p - np.eye(3)[i] * e) for i in range(3)], 1) / (2 * e)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def weights(p):
    """Bones: 0 wrist, 1-3 thumb, then four for each finger from the middle of the hand to its tip."""
    w = np.zeros((len(p), 20))
    near = []
    for chain in CHAINS:
        c = J[chain]
        d = np.full(len(p), 9.0)
        for a, b in zip(c[:-1], c[1:]):
            t = np.clip(((p - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
            d = np.minimum(d, np.linalg.norm(p - a - t[:, None] * (b - a), axis=1))
        near.append(d)
    near = np.stack(near, 1)
    beyond = smooth(-0.078, -0.100, p[:, 2])  # out there each finger is on its own
    share = np.exp(-(near - near.min(1, keepdims=True)) / (0.0065 * (1 - beyond) + 0.0016 * beyond)[:, None])
    share /= share.sum(1, keepdims=True)
    first = 1
    for i, chain in enumerate(CHAINS):
        c = J[chain]
        ways = [unit(b - a) for a, b in zip(c[:-1], c[1:])]
        rest = np.ones(len(p))
        for n in range(len(ways)):
            r = (0.012, 0.0095, 0.0085)[min(n, 2)] if i else 0.012
            if n + 1 < len(ways):
                on = smooth(-r, r, (p - c[n + 1]) @ unit(ways[n] + ways[n + 1]))
            else:
                on = np.zeros(len(p))
            w[:, first + n] = share[:, i] * rest * (1 - on)
            rest = rest * on
        first += len(ways)
    arm = smooth(-0.034, -0.006, p[:, 2])
    w *= (1 - arm)[:, None]
    w[:, 0] = arm
    order = np.argsort(-w, 1)[:, :4]
    top = np.take_along_axis(w, order, 1)
    return order, top / top.sum(1, keepdims=True)


def nails(p, bones, share):
    """Where a point lies on the nail of its finger: how far round from the middle, how far along. The
    nail is where both are small."""
    first = np.array([0, 1, 1, 1] + [2] * 4 + [3] * 4 + [4] * 4 + [5] * 4)[bones[:, 0]] - 1
    first[first < 0] = 2  # the wrist: far from every nail
    uv = np.full((len(p), 2), 9.0)
    for i, chain in enumerate(CHAINS):
        a, b = J[chain[-2]], J[chain[-1]]
        t = 1.12 if i == 0 else THICK[i - 1]
        w = unit(b - a)
        x = THUMB_IN if i == 0 else frame(a, b)[1]
        x = unit(x - w * (x @ w))
        y = np.cross(w, x)
        q = p - (b - w * 0.0072 * t)
        mine = first == i
        round_it = np.abs(np.arctan2(q @ y, -(q @ x))) / 0.98
        uv[mine] = np.stack([round_it, (q @ w) / (0.0068 * t)], 1)[mine]
    return uv


UPPER, FORE = 0.285, 0.255  # shoulder to elbow to wrist


def arm(p):
    """Thumb up, so the elbow bends towards y."""
    at = lambda z, y=0.0, x=0.0: np.array([x, y, -z])
    e, w = UPPER, UPPER + FORE
    d = cone(p, at(0.0), at(e), 0.041, 0.033)
    d = smin(d, ball(p, at(0.035, 0.002, -0.012), [0.040, 0.046, 0.075]), 0.030)  # shoulder, more on the outside
    d = smin(d, ball(p, at(0.160, 0.013), [0.0345, 0.0350, 0.0900]), 0.030)  # biceps
    d = smin(d, ball(p, at(0.140, -0.014, -0.004), [0.0360, 0.0320, 0.1000]), 0.030)  # triceps
    d = smin(d, cone(p, at(e), at(w - 0.05), 0.0325, 0.0235, 0.90), 0.022)
    d = smin(d, ball(p, at(e + 0.004, -0.0215), [0.0120, 0.0130, 0.0190]), 0.020)  # the tip of the elbow
    d = smin(d, ball(p, at(e + 0.060, 0.012, -0.011), [0.0270, 0.0290, 0.0800]), 0.026)  # the thick of the forearm
    d = smin(d, ball(p, at(e + 0.070, -0.008, 0.011), [0.0260, 0.0290, 0.0850]), 0.026)
    # Broad and flat like the wrist of the hand, and into it.
    return smin(d, cone(p, at(w - 0.075), at(w + 0.004), 0.0262, 0.0258, 0.68), 0.045)


def arm_weights(p):
    """Bones: 0 upper arm, then the forearm three times: as the elbow turns it, halfway, as the wrist does."""
    z = -p[:, 2]
    bent = smooth(-0.036, 0.036, z - UPPER)
    turned = np.clip((z - UPPER - 0.020) / (FORE - 0.035), 0, 1) * 2.0
    w = np.stack([1 - bent, bent * np.clip(1 - turned, 0, 1), bent * (1 - np.abs(turned - 1)), bent * np.clip(turned - 1, 0, 1)], 1)
    return np.tile(np.arange(4), (len(p), 1)), w / w.sum(1, keepdims=True)


def write(name, points, normals, uv, bones, share, faces, joints):
    with open(f"{sys.argv[1]}/{name}.bin", "wb") as out:
        np.array([len(points), len(faces), len(joints)], "<i4").tofile(out)
        for part, kind in ((points, "<f4"), (normals, "<f4"), (uv, "<f4"), (bones, "<f4"), (share, "<f4"), (faces, "<i4"), (joints, "<f4")):
            np.asarray(part).astype(kind).tofile(out)
    print(f"{name}: {len(points)} Punkte, {len(faces)} Dreiecke")


points, normals, faces = surface(skin, [-0.032, -0.062, -0.208], [0.052, 0.092, 0.060], 0.0016)
bones, share = weights(points)
write("hand", points, normals, nails(points, bones, share), bones, share, faces, J)
points, normals, faces = surface(arm, [-0.070, -0.070, -UPPER - FORE - 0.050], [0.070, 0.070, 0.100], 0.0036)
bones, share = arm_weights(points)
write("arm", points, normals, np.full((len(points), 2), 9.0), bones, share, faces, np.array([(0, 0, 0), (0, 0, -UPPER), (0, 0, -UPPER - FORE)]))

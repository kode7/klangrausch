class_name Score
extends RefCounted
## Writes the music down while it still waits to be played: when a drum is struck, when a
## pad sets in, when everything breaks loose, and how wide and bright it sounds. The visuals
## then know what is coming instead of trailing behind.
## The arithmetic runs on a worker thread, a second of music costs about a twentieth of one.

const HOPS := 100.0  # values per second
const BACK := 12.0  # seconds that are kept of what has been heard
const NEED := 12  # hops after a stroke that are needed at least to judge it
const LEFT := 200  # hops around it that it is compared with
const BLOCK := 10  # hops for one value of width and brightness
const FLOOR := -80.0  # decibels
enum { KICK, SNARE, HAT, PAD, DROP, THUMP }
# For each drum: its band; how much a jump in which band counts; decibels it takes; what share of the
# strongest around here; how near the loudest its sound has to stay, and over which hops; hops till the next.
const KINDS: Array[Dictionary] = [
	{"what": KICK, "band": 0, "mix": [1.0, 1.0, 1.0, 0.5], "least": 5.0, "share": 0.7, "near": 8.0, "over": Vector2i(1, 5), "gap": 14},
	{"what": SNARE, "band": 2, "mix": [0.0, 0.5, 1.0, 0.7], "least": 6.0, "share": 0.7, "near": 6.0, "over": Vector2i(2, 7), "gap": 14},
	{"what": HAT, "band": 3, "mix": [0.0, 0.0, 0.0, 1.0], "least": 5.0, "share": 0.5, "near": 24.0, "over": Vector2i(0, 3), "gap": 7},
	# A snare makes the bass drum below it jump twice as high, the others then look small. Whatever
	# thumps in the lows alone is written down too, but only counts on the beat (audio.gd).
	{"what": THUMP, "band": 0, "mix": [1.0, 0.3, 0.0, 0.0], "least": 5.0, "share": 0.5, "near": 10.0, "over": Vector2i(1, 5), "gap": 14},
]

var threaded := true
var start := 0.0  # where in the track the first sample came from
var until := 0.0  # up to here it is written down
var events: Array[Vector3] = []  # time, what, strength 0..1; in order
var low := PackedFloat32Array()  # power of the lowest octaves for each hop, for the beat clock
var snap := PackedFloat32Array()  # the same where snares are
var deep := PackedFloat32Array()  # the same below some 60 Hz
var tones := PackedVector4Array()  # decibels of bass, body, snap and air for each hop, for whoever draws the track
var first := 0  # the hop that low[0], snap[0], deep[0] and tones[0] are
var moods := PackedVector3Array()  # for each block: width 0..1, brightness 0..1, loudness in decibels
var first_mood := 0

var _waiting: Array[PackedVector2Array] = []
var _task := -1
var _out := {}
var _run := 0  # a new track makes what is still being worked on worthless

# --- Only the worker touches these
var _f := PackedFloat32Array()  # state of the filters
var _sums := PackedFloat64Array()
var _n := 0
var _bands: Array[PackedFloat32Array] = []  # low, body, snap, air, side: decibels for each hop
var _base := 0  # the hop their first value belongs to
var _judged := 0
var _judged_far := 0
var _blocks := 0
var _last := PackedInt32Array()
var _starts := 0.0


## Another track, or another place in it.
func begin(at := 0.0) -> void:
	finish()
	_run += 1
	_waiting.clear()
	start = at
	until = at
	events.clear()
	low.clear()
	snap.clear()
	deep.clear()
	tones.clear()
	moods.clear()
	first = 0
	first_mood = 0
	_f = PackedFloat32Array()
	_f.resize(17)
	_sums = PackedFloat64Array()
	_sums.resize(6)
	_n = 0
	_bands = []
	for b in 5:
		_bands.append(PackedFloat32Array())
	_base = 0
	_judged = 0
	_judged_far = 0
	_blocks = 0
	_last.resize(THUMP + 1)
	_last.fill(-1000)


func feed(frames: PackedVector2Array) -> void:
	if not frames.is_empty():
		_waiting.append(frames)


## Call once a frame. `now` is the place that is being heard, `far` how many seconds lie waiting
## behind it: the more there are, the longer a stroke is compared with what follows.
func work(now: float, rate: float, far: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		finish()
	if _task >= 0 or _waiting.is_empty():
		return
	var part: Array[PackedVector2Array] = []
	var size := 0
	while not _waiting.is_empty() and size < rate:  # a second at a time, so that the first beats are not kept waiting
		size += _waiting[0].size()
		part.append(_waiting.pop_front())
	var wait := int(clampf(far * 0.3, 0.12, 2.0) * HOPS)
	# Whether the bass stays shows only later. Eight seconds of notice are worth more than that.
	var late := maxi(wait, int(minf(far - 8.0, 6.0) * HOPS))
	var job := _listen.bind(part, rate, wait, late)
	if threaded:
		_task = WorkerThreadPool.add_task(job, true)  # first in line, since the music does not wait and finish() does
	else:
		job.call()
		_take()
	_forget(now - BACK)


func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_take()


func _take() -> void:
	low.append_array(_out.low)
	snap.append_array(_out.snap)
	deep.append_array(_out.deep)
	tones.append_array(_out.tones)
	moods.append_array(_out.moods)
	events.append_array(_out.events)
	events.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)
	until = start + (first + low.size()) / HOPS


func _forget(before: float) -> void:
	var hops := int((before - start) * HOPS) - first
	if hops > 400:
		low = low.slice(hops)
		snap = snap.slice(hops)
		deep = deep.slice(hops)
		tones = tones.slice(hops)
		first += hops
	var blocks := int((before - start) * HOPS / BLOCK) - first_mood
	if blocks > 40:
		moods = moods.slice(blocks)
		first_mood += blocks
	while not events.is_empty() and events[0].x < before:
		events.pop_front()


## What is struck from `from` up to `to`, the latter not included.
func struck(from: float, to: float) -> Array[Vector3]:
	return events.filter(func(e: Vector3) -> bool: return e.x >= from and e.x < to)


## Seconds until the next one of a kind, INF if none is in sight.
func coming(what: int, now: float) -> float:
	for e in events:
		if e.x >= now and int(e.y) == what:
			return e.x - now
	return INF


## Whether anything deep is heard between two places. Drums and basses are, voices mostly are not.
func is_deep(from: float, to: float) -> bool:
	var a := clampi(int((from - start) * HOPS) - first, 0, low.size())
	var b := clampi(int((to - start) * HOPS) - first, a, low.size())
	var bottom := 0.0
	var bass := 0.0
	for i in range(a, b):
		bottom = maxf(bottom, deep[i])
		bass = maxf(bass, low[i])
	return bottom > 1e-4 or bottom >= bass * 0.0126  # -40 dB, or 19 less than the bass in a quiet track


## Mean width, brightness and loudness between two places. Loudness is FLOOR if nothing is known.
func mood(from: float, to: float) -> Vector3:
	var a := clampi(int((from - start) * HOPS / BLOCK) - first_mood, 0, moods.size())
	var b := clampi(int((to - start) * HOPS / BLOCK) - first_mood, a, moods.size())
	var sum := Vector3.ZERO
	var weight := 0.0
	for i in range(a, b):  # what is hardly heard hardly counts
		var w := clampf((moods[i].z + 55.0) / 30.0, 0.02, 1.0)
		sum += moods[i] * w
		weight += w
	return sum / weight if weight > 0.0 else Vector3(0, 0, FLOOR)


# --- On the worker

func _listen(part: Array[PackedVector2Array], rate: float, wait: int, late: int) -> void:
	# Chains of simple filters: each link that takes the lows or the highs away makes it steeper.
	var k := func(hz: float) -> float: return 1.0 - exp(-TAU * hz / rate)
	var k_low: float = k.call(130.0)
	var k_deep: float = k.call(60.0 * 8.0)  # only every eighth sample goes there
	var k_body: float = k.call(200.0)
	var k_top: float = k.call(1300.0)
	var k_snap: float = k.call(1500.0)
	var k_air: float = k.call(6500.0)
	var a1 := _f[0]
	var a2 := _f[1]
	var b1 := _f[2]
	var b2 := _f[3]
	var b3 := _f[4]
	var b4 := _f[5]
	var c1 := _f[6]
	var c2 := _f[7]
	var c3 := _f[8]
	var c4 := _f[9]
	var d1 := _f[10]
	var d2 := _f[11]
	var d3 := _f[12]
	var g1 := _f[13]
	var g2 := _f[14]
	var g3 := _f[15]
	var g4 := _f[16]
	var e0 := _sums[0]
	var e1 := _sums[1]
	var e2 := _sums[2]
	var e3 := _sums[3]
	var e4 := _sums[4]
	var e5 := _sums[5]
	var n := _n
	var hop := int(rate / HOPS)
	var lows := PackedFloat32Array()
	var snaps := PackedFloat32Array()
	var deeps := PackedFloat32Array()
	var tone := PackedVector4Array()
	for frames in part:
		for v in frames:
			var m := (v.x + v.y) * 0.5
			var s := v.x - m
			a1 += (m - a1) * k_low
			a2 += (a1 - a2) * k_low
			b1 += (m - b1) * k_body
			var x := m - b1
			b2 += (x - b2) * k_body
			x -= b2
			b3 += (x - b3) * k_top
			b4 += (b3 - b4) * k_top
			c1 += (m - c1) * k_snap
			x = m - c1
			c2 += (x - c2) * k_snap
			x -= c2
			c3 += (x - c3) * k_snap
			x -= c3
			c4 += (x - c4) * k_air
			d1 += (x - d1) * k_air
			x -= d1
			d2 += (x - d2) * k_air
			x -= d2
			d3 += (x - d3) * k_air
			x -= d3
			e0 += a2 * a2
			e1 += b4 * b4
			e2 += c4 * c4
			e3 += x * x
			e4 += s * s
			if n & 7 == 0:
				g1 += (a2 - g1) * k_deep
				g2 += (g1 - g2) * k_deep
				g3 += (g2 - g3) * k_deep
				g4 += (g3 - g4) * k_deep
				e5 += g4 * g4
			n += 1
			if n == hop:
				lows.append(e0 / hop if is_finite(e0) else 0.0)
				snaps.append(e2 / hop if is_finite(e2) else 0.0)
				deeps.append(e5 * 8.0 / hop if is_finite(e5) else 0.0)
				_bands[0].append(_db(e0 / hop))
				_bands[1].append(_db(e1 / hop))
				_bands[2].append(_db(e2 / hop))
				_bands[3].append(_db(e3 / hop))
				_bands[4].append(_db(e4 / hop))
				tone.append(Vector4(_bands[0][-1], _bands[1][-1], _bands[2][-1], _bands[3][-1]))
				e0 = 0.0
				e1 = 0.0
				e2 = 0.0
				e3 = 0.0
				e4 = 0.0
				e5 = 0.0
				n = 0
	_f = PackedFloat32Array([a1, a2, b1, b2, b3, b4, c1, c2, c3, c4, d1, d2, d3, g1, g2, g3, g4])
	for v in _f:
		if not is_finite(v):  # a broken sample must not stay in the filters
			_f.fill(0.0)
			break
	_sums = PackedFloat64Array([e0, e1, e2, e3, e4, e5])
	_n = n
	_out = {"low": lows, "snap": snaps, "deep": deeps, "tones": tone}
	_judge(wait, late)


func _judge(wait: int, late: int) -> void:
	var found: Array[Vector3] = []
	var edge := _base + _bands[0].size()
	_strokes(_judged, edge - wait, found)
	_judged = maxi(_judged, edge - wait)
	if wait >= 50:  # with less in sight, nobody can tell a turn from a pause
		_turns(_judged_far, edge - late, late, found)
	_judged_far = maxi(_judged_far, edge - late)
	_out.moods = _measure(edge)
	_out.events = found
	var old := _judged_far - 800 - _base
	if old > 400:
		for b in 5:
			_bands[b] = _bands[b].slice(old)
		_base += old


static func _db(power: float) -> float:
	return maxf(10.0 * log(power + 1e-9) / log(10.0), FLOOR) if is_finite(power) else FLOOR


## How many decibels a band jumps up at this hop.
static func _jump(p: PackedFloat32Array, i: int) -> float:
	return maxf((p[i] + p[i + 1]) * 0.5 - (p[i - 2] + p[i - 3] + p[i - 4]) / 3.0, 0.0)


## Drums. A stroke is a jump, mostly in its own band, that belongs to the strongest of its kind
## around here: that tells a bass drum from the bass between two of them. And its sound stays for
## a moment, about as loud as the others: that tells a snare from the click of a bass drum.
func _strokes(from: int, to: int, found: Array[Vector3]) -> void:
	for kind in KINDS:
		var what: int = kind.what
		var p := _bands[kind.band]
		var a := maxi(from - _base - LEFT, 4)
		var b := mini(to - _base + LEFT, p.size() - NEED + 2)
		if b <= a:
			continue
		var jumps := PackedFloat32Array()
		var held := PackedFloat32Array()
		jumps.resize(p.size())
		held.resize(p.size())
		for i in range(a, b):
			var j := 0.0
			for part in 4:
				if kind.mix[part] > 0.0:
					j += minf(_jump(_bands[part], i), 14.0) * kind.mix[part]
			jumps[i] = j
			held[i] = _mean(p, i + kind.over.x, i + kind.over.y)
		for i in range(maxi(from - _base, a), mini(to - _base, b)):
			var j := jumps[i]
			if j < kind.least or i + _base - _last[what] < kind.gap:
				continue
			var top := true
			for near in range(maxi(i - 4, a), mini(i + 5, b)):
				top = top and (jumps[near] < j or near >= i and jumps[near] == j)
			if not top:
				continue
			var most := FLOOR
			var peaks := PackedFloat32Array()
			for at in range(maxi(i - LEFT, a + 1), mini(i + LEFT, b - 1)):
				most = maxf(most, held[at])
				if jumps[at] > jumps[at - 1] and jumps[at] >= jumps[at + 1]:
					peaks.append(jumps[at])
			peaks.sort()
			var usual := peaks[maxi(peaks.size() - 4, 0)] if not peaks.is_empty() else j
			if j < usual * kind.share or held[i] < most - kind.near or most < -58.0:
				continue
			_last[what] = i + _base
			found.append(Vector3(start + (i + _base) / HOPS + 0.003, what, clampf(remap(j / maxf(usual, 1.0), kind.share, 1.0, 0.35, 1.0), 0.35, 1.0)))


## What changes for longer: a pad sets in, or the bass comes back after a break.
func _turns(from: int, to: int, late: int, found: Array[Vector3]) -> void:
	var a := maxi(from - _base, 0)
	var wait := mini(late, 200)
	for i in range(a - a % 5, to - _base, 5):
		if i < 200 or i + _base < from:
			continue
		var at := i + _base
		if at - _last[DROP] > (600 if late > 400 else 700):
			var before := _level(_bands[0], i - 400, i - 20)
			var after := _level(_bands[0], i, i + wait)
			if after - before > 9.0 and after > -30.0 and _bands[0][i + 1] > _bands[0][i - 6] + 6.0:
				var spot := _onset(i - 50, i + wait)
				# So close to the edge it is a guess. There will be another look from nearer by.
				if spot >= 0 and spot <= i + maxi(wait - 50, 20) and _stays(spot, mini(i + late, spot + 400), before, after):
					_last[DROP] = spot + _base
					after = _level(_bands[0], spot, spot + wait)
					found.append(Vector3(start + (spot + _base) / HOPS, DROP, clampf((after - before - 6.0) / 14.0, 0.2, 1.0)))
		if at - _last[PAD] > 300:
			var before := _quiet(_bands[1], i - 150, i - 10)
			var after := _quiet(_bands[1], i + 10, i + mini(wait, 150))
			if after - before > 7.0 and after > -42.0:
				var place := i
				for near in range(i, i + mini(wait, 100), 5):  # it was noticed at the first sign
					if _mean(_bands[1], near, near + 20) - _mean(_bands[1], near - 20, near) > _mean(_bands[1], place, place + 20) - _mean(_bands[1], place - 20, place):
						place = near
				_last[PAD] = place + _base
				found.append(Vector3(start + (place + _base) / HOPS, PAD, clampf((after - before - 4.0) / 14.0, 0.2, 1.0)))


## Where between two hops the bass sets in: the steepest step up to its full strength, -1 if it
## only swells. A small sound shortly before it is enough to notice that something is coming.
func _onset(from: int, to: int) -> int:
	from = maxi(from, 50)
	var end := mini(to + 50, _bands[0].size())
	var sum := PackedFloat64Array([0.0])  # of the power so far, which makes every mean cheap
	for i in range(from - 50, end):
		sum.append(sum[-1] + pow(10.0, _bands[0][i] * 0.1))
	var level := func(a: int, b: int) -> float:
		return _db((sum[mini(b, end) - from + 50] - sum[a - from + 50]) / (mini(b, end) - a))
	var after := PackedFloat32Array()
	var full := FLOOR
	for i in range(from, to):
		after.append(level.call(i, i + 50))
		full = maxf(full, after[-1])
	var spot := from
	var top := 0.0
	for i in range(from, to):
		var up: float = after[i - from] - level.call(i - 50, i)
		if up > top and after[i - from] > full - 6.0:
			top = up
			spot = i
	if top < 4.0:
		return -1
	var loud := after[spot - from] - 3.0
	while spot < to - 1 and level.call(spot, spot + 8) < loud:  # half a second is coarse, it may begin within
		spot += 1
	return spot


## A single stroke in a break is no drop. `to` is as far as anybody can tell.
func _stays(spot: int, to: int, before: float, after: float) -> bool:
	if to - spot < 200:
		return true
	var later := _level(_bands[0], (spot + to) / 2, to)
	return later > before + 6.0 and later > after - 8.0


static func _mean(p: PackedFloat32Array, a: int, b: int) -> float:
	var sum := 0.0
	a = maxi(a, 0)
	b = mini(b, p.size())
	for i in range(a, b):
		sum += p[i]
	return sum / maxi(b - a, 1)


static func _level(p: PackedFloat32Array, a: int, b: int) -> float:
	var sum := 0.0
	a = maxi(a, 0)
	b = mini(b, p.size())
	for i in range(a, b):
		sum += pow(10.0, p[i] * 0.1)
	return _db(sum / maxi(b - a, 1))


## What is left between the strokes.
static func _quiet(p: PackedFloat32Array, a: int, b: int) -> float:
	var part := p.slice(maxi(a, 0), mini(b, p.size()))
	part.sort()
	return part[part.size() / 4] if not part.is_empty() else FLOOR


## Wide is what differs between the ears, and what goes on sounding between the strokes. Bright is
## a large share of high notes. Both 0..1, set so that 0.5 is the middle of 29 tracks from ten genres.
func _measure(edge: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	while (_blocks + 1) * BLOCK <= edge:
		var to := (_blocks + 1) * BLOCK - _base
		var from := maxi(to - 100, 0)
		var p := PackedFloat32Array([0, 0, 0, 0, 0])
		for b in 5:
			var band := _bands[b]
			for i in range(from, to):
				p[b] += pow(10.0, band[i] * 0.1) / (to - from)
		var apart := _db(p[4] / (p[1] + p[2] + p[3] + 1e-9))
		var held := _quiet(_bands[1], from, to) - _db(p[1])
		var high := _db((p[2] + 2.5 * p[3]) / (p[0] * 0.5 + p[1] + 1e-9))
		out.append(Vector3(0.55 * clampf(remap(apart, -9.0, 4.0, 0.0, 1.0), 0.0, 1.0)
			+ 0.45 * clampf(remap(held, -9.0, -1.0, 0.0, 1.0), 0.0, 1.0),
			clampf(remap(high, -24.0, -7.0, 0.0, 1.0), 0.0, 1.0), _db(p[0] + p[1] + p[2] + p[3])))
		_blocks += 1
	return out

extends Visual
## A hall of basalt, as the sea has cut them on Staffa and in Iceland: thousands of columns with
## five to seven sides, grown when lava cooled. Around the listener they are the pipes of an organ,
## each one stands as high as its tone is loud. The bass drum sends rings through the stone, and
## down in the cracks it still glows.
## Before a drop every column sinks until the floor is flat, and the roof comes lower. When it
## falls they shoot up from the middle outwards, and the roof opens to the sky.
## Arms are the conductor's: the side on which one is raised grows. A pinch puts a damper on the
## stone the hand points at, and it sinks into a hollow as if it were silent there. A grip takes a
## whole bunch of columns and pulls it out of the floor, or down from the roof. What hangs or
## stands on the other side makes room.
## In the middle a dozen columns stay level, as large as a dance floor and as high as the real
## one. They answer the feet: under each step the cracks light up, and a ring runs from there
## through the floor and lifts the columns around it. A grip at one's own feet pulls these up as
## well, and one rides along. For the eyes the hall sinks: straight down, slowly, never tilting.

const FLOOR := -1.7  # as in stone.gdshaderinc; the whole hall is moved to where the real floor is
const DANCE := 1.9  # metres around the middle that stay level
const CELLS := 27  # columns from the middle to the edge
const REACH := 0.44  # metres from one to the next, in the middle; farther out they get wider
const WIDER := 1.25
const RINGS := 9  # as in stone.gdshaderinc
const HUSHES := 8
const DRAWN := 4
const HIGHEST := 4.6  # metres one can ride up
const CLIMB := 0.95  # metres per second at most
const SINK := 0.42
const COLOURS: Array[Array] = [  # what glows below, the light from outside, the sky
	[Color(1.00, 0.50, 0.14), Color(0.34, 0.78, 1.00), Color(0.02, 0.07, 0.15)],
	[Color(1.00, 0.24, 0.56), Color(0.36, 0.95, 0.90), Color(0.02, 0.08, 0.11)],
	[Color(0.70, 0.30, 1.00), Color(1.00, 0.72, 0.46), Color(0.10, 0.045, 0.10)],
	[Color(0.26, 1.00, 0.56), Color(0.56, 0.52, 1.00), Color(0.045, 0.035, 0.13)],
]


class Hush:
	var at: Vector2
	var side := 1.0
	var deep := 0.0
	var hand := -1  # that still presses there


class Drawn:
	var at: Vector2  # its column
	var side := 1.0  # -1: it hangs from the roof
	var long := 0.0  # metres pulled out
	var speed := 0.0
	var goal := 0.0
	var gain := 3.0
	var from := Vector3.ZERO  # where the hand was when it took hold
	var hand := -1


class Lift:  # a hand at the dance floor
	var from := 0.0  # how high the hand was
	var at := 0.0  # how high it is, without its trembling
	var began := 0.0  # how far up the floor was


var _lifts := {}  # hand -> Lift
var _ride := 0.0
var _climb := 0.0
var _arm_left := 0.0
var _arm_right := 0.0
var _rings: Array[Vector2] = []  # age, strength
var _hushes: Array[Hush] = []
var _drawn: Array[Drawn] = []
var _hits: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # what each hand points at, see _hit()
var _asked := 0
var _aims: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO]
var _struck := 0.0
var _snared := 0.0
var _pop := Vector2.ZERO  # which ones jump at the snare, and how high
var _hush := 0.0
var _fell := Audio.drop
var _fall := 99.0
var _hard := 0.0
var _open := 0.0
var _rise := 0.0
var _ember := 0.4  # how hot it is below
var _organ := 0.5
var _usual := 0.5
var _part := Audio.part
var _since := 0.0
var _look := 0
var _tints: Array[Color] = []
var _time := 0.0
var _turn := 0.0
var _joy := 0.0
var _throb := 9.0  # seconds since the last beat
var _last_beat := 0


func _init() -> void:
	peaks = true


func ahead() -> Dictionary:
	return {"field": _field(CELLS if rich else 17)}


func build() -> void:
	room = true
	made_of = SOLIDS
	hand_light = 0.3
	roam = 1.6
	_look = int(chance * 7.99) % COLOURS.size()
	_tints.assign(COLOURS[_look])
	_time = chance * 200.0
	var field: ArrayMesh = once("field", _field.bind(CELLS if rich else 17))
	mesh(ball(120.0), "sky", -10)
	mesh(field, "stone")
	mesh(field, "stone").get_surface_override_material(0).set_shader_parameter("side", -1.0)
	mesh(once("embers", ribbons.bind(260 if rich else 90, 1)), "embers", 5)
	mats[0].set_shader_parameter("own", chance)
	link("left.y").span(-0.40, 0.25).curve(1.5).only("left.raised").smooth(0.35).back().to("_arm_left")
	link("right.y").span(-0.40, 0.25).curve(1.5).only("right.raised").smooth(0.35).back().to("_arm_right")


# --- The columns

static func _seed_of(a: int, b: int) -> Vector2:
	var p := Vector2(a + 0.5 * b, b * 0.8660254)
	var h := Vector2(_hash(a, b, 1.0), _hash(a, b, 2.0)) - Vector2(0.5, 0.5)
	return p + h * (0.62 if p.length() > 1.2 else 0.2)


static func _hash(a: int, b: int, c: float) -> float:
	return fposmod(sin(a * 127.1 + b * 311.7 + c * 74.7) * 43758.5453, 1.0)


## From the even grid into the hall: wider and wider towards the walls.
static func _place(p: Vector2) -> Vector2:
	return p * REACH * (1.0 + WIDER * p.length() / CELLS)


## Cracks run halfway between neighbours, which is how cooling rock breaks. For each column its
## top, a worn edge and its sides. A side knows the column on the other side of the crack, so that
## the shader can end it there, whatever the two of them are doing.
static func _field(cells: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var own := PackedVector2Array()
	var other := PackedVector2Array()
	var kind := PackedColorArray()
	var idx := PackedInt32Array()
	var steps: Array[Vector2i] = []
	for a in range(-3, 4):
		for b in range(-3, 4):
			var d := Vector2(a + 0.5 * b, b * 0.8660254).length()
			if d > 0.1 and d < 2.7:
				steps.append(Vector2i(a, b))
	steps.sort_custom(func(s: Vector2i, t: Vector2i) -> bool:
		return Vector2(s.x + 0.5 * s.y, s.y * 0.8660254).length() < Vector2(t.x + 0.5 * t.y, t.y * 0.8660254).length())
	for b in range(-cells * 5 / 4, cells * 5 / 4 + 1):
		for a in range(-cells * 2, cells * 2 + 1):
			if Vector2(a + 0.5 * b, b * 0.8660254).length() > cells:
				continue
			var p := _seed_of(a, b)
			var points := PackedVector2Array([p + Vector2(-2, -2), p + Vector2(2, -2), p + Vector2(2, 2), p + Vector2(-2, 2)])
			var beyond := PackedVector2Array([p, p, p, p])  # for each edge the column on its other side
			for s in steps:
				var q := _seed_of(a + s.x, b + s.y)
				var mid := (p + q) * 0.5
				var way := q - p
				var points2 := PackedVector2Array()
				var beyond2 := PackedVector2Array()
				for k in points.size():
					var from := points[k]
					var to := points[(k + 1) % points.size()]
					var df := (from - mid).dot(way)
					var dt := (to - mid).dot(way)
					if df <= 0.0:
						points2.append(from)
						beyond2.append(beyond[k])
					if (df <= 0.0) != (dt <= 0.0):
						points2.append(from.lerp(to, df / (df - dt)))
						beyond2.append(q if df <= 0.0 else beyond[k])
				points = points2
				beyond = beyond2
			_column(_place(p), points, beyond, _hash(a, b, 5.0), v, n, own, other, kind, idx)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = own
	arr[Mesh.ARRAY_TEX_UV2] = other
	arr[Mesh.ARRAY_COLOR] = kind
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## `kind`: r is 0 on the top, 0.5 at the upper end of a side, 1 at its lower end; g runs from the
## middle to the edge, b is a number of its own, a runs along an edge.
static func _column(c: Vector2, points: PackedVector2Array, beyond: PackedVector2Array, chance_of: float,
		v: PackedVector3Array, n: PackedVector3Array, own: PackedVector2Array, other: PackedVector2Array, kind: PackedColorArray, idx: PackedInt32Array) -> void:
	var many := points.size()
	var rim := PackedVector2Array()
	for p in points:
		var w := _place(p)
		rim.append(c + (w - c) * (1.0 - 0.016 / maxf(w.distance_to(c), 0.1) - 0.02))
	var first := v.size()
	var put := func(at: Vector2, y: float, up: Vector3, beside: Vector2, what: Color) -> void:
		v.append(Vector3(at.x, y, at.y))
		n.append(up)
		own.append(c)
		other.append(beside)
		kind.append(what)
	put.call(c, -0.015, Vector3.UP, c, Color(0, 0, chance_of, 0))
	for ring in 3:
		for p in rim:
			var out := (p - c).normalized()
			var in_by: float = [0.55, 0.90, 1.0][ring]
			put.call(c + (p - c) * in_by, [-0.008, 0.0, -0.045][ring], (Vector3(out.x, 0, out.y) * [0.10, 0.35, 1.1][ring] + Vector3.UP).normalized(),
				c, Color(0, [0.55, 0.90, 1.0][ring], chance_of, 0))
	for k in many:
		var l := (k + 1) % many
		idx.append_array([first, first + 1 + k, first + 1 + l])
		for ring in 2:
			var a := first + 1 + ring * many
			idx.append_array([a + k, a + many + k, a + l, a + l, a + many + k, a + many + l])
	for k in many:
		var from := rim[k]
		var to := rim[(k + 1) % many]
		if from.distance_to(to) < 0.004:
			continue
		var out := (to - from).orthogonal().normalized()
		if out.dot((from + to) * 0.5 - c) < 0.0:
			out = -out
		var tone := fposmod(chance_of * 7.0 + k * 0.37, 1.0)
		var beside := _place(beyond[k])
		var a := v.size()
		for e: Array in [[from, 0.5, 0.0], [to, 0.5, 1.0], [from, 1.0, 0.0], [to, 1.0, 1.0]]:
			put.call(e[0], -0.045, Vector3(out.x, 0, out.y), beside, Color(e[1], 1.0, tone, e[2]))
		idx.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])


# --- What the music does

func step(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_time += dt
	_joy = lerpf(_joy, smoothstep(0.15, 0.7, Body.groove), 1.0 - exp(-dt / 1.5))
	_throb += dt
	if Audio.beat_count != _last_beat:
		_last_beat = Audio.beat_count
		_throb = 0.0
	for i in range(1, 4):
		(get_child(i) as Node3D).position.y = Body.ground - FLOOR - _ride
	_breathe(dt)
	_strike(dt)
	_asked = 1 - _asked  # one hand in each frame is enough
	_hits[_asked] = _hit(_asked) if _there(_asked) else Vector3.ZERO
	_press(dt)
	_draw(dt)
	_lift(dt)
	_paint(dt)


func _breathe(dt: float) -> void:
	var much := 0.6 if gentle else 1.0
	_hush = lerpf(_hush, Audio.tension * much, 1.0 - exp(-dt / (0.45 if Audio.tension * much > _hush else (0.12 if Audio.drop > 0.1 else 1.6))))
	_fall += dt
	if Audio.drop > _fell + 0.05:
		_fall = 0.0
		_hard = Audio.drop
		_rings.push_front(Vector2(0.0, 2.6 * _hard * much))
	_fell = Audio.drop
	var goal := _hard * much * (1.0 - smoothstep(7.0, 15.0, _fall)) if _fall < 15.0 else 0.0
	_rise += ((goal - _open) * (9.0 if goal > _open else 0.6) - _rise * (4.2 if goal > _open else 1.6)) * dt
	_open = clampf(_open + _rise * dt, 0.0, 1.2)
	_usual = lerpf(_usual, Audio.energy, 1.0 - exp(-dt / 12.0))
	_ember = lerpf(_ember, 0.30 + 0.60 * Audio.calm + 0.25 * _hush + 0.3 * _open, 1.0 - exp(-dt / 1.2))
	_organ = lerpf(_organ, clampf(0.55 + 0.7 * _usual + 0.35 * Body.groove, 0.0, 1.5) * (0.75 + 0.5 * Audio.wide), 1.0 - exp(-dt / 2.0))


func _strike(dt: float) -> void:
	if Audio.kick > _struck + 0.2:
		_rings.push_front(Vector2(0.0, (0.35 + 0.45 * Audio.kick) * (0.6 if gentle else 1.0)))
	_struck = Audio.kick
	for i in _rings.size():
		_rings[i].x += dt
	while _rings.size() > RINGS or not _rings.is_empty() and _rings[-1].x > 3.6:
		_rings.pop_back()
	if Audio.snare > _snared + 0.15:
		_pop = Vector2(fmod(_pop.x + 0.618, 1.0), Audio.snare)
	_snared = Audio.snare
	_pop.y *= exp(-dt * 5.0)
	_since += dt
	if Audio.part != _part and _since > 24.0:
		_part = Audio.part
		_since = 0.0
		_look = (_look + 1) % COLOURS.size()
	for i in 3:
		_tints[i] = _tints[i].lerp(COLOURS[_look][i], 1.0 - exp(-dt / 5.0))


# --- The hands

func _ray(hand: int) -> Array[Vector3]:
	var way := ((GpuSim.hands[hand].to as Vector3) - (GpuSim.hands[hand].from as Vector3)).normalized()
	return [((GpuSim.hands[hand].from as Vector3) - global_position).rotated(Vector3.UP, -_turn), way.rotated(Vector3.UP, -_turn)]


func _there(hand: int) -> bool:
	return GpuSim.hands.size() > hand and GpuSim.hands[hand].on > 0.0 and host.leading(self)


## Where a hand points: x and z in the hall, and 1 for the floor, 2 for the one under one's own
## feet or -1 for the roof; 0 for nothing.
func _hit(hand: int) -> Vector3:
	var ray := _ray(hand)
	var up := Body.ground - FLOOR - _ride
	var far := 0.4
	var before := 0.0
	while far < 24.0:
		var side := _inside(ray[0] + ray[1] * far, up)
		if side != 0.0:
			for i in 4:  # closer to where it went in
				var half := (before + far) * 0.5
				if _inside(ray[0] + ray[1] * half, up) == side:
					far = half
				else:
					before = half
			var p := ray[0] + ray[1] * far
			if Vector2(p.x, p.z).length() > DANCE + 0.3:
				return Vector3(p.x, p.z, side)
			return Vector3(p.x, p.z, 2.0) if side > 0.0 else Vector3.ZERO
		before = far
		far += 0.15 + 0.05 * far
	return Vector3.ZERO


## Whether this is in the stone: 1 in the floor, -1 in the roof. The heights are those of
## stone.gdshaderinc, but for what differs from one column to the next.
func _inside(p: Vector3, up: float) -> float:
	var c := Vector2(p.x, p.z)
	var r := c.length()
	var y := p.y - up
	if y < FLOOR - 4.0:
		return 1.0
	var hill := _ride * exp(-pow(maxf(r - 2.0, 0.0) / 1.7, 2.0))
	if y < FLOOR + hill and r < 2.4:
		return 1.0
	if y > 2.7 or r > 10.5 or y < FLOOR + 5.0:
		var around := absf(atan2(c.x, -c.y)) / PI
		var mouth := 1.0 - smoothstep(0.10, 0.21, around + 0.05 * (_noise(c * 0.4) - 0.5))
		if y > 2.7:
			var away := clampf(_open * 2.1 - r * 0.085 - 0.25, 0.0, 1.0)
			if y > 6.5 - 2.4 * _noise(c * 0.26 + Vector2(3, 3)) + 0.02 * r * r * (1.0 - mouth) - 0.8 * _hush + away * away * 26.0 + _tugged(c, -1.0) + _ride * exp(-pow(maxf(r - 1.5, 0.0) / 4.5, 2.0)):
				return -1.0
		var h := (_noise(c * 0.33 + Vector2(8, 8)) - 0.42) * 1.7 * smoothstep(2.6, 7.0, r)
		h += 0.055 * maxf(r - 4.0, 0.0) * (1.0 - mouth) - mouth * smoothstep(5.0, 14.0, r) * 1.6
		var belt := smoothstep(3.4, 6.5, r) * (1.0 - smoothstep(11.0, 15.0, r))
		var tone := clampf((around - 0.12) / 0.88 * 0.86, 0.0, 1.0)
		h += belt * Audio.bands[int(tone * 63.0)] * (1.0 + 1.2 * tone) * _organ * 2.2
		h += belt * lerpf(_arm_left, _arm_right, smoothstep(-1.5, 1.5, c.x)) * 1.9
		h *= 1.0 - _hush * (1.0 - smoothstep(12.0, 16.0, r))
		h += _tugged(c, 1.0)
		h = h * smoothstep(1.9, 3.3, r) + hill + smoothstep(10.5, 17.5, r) * (1.0 - 0.97 * mouth) * (9.5 + 3.0 * _noise(c * 0.21))
		if y < FLOOR + h:
			return 1.0
	return 0.0


## As in stone.gdshaderinc.
func _tugged(c: Vector2, side: float) -> float:
	var h := 0.0
	var way := 0.0
	var taken := 0.0
	for d in _drawn:
		var same := d.side == side
		var x := c.distance_to(d.at) / ((1.15 + 0.085 * d.at.length()) * (1.0 if same else 1.25))
		var k := 0.94 * exp(-x * x)
		if same:
			h += d.long * d.side * k
			taken = maxf(taken, k * minf(absf(d.long), 1.0))
		else:
			way += d.long * d.side * k * 0.92
	return h + way * (1.0 - taken)


## noise2() of the shaders.
static func _noise(p: Vector2) -> float:
	var i := p.floor()
	var f := p - i
	f = f * f * (Vector2(3, 3) - 2.0 * f)
	return lerpf(lerpf(_grain(i), _grain(i + Vector2(1, 0)), f.x), lerpf(_grain(i + Vector2(0, 1)), _grain(i + Vector2(1, 1)), f.x), f.y)


static func _grain(p: Vector2) -> float:
	p = (p * Vector2(123.34, 456.21)).posmod(1.0)
	var d := p.dot(p + Vector2(45.32, 45.32))
	p += Vector2(d, d)
	return fposmod(p.x * p.y, 1.0)


## The column that stands there.
static func _column_at(p: Vector2) -> Vector2:
	const K := WIDER / CELLS
	var r := p.length() / REACH
	var q := p.normalized() * (sqrt(1.0 + 4.0 * K * r) - 1.0) / (2.0 * K)
	var b := roundi(q.y / 0.8660254)
	var a := roundi(q.x - 0.5 * b)
	var best := Vector2.INF
	for i in range(-2, 3):
		for k in range(-2, 3):
			var c := _place(_seed_of(a + i, b + k))
			if c.distance_squared_to(p) < best.distance_squared_to(p):
				best = c
	return best


## Where one pinches the music is damped.
func _press(dt: float) -> void:
	for i in 2:
		var mine: Hush = null
		for h in _hushes:
			if h.hand == i:
				mine = h
		var hit := _hits[i] if _there(i) and GpuSim.hands[i].grab > 0.5 else Vector3.ZERO
		if hit.z == 0.0 or hit.z > 1.5:
			if mine:
				mine.hand = -1
			continue
		var at := Vector2(hit.x, hit.y)
		if mine == null or mine.side != hit.z or mine.at.distance_to(at) > 2.5:
			if mine:
				mine.hand = -1
			mine = Hush.new()
			mine.hand = i
			mine.side = hit.z
			mine.at = at
			_hushes.append(mine)
		mine.at = mine.at.lerp(at, 1.0 - exp(-dt * 6.0))
	for h in _hushes:
		h.deep = lerpf(h.deep, 1.0 if h.hand >= 0 else 0.0, 1.0 - exp(-dt / (0.22 if h.hand >= 0 else 1.1)))
	_hushes = _hushes.filter(func(h: Hush) -> bool: return h.hand >= 0 or h.deep > 0.02)
	while _hushes.size() > HUSHES:
		_hushes.pop_front()


func catch(hand: int) -> bool:
	if not _there(hand):
		return false
	var hit := _hit(hand)
	if hit.z == 0.0:
		return false
	if hit.z > 1.5:
		var l := Lift.new()
		l.from = _ray(hand)[0].y
		l.at = l.from
		l.began = _ride
		_lifts[hand] = l
		return true
	var at := _column_at(Vector2(hit.x, hit.y))
	if at.length() < DANCE + 0.3:
		return false
	var d: Drawn = null
	for other in _drawn:
		if other.at == at and other.side == hit.z:
			d = other
	if d == null:
		d = Drawn.new()
		d.at = at
		d.side = hit.z
		_drawn.append(d)
	d.hand = hand
	d.from = _ray(hand)[0]
	d.from.y -= d.side * d.long / 3.0
	d.gain = clampf(0.75 * at.length(), 2.6, 8.0)
	while _drawn.size() > DRAWN:
		_drawn.pop_front()
	return true


func holding(hand: int) -> bool:
	return _lifts.has(hand) or _drawn.any(func(d: Drawn) -> bool: return d.hand == hand)


## Pulling at the ground under one's feet. A hand's breadth does nothing, so that fists that dance
## do not count. From there on slowly up, and once let go down again even slower.
func _lift(dt: float) -> void:
	for i: int in _lifts.keys():
		if not (_there(i) and host.grips[i]):
			host.plopped.emit(i)
			_lifts.erase(i)
	var calmly := 0.5 if gentle else 1.0
	var pace := -SINK
	if _lifts.is_empty():
		pace *= smoothstep(0.0, 0.7, _ride)  # and settles
	else:
		var goal := 0.0
		for i: int in _lifts:
			var l: Lift = _lifts[i]
			l.at = lerpf(l.at, _ray(i)[0].y, 1.0 - exp(-dt / 0.25))
			var by := l.at - l.from
			goal = maxf(goal, l.began + signf(by) * maxf(absf(by) - 0.10, 0.0) * 6.5)
		pace = clampf((clampf(goal, 0.0, HIGHEST * calmly) - _ride) * 1.2, -CLIMB, CLIMB)
	_climb = lerpf(_climb, pace * calmly, 1.0 - exp(-dt / 0.7))
	_ride = clampf(_ride + _climb * dt, 0.0, HIGHEST)
	if _ride == 0.0:
		_climb = maxf(_climb, 0.0)


## Up or towards oneself draws a column out, the other way pushes it in. Let go, it slides home.
func _draw(dt: float) -> void:
	for d in _drawn:
		if d.hand >= 0 and not (_there(d.hand) and host.grips[d.hand]):
			host.plopped.emit(d.hand)
			d.hand = -1
			d.goal = 0.0
		if d.hand >= 0:
			var at := _ray(d.hand)[0]
			var moved := at - d.from
			var out := Vector3(d.at.x, 0, d.at.y).normalized()
			d.goal = clampf((moved.y * d.side - moved.dot(out) * 0.6) * d.gain, -1.2, 4.6)
			d.speed = (d.speed + (d.goal - d.long) * 130.0 * dt) * exp(-dt * 20.0)
		else:
			d.speed = (d.speed - d.long * 9.0 * dt) * exp(-dt * 3.6)
		d.long += d.speed * dt
	_drawn = _drawn.filter(func(d: Drawn) -> bool: return d.hand >= 0 or absf(d.long) > 0.01 or absf(d.speed) > 0.02)
	for i in 2:
		var show := 0.0
		if _there(i) and not holding(i) and Body.read(["left", "right"][i] + ".raised") > 0.4:
			var hit := _hits[i]
			if hit.z > 1.5:
				if _aims[i].w != 2.0:
					_aims[i] = Vector4(0.0, 0.0, 0.0, 2.0)
				show = 0.26
			elif hit.z != 0.0:
				var at := _column_at(Vector2(hit.x, hit.y))
				if at.length() > DANCE + 0.3:
					if at != Vector2(_aims[i].x, _aims[i].y) or hit.z != _aims[i].w:
						_aims[i] = Vector4(at.x, at.y, 0.0, hit.z)
					show = 0.32
		_aims[i].z = lerpf(_aims[i].z, show, 1.0 - exp(-dt / 0.25))


## Hands turn the hall around the listener, but never tilt the floor.
func turned(_delta: float) -> void:
	var ahead_now := grab * Vector3.FORWARD
	if Vector2(ahead_now.x, ahead_now.z).length() > 0.2:
		_turn = atan2(-ahead_now.x, -ahead_now.z)
	for i in range(0, 4):
		(get_child(i) as Node3D).rotation.y = _turn
	for m in mats:
		m.set_shader_parameter("turn", _turn)


func _paint(_dt: float) -> void:
	var rings := PackedVector4Array()
	for r in _rings:
		var far := 1.6 + 7.5 * r.x
		rings.append(Vector4(far, r.y * smoothstep(0.0, 0.09, r.x) * exp(-r.x * 0.75), 0.75 + 0.35 * r.x, 0.0))
	rings.resize(RINGS)
	var hushes := PackedVector4Array()
	for h in _hushes:
		hushes.append(Vector4(h.at.x, h.at.y, h.deep, h.side))
	hushes.resize(HUSHES)
	var drawn := PackedVector4Array()
	for d in _drawn:
		drawn.append(Vector4(d.at.x, d.at.y, d.long * d.side, d.side))
	drawn.resize(DRAWN)
	var steps := PackedVector4Array()
	for s in Body.steps:  # the hall may be turned
		var at := Vector2(s.x, s.y).rotated(_turn)
		steps.append(Vector4(at.x, at.y, s.z, s.w * (1.0 if host.leading(self) else 0.0)))
	for m in mats:
		for p: Array in [["rings", rings], ["hushes", hushes], ["drawn", drawn], ["aims", PackedVector4Array(_aims)], ["steps", steps], ["joy", _joy], ["ride", _ride], ["throb", _throb], ["hot", _tints[0]], ["cold", _tints[1]], ["night", _tints[2]], ["still", _hush],
				["wide_open", _open], ["ember", _ember], ["organ", _organ], ["pop", _pop], ["arms", Vector2(_arm_left, _arm_right)], ["clock", _time]]:
			m.set_shader_parameter(p[0], p[1])

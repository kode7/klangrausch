extends Visual
## A hall of basalt, as the sea has cut them on Staffa and in Iceland: thousands of columns with
## five to seven sides, grown when lava cooled. Around the listener they are the pipes of an organ,
## each one stands as high as its tone is loud. The bass drum sends rings through the stone, and
## down in the cracks it still glows.
## Before a drop every column sinks until the floor is flat, and the roof comes lower. When it
## falls they shoot up from the middle outwards, and the roof opens to the sky.
## Arms are the conductor's: the side on which one is raised grows. Where a hand points with the
## trigger pulled, stone rises to meet it.
## In the middle a dozen columns stay level, as large as a dance floor and as high as the real
## one. They answer the feet: under each step the cracks light up, and a ring runs from there
## through the floor and lifts the columns around it.

const FLOOR := -1.7  # as in stone.gdshaderinc; the whole hall is moved to where the real floor is
const DANCE := 1.9  # metres around the middle that stay level
const CELLS := 27  # columns from the middle to the edge
const REACH := 0.44  # metres from one to the next, in the middle; farther out they get wider
const WIDER := 1.25
const RINGS := 9  # as in stone.gdshaderinc
const LIFTS := 8
const COLOURS: Array[Array] = [  # what glows below, the light from outside, the sky
	[Color(1.00, 0.50, 0.14), Color(0.34, 0.78, 1.00), Color(0.02, 0.07, 0.15)],
	[Color(1.00, 0.24, 0.56), Color(0.36, 0.95, 0.90), Color(0.02, 0.08, 0.11)],
	[Color(0.70, 0.30, 1.00), Color(1.00, 0.72, 0.46), Color(0.10, 0.045, 0.10)],
	[Color(0.26, 1.00, 0.56), Color(0.56, 0.52, 1.00), Color(0.045, 0.035, 0.13)],
]


class Lift:
	var at: Vector2
	var high := 0.0
	var hand := -1  # that still holds it


var _arm_left := 0.0
var _arm_right := 0.0
var _rings: Array[Vector2] = []  # age, strength
var _lifts: Array[Lift] = []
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
		(get_child(i) as Node3D).position.y = Body.ground - FLOOR
	_breathe(dt)
	_strike(dt)
	_raise(dt)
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


## A pulled trigger raises the stone the hand points at. It stays there for a while.
func _raise(dt: float) -> void:
	for i in GpuSim.hands.size():
		var h := GpuSim.hands[i]
		var held: Lift = null
		for l in _lifts:
			if l.hand == i:
				held = l
		if h.grab < 0.5 or h.on == 0.0 or not host.leading(self):
			if held:
				held.hand = -1
			continue
		var from := (h.from as Vector3) - global_position
		var way := ((h.to as Vector3) - (h.from as Vector3)).normalized()
		var far := (Body.ground + 0.3 - from.y) / way.y if way.y < -0.04 else 99.0
		var flat := Vector2(way.x, way.z)
		var at := Vector2(from.x, from.z) + flat * far
		if at.length() > 11.0:
			at = flat.normalized() * 11.0
		at = at.rotated(-_turn)
		if at.length() < DANCE + 0.3:
			continue
		if held == null or held.at.distance_to(at) > 1.3:
			if held:
				held.hand = -1
			held = Lift.new()
			held.hand = i
			held.at = at
			_lifts.append(held)
		held.at = held.at.lerp(at, 1.0 - exp(-dt * 3.0))
	for l in _lifts:
		l.high = lerpf(l.high, 1.0 if l.hand >= 0 else 0.0, 1.0 - exp(-dt / (0.45 if l.hand >= 0 else 2.2)))
	_lifts = _lifts.filter(func(l: Lift) -> bool: return l.hand >= 0 or l.high > 0.02)
	while _lifts.size() > LIFTS:
		_lifts.pop_front()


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
	var lifts := PackedVector4Array()
	for l in _lifts:
		lifts.append(Vector4(l.at.x, l.at.y, l.high, 0.0))
	lifts.resize(LIFTS)
	var steps := PackedVector4Array()
	for s in Body.steps:  # the hall may be turned
		var at := Vector2(s.x, s.y).rotated(_turn)
		steps.append(Vector4(at.x, at.y, s.z, s.w * (1.0 if host.leading(self) else 0.0)))
	for m in mats:
		for p: Array in [["rings", rings], ["lifts", lifts], ["steps", steps], ["joy", _joy], ["throb", _throb], ["hot", _tints[0]], ["cold", _tints[1]], ["night", _tints[2]], ["still", _hush],
				["wide_open", _open], ["ember", _ember], ["organ", _organ], ["pop", _pop], ["arms", Vector2(_arm_left, _arm_right)], ["clock", _time]]:
			m.set_shader_parameter(p[0], p[1])

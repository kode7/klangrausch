extends Visual
## Night on another planet, on a frozen lake below three moons. Snowflakes grow around the
## listener as large as sunflowers, on long straight rods, clear as glass. Between them white crystals
## lie on the ice, balls full of thick knobs. All of them grow and shrink with the music, each with
## a tone of its own: the way real snow does it, an arm first, then its side arms, then theirs.
## Under every step the ice cracks and shines. A pinch sends a blue beam out of the hand, and what it
## meets grows. A grip takes hold of a flake and slides it over the ice, or of a moon and pulls it
## out of the sky; let go they return. Two raised hands drawn apart open every flake at once.
## The moons rise and sink a little, each with tones of its own. Before a drop they draw together, and
## the crystals back into their buds. When it falls the moons swing on until each stands where another
## one was, the flakes shoot up, and spires of ice break out of the lake in a ring that runs to the
## horizon.

const FLAKES := 54  # as in ice.gdshaderinc
const BALLS := 72
const KINDS := 6  # of flakes
const COLOURS: Array[Array] = [  # overhead, the horizon, the ice, what glows inside, the three moons
	[Color(0.010, 0.022, 0.070), Color(0.05, 0.30, 0.42), Color(0.72, 0.92, 1.00), Color(1.00, 0.30, 0.66), Color(0.80, 0.93, 1.00), Color(1.00, 0.70, 0.80), Color(1.00, 0.90, 0.66)],
	[Color(0.030, 0.012, 0.075), Color(0.36, 0.13, 0.44), Color(0.88, 0.82, 1.00), Color(0.16, 0.86, 1.00), Color(1.00, 0.84, 0.94), Color(0.66, 0.80, 1.00), Color(1.00, 0.74, 0.52)],
	[Color(0.006, 0.030, 0.050), Color(0.06, 0.38, 0.28), Color(0.78, 1.00, 0.94), Color(1.00, 0.70, 0.22), Color(0.88, 1.00, 0.94), Color(0.60, 0.86, 1.00), Color(1.00, 0.72, 0.90)],
	[Color(0.032, 0.018, 0.045), Color(0.46, 0.20, 0.12), Color(1.00, 0.92, 0.86), Color(0.24, 0.52, 1.00), Color(1.00, 0.90, 0.76), Color(0.72, 0.84, 1.00), Color(1.00, 0.62, 0.50)],
]

const MOON_SIZES: Array[float] = [0.205, 0.100, 0.066]
const MOON_HOMES: Array[Vector2] = [Vector2(0.545, 3.24), Vector2(0.530, -0.13), Vector2(0.138, 0.70)]  # how far from their middle, and in which direction
const MIDDLE := Vector2(0.14, 0.49)  # to the side and up, in radians


class Moon:
	var at := Vector2.ZERO  # to the side and up
	var speed := Vector2.ZERO
	var size := 1.0
	var swell := 0.0
	var tone := 0.0
	var usual := 0.4


## What a hand has taken: a flake, or a moon.
class Hold:
	var flake := -1
	var moon := -1
	var off := Vector2.ZERO  # from the hand's direction to the moon
	var reach := 2.0  # metres to the flake
	var pulled := 0.0
	var palm := Vector3.ZERO


var bloom := 0.0  # two raised hands
var _feet := PackedVector4Array()  # of each stalk: x, z, height, how large its flake gets
var _ways := PackedVector4Array()  # which way the flake looks, and its tone
var _balls := PackedVector4Array()  # x, z, size, tone
var _stand := PackedVector4Array()  # _feet and _ways, with what the hands have moved
var _turned := PackedVector4Array()
var _slid := PackedVector2Array()  # how far each stalk is from its place
var _slides := PackedVector2Array()
var _moons: Array[Moon] = []
var _wheel := 0.0  # how far the moons have gone around their middle
var _wheels := 0.0
var _wheel_goal := 0.0
var _holds: Array[Hold] = [null, null]
var _beams: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # where each beam ends
var _power := Vector2.ZERO
var _grown := PackedFloat32Array()
var _pace := PackedFloat32Array()
var _thick := PackedFloat32Array()
var _tones := PackedFloat32Array()  # how loud each crystal's tone usually is
var _ring := 99.0  # how far the spires of the last drop have come
var _hush := 0.0
var _fell := Audio.drop
var _fall := 99.0
var _hard := 0.0
var _open := 0.0
var _rise := 0.0
var _shake := 0.0
var _struck := 0.0
var _joy := 0.0
var _throb := 9.0
var _last_beat := 0
var _usual := 0.5
var _part := Audio.part
var _since := 0.0
var _look := 0
var _tints: Array[Color] = []
var _time := 0.0
var _turn := 0.0


func _init() -> void:
	peaks = true


func ahead() -> Dictionary:
	return {"flakes": _flakes(), "balls": _knobs(rich), "spires": _spires(), "beams": _tubes()}


func build() -> void:
	room = true
	made_of = SOLIDS
	hand_light = 0.3
	roam = 1.5
	_look = int(chance * 7.99) % COLOURS.size()
	_tints.assign(COLOURS[_look])
	_time = chance * 300.0
	_plant()
	_grown.resize(FLAKES)
	_grown.fill(0.35)
	_pace.resize(FLAKES)
	_pace.fill(0.0)
	_thick.resize(BALLS)
	_thick.fill(0.4)
	_tones.resize(FLAKES + BALLS)
	_tones.fill(0.4)
	_stand = _feet.duplicate()
	_turned = _ways.duplicate()
	_slid.resize(FLAKES)
	_slides.resize(FLAKES)
	for i in 3:
		var m := Moon.new()
		m.at = _moon_home(i)
		_moons.append(m)
	mesh(ball(150.0), "sky", -10)
	mesh(_lake(), "lake")
	mesh(once("spires", _spires), "spires")
	mesh(once("balls", _knobs.bind(rich)), "balls")
	mesh(once("stalks", _stalks), "stalks", 2)
	mesh(once("flakes", _flakes), "flakes", 3)
	mesh(once("dust", ribbons.bind(420 if rich else 140, 1)), "dust", 5)
	mesh(once("beams", _tubes), "beam", 6)
	for m in mats:
		for p: Array in [["feet", _feet], ["ways", _ways], ["heaps", _balls]]:
			m.set_shader_parameter(p[0], p[1])
	link("hands.apart").span(0.3, 1.4).only("hands.raised").smooth(0.5).back().to("bloom")


## Where everything stands. The farthest come first: the flakes are drawn in that order, so that
## one sees the far ones through the near ones.
func _plant() -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = 23
	var spots: Array[Vector2] = []
	for i in FLAKES:
		var best := Vector2.ZERO
		var most := -1.0
		for k in 14:  # of some places the one with the most room
			var r := lerpf(2.35, 11.5, pow((i + luck.randf()) / FLAKES, 1.25))
			var p := Vector2.from_angle(luck.randf() * TAU) * r
			var room := 99.0
			for q in spots:
				room = minf(room, p.distance_to(q) / (0.4 + 0.12 * r))
			if room > most:
				most = room
				best = p
		spots.append(best)
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length() > b.length())
	for p in spots:
		var r := p.length()
		var high := luck.randf_range(0.9, 2.1) + 0.24 * r * luck.randf_range(0.5, 1.3)
		var size := luck.randf_range(0.34, 0.62) + 0.055 * r
		if p.y < 0.0 and absf(p.x) < 1.0 and r < 5.0:  # nothing right before the face
			high *= 0.55
			size *= 0.8
		_feet.append(Vector4(p.x, p.y, high, size))
		var to_me := Vector3(-p.x, 0, -p.y).normalized()
		var way := (to_me + Vector3(luck.randf_range(-0.7, 0.7), luck.randf_range(-0.1, 0.9), luck.randf_range(-0.7, 0.7))).normalized()
		_ways.append(Vector4(way.x, way.y, way.z, luck.randf()))
	for i in BALLS:
		var r := lerpf(1.95, 13.0, pow((i + 0.5) / BALLS, 1.5))
		var a := i * 2.399963 + luck.randf() * 0.5
		var size := luck.randf_range(0.09, 0.20) + 0.040 * r * luck.randf_range(0.4, 1.5)
		_balls.append(Vector4(sin(a) * r, cos(a) * r, size, luck.randf()))


# --- Shapes. custom0 tells the shader how each piece grows.

class Shape:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedFloat32Array()

	func put(p: Vector3, normal: Vector3, mark: Vector2, grows: Vector4) -> void:
		v.append(p)
		n.append(normal)
		uv.append(mark)
		c.append_array([grows.x, grows.y, grows.z, grows.w])

	func done() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_CUSTOM0] = c
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		return m


## A needle of ice from a to b in the plane of the flake: four long faces and a point. custom0:
## where it starts (x, y), when it starts to grow and how long that takes.
static func _needle(s: Shape, a: Vector2, b: Vector2, wide: float, born: float, takes: float, which: float, turn: float) -> void:
	var way := (b - a).normalized()
	var side := way.orthogonal() * wide
	var thick := Vector3(0, 0, wide * 0.62)
	var from := Vector3(a.x, a.y, 0)
	var neck := Vector3(lerpf(a.x, b.x, 0.72), lerpf(a.y, b.y, 0.72), 0)
	var tip := Vector3(b.x, b.y, 0)
	var out: Array[Vector3] = [Vector3(side.x, side.y, 0), thick, -Vector3(side.x, side.y, 0), -thick]
	var grows := Vector4(a.x, a.y, born, takes)
	for k in 4:
		var p := out[k]
		var q := out[(k + 1) % 4]
		var normal := (p.normalized() + q.normalized()).normalized()
		var toward := (normal + Vector3(way.x, way.y, 0) * 0.5).normalized()
		for w: Array in [[from + p * 0.55, 0.0, normal], [neck + p, 0.7, normal], [from + q * 0.55, 0.0, normal], [from + q * 0.55, 0.0, normal], [neck + p, 0.7, normal], [neck + q, 0.7, normal],
				[neck + p, 0.7, toward], [tip, 1.0, toward], [neck + q, 0.7, toward]]:
			s.put(w[0], w[2], Vector2(which, turn), grows)


## Six kinds of snowflakes, every one drawn by its own rules, but all six arms alike.
static func _flakes() -> ArrayMesh:
	var drafts: Array[Array] = []
	for kind in KINDS:
		var luck := RandomNumberGenerator.new()
		luck.seed = 100 + kind * 7
		var arm: Array[Array] = []  # from, to, width, born, takes
		arm.append([Vector2.ZERO, Vector2(0, 1), 0.034, 0.0, 1.0])
		var many: int = [6, 8, 5, 7, 9, 4][kind]
		var steep := deg_to_rad(60.0)
		for i in many:
			var r := lerpf(0.16, 0.86, (i + 0.35) / many)
			var envelope: float = [1.0 - r, sin(r * PI) * 0.85, r * (1.05 - r) * 2.4, 0.55 * (1.0 - r * r), minf(r, 1.0 - r) * 1.3, 0.7 - 0.5 * r][kind]
			var long := clampf(0.60 * envelope * luck.randf_range(0.75, 1.2), 0.07, 0.52)
			for side: float in [-1.0, 1.0]:
				var way := Vector2(0, 1).rotated(steep * side)
				var from := Vector2(0, r)
				arm.append([from, from + way * long, 0.024, r, 0.42 * long + 0.10])
				var twigs := int(long / 0.16)
				for t in twigs:
					var at := from + way * long * (t + 0.8) / (twigs + 0.6)
					var short := (long * 0.40) * (1.0 - (t + 0.5) / (twigs + 0.8)) + 0.03
					for up: float in [-1.0, 1.0]:
						arm.append([at, at + way.rotated(steep * up) * short, 0.015, r + 0.10 + 0.25 * long * (t + 1) / twigs, 0.12])
		if kind in [1, 3, 5]:  # some carry a star of short broad blades in the middle
			arm.append([Vector2(0, 0.02).rotated(PI / 6), Vector2(0, 0.30).rotated(PI / 6), 0.055, 0.05, 0.25])
		drafts.append(arm)
	var s := Shape.new()
	for flake in FLAKES:
		for spoke in 6:
			for piece: Array in drafts[flake % KINDS]:
				var a := spoke * TAU / 6.0
				_needle(s, (piece[0] as Vector2).rotated(a), (piece[1] as Vector2).rotated(a), piece[2], piece[3], piece[4], flake, spoke)
	return s.done()


## Straight rods with six sides. y runs from 0 to 1.
static func _stalks() -> ArrayMesh:
	var s := Shape.new()
	for i in FLAKES:
		for k in 6:
			var a := k * TAU / 6.0
			var b := (k + 1) * TAU / 6.0
			var normal := Vector3(sin((a + b) * 0.5), 0, cos((a + b) * 0.5))
			for c: Array in [[a, 0], [a, 1], [b, 0], [b, 0], [a, 1], [b, 1]]:
				s.put(Vector3(sin(c[0]), c[1], cos(c[0])), normal, Vector2(i, 0), Vector4.ZERO)
	return s.done()


## One for each hand; the shader lays them between two points.
static func _tubes() -> ArrayMesh:
	var s := Shape.new()
	for i in 2:
		for k in 14:
			for c: Array in [[k, 0], [k, 1], [k + 1, 0], [k + 1, 0], [k, 1], [k + 1, 1]]:
				var a: float = c[0] * TAU / 14.0
				s.put(Vector3(sin(a), c[1], cos(a)), Vector3(sin(a), 0, cos(a)), Vector2(i, 0), Vector4.ZERO)
	return s.done()


## A ball full of thick round knobs. custom0: which way its knob points, and how far along it.
static func _knobs(fine: bool) -> ArrayMesh:
	var s := Shape.new()
	for i in BALLS:
		for y in 7:  # what they grow out of
			for x in 14:
				for c: Array in [[x, y], [x, y + 1], [x + 1, y], [x + 1, y], [x, y + 1], [x + 1, y + 1]]:
					var e: float = PI * (0.5 - 0.8 * c[1] / 7.0)
					var p := Vector3(cos(e) * cos(c[0] * TAU / 14.0), sin(e), cos(e) * sin(c[0] * TAU / 14.0))
					s.put(p, p, Vector2(i, 0.5), Vector4(p.x, p.y, p.z, -1.0))
		var near := i < BALLS / 3
		var many := 46 if near and fine else 30
		var sides := 10 if near and fine else 7
		var rims: Array[Vector2] = [Vector2(1.10, 0.0), Vector2(0.96, 0.45), Vector2(0.84, 0.78), Vector2(0.52, 0.95), Vector2(0.0, 1.0)]  # round at the end
		for k in many:
			var y := 1.0 - 2.0 * (k + 0.5) / many
			if y < -0.45:
				continue  # below the ice
			var a := k * 2.399963
			var way := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
			var u := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
			var w := way.cross(u)
			for m in sides:
				var from := TAU * m / sides
				var to := TAU * (m + 1) / sides
				for r in rims.size() - 1:
					for c: Array in [[from, r], [from, r + 1], [to, r], [to, r], [from, r + 1], [to, r + 1]]:
						var rim := rims[c[1]]
						var ring := u * cos(c[0]) + w * sin(c[0])
						var normal: Vector3 = (ring * [1.0, 1.0, 0.8, 0.35, 0.0][c[1]] + way * [0.05, 0.25, 0.6, 0.95, 1.0][c[1]]).normalized()
						s.put(ring * rim.x * sqrt(38.0 / many), normal, Vector2(i, fposmod(k * 0.618, 1.0)), Vector4(way.x, way.y, way.z, rim.y))
	return s.done()


## Leaning beams of ice with six sides and a slanted point, in groups, from nine metres out.
static func _spires() -> ArrayMesh:
	var luck := RandomNumberGenerator.new()
	luck.seed = 5
	var s := Shape.new()
	for group in 26:
		var r := lerpf(13.5, 58.0, pow((group + 0.5) / 26.0, 1.3))
		var a := group * 2.399963 + 0.4
		var foot := Vector3(sin(a) * r, 0, cos(a) * r)
		for beam in luck.randi_range(5, 9):
			var lean := Vector3(luck.randf_range(-0.55, 0.55), 1.0, luck.randf_range(-0.55, 0.55)).normalized()
			var long := (1.2 + 0.20 * r) * luck.randf_range(0.5, 1.7) * (1.0 - 0.7 * Vector2(lean.x, lean.z).length())
			var wide := (0.16 + 0.017 * r) * luck.randf_range(0.6, 1.5)
			var at := foot + Vector3(luck.randf_range(-1, 1), 0, luck.randf_range(-1, 1)) * (0.6 + 0.05 * r)
			var u := lean.cross(Vector3.RIGHT).normalized()
			var w := lean.cross(u)
			var own := luck.randf()
			var tip := lean * long + (u * luck.randf_range(-0.5, 0.5) + w * luck.randf_range(-0.5, 0.5)) * wide
			for k in 6:
				var p := (u * cos(k * TAU / 6.0) + w * sin(k * TAU / 6.0)) * wide
				var q := (u * cos((k + 1) * TAU / 6.0) + w * sin((k + 1) * TAU / 6.0)) * wide
				var neck_p := lean * long * luck.randf_range(0.76, 0.80)
				var normal := (p + q).normalized()
				var top := (neck_p + q - neck_p - p).cross(tip - neck_p - p).normalized()
				if top.dot(normal) < 0.0:
					top = -top
				for c: Array in [[p * 1.1, 0.0, normal], [neck_p + p, 0.8, normal], [q * 1.1, 0.0, normal], [q * 1.1, 0.0, normal], [neck_p + p, 0.8, normal], [neck_p + q, 0.8, normal],
						[neck_p + p, 0.8, top], [tip, 1.0, top], [neck_p + q, 0.8, top]]:
					s.put(at + c[0], c[2], Vector2(own, c[1]), Vector4(at.x, 0, at.z, r))
	return s.done()


## Rings around the listener, close together in the middle.
static func _lake() -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	const AROUND := 160
	const OUT := 90
	for y in OUT + 1:
		var r := 0.6 * pow(230.0, float(y - 1) / (OUT - 1)) if y > 0 else 0.0  # up to 138 m
		for x in AROUND + 1:
			var a := TAU * x / AROUND
			v.append(Vector3(sin(a) * r, 0, cos(a) * r))
	for y in OUT:
		for x in AROUND:
			var a := y * (AROUND + 1) + x
			idx.append_array([a, a + 1, a + AROUND + 1, a + 1, a + AROUND + 2, a + AROUND + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# --- What the music does

func step(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_time += dt
	_breathe(dt)
	_circle(dt)
	_handle(dt)
	_grow(dt)
	_paint()


func _breathe(dt: float) -> void:
	var much := 0.6 if gentle else 1.0
	_hush = lerpf(_hush, Audio.tension * much, 1.0 - exp(-dt / (0.6 if Audio.tension * much > _hush else (0.12 if Audio.drop > 0.1 else 1.6))))
	_fall += dt
	_ring += dt * 17.0
	if Audio.drop > _fell + 0.05:
		_fall = 0.0
		_hard = Audio.drop
		_ring = 0.0
		_shake = 1.0
		if not gentle and _hard > 0.3:
			_wheel_goal += TAU / 3.0
	_fell = Audio.drop
	var goal := _hard * much * (1.0 - smoothstep(8.0, 20.0, _fall)) if _fall < 20.0 else 0.0
	_rise += ((goal - _open) * (24.0 if goal > _open else 0.5) - _rise * (5.2 if goal > _open else 1.5)) * dt
	_open = clampf(_open + _rise * dt, 0.0, 1.3)
	_usual = lerpf(_usual, Audio.energy, 1.0 - exp(-dt / 10.0))
	_joy = lerpf(_joy, smoothstep(0.15, 0.7, Body.groove), 1.0 - exp(-dt / 1.5))
	if Audio.kick > _struck + 0.2:
		_shake = maxf(_shake, 0.35 + 0.4 * Audio.kick)
	_struck = Audio.kick
	_shake *= exp(-dt * 3.2)
	_throb += dt
	if Audio.beat_count != _last_beat:
		_last_beat = Audio.beat_count
		_throb = 0.0
	_since += dt
	if Audio.part != _part and _since > 24.0:
		_look = (_look + 1) % COLOURS.size()
		_since = 0.0
	_part = Audio.part
	for i in 7:
		_tints[i] = _tints[i].lerp(COLOURS[_look][i], 1.0 - exp(-dt / 6.0))


static func _band(x: float) -> float:
	var i := x * (Audio.BANDS - 1)
	return lerpf(Audio.bands[int(i)], Audio.bands[mini(int(i) + 1, Audio.BANDS - 1)], fposmod(i, 1.0))


## How far a tone stands out from what it usually is: -1 to 1. What always sounds the same would
## leave a crystal standing at one size.
func _out(i: int, loud: float, dt: float) -> float:
	_tones[i] = lerpf(_tones[i], loud, 1.0 - exp(-dt / 3.5))
	return clampf((loud - _tones[i]) / maxf(0.10, 0.55 * _tones[i]), -1.0, 1.0)


## Every crystal hears one tone. It shoots up quickly and draws back slowly.
func _grow(dt: float) -> void:
	for i in FLAKES:
		var f := _stand[i]
		var x := 0.03 + 0.90 * _ways[i].w
		var loud := _band(x)
		var goal := 0.26 + 0.26 * clampf(loud * (0.9 + 0.7 * x), 0.0, 1.0) + 0.58 * _out(i, loud, dt) * smoothstep(0.02, 0.12, loud) + 0.16 * _usual + 0.10 * _joy
		goal = lerpf(goal, 1.15, 0.8 * bloom)
		goal = lerpf(goal, 0.10, _hush)
		goal = maxf(goal, _open * (0.9 + 0.35 * _ways[i].w)) + 1.0 * _pointed(Vector3(f.x, _top(i), f.y))
		if _holds.any(func(h: Hold) -> bool: return h != null and h.flake == i):
			goal = maxf(goal, 1.1)
		goal = clampf(goal, 0.08, 1.3)
		_pace[i] += ((goal - _grown[i]) * (90.0 if goal > _grown[i] else 16.0) - _pace[i] * (11.0 if goal > _grown[i] else 6.0)) * dt
		_grown[i] = clampf(_grown[i] + _pace[i] * dt, 0.05, 1.4)
	for i in BALLS:
		var b := _balls[i]
		var loud := _band(0.02 + 0.5 * b.w)
		var goal := 0.28 + (0.35 * loud + 0.65 * _out(FLAKES + i, loud, dt) * smoothstep(0.02, 0.12, loud)) * (1.0 - _hush) + 0.6 * _open
		goal += 0.8 * _pointed(Vector3(b.x, b.z * 0.5, b.y))
		_thick[i] = lerpf(_thick[i], clampf(goal, 0.05, 1.7), 1.0 - exp(-dt * (15.0 if goal > _thick[i] else 3.6)))


# --- The moons

## Where a moon stands without music and hands. They stand on a wheel that is a little flat.
func _moon_home(i: int) -> Vector2:
	var out := MOON_HOMES[i].x * (1.0 - 0.38 * _hush + 0.10 * _open)
	return MIDDLE + Vector2(0, -0.05 * _hush) + Vector2.from_angle(MOON_HOMES[i].y + _wheel) * out * Vector2(1.0, 0.72)


static func _direction(at: Vector2) -> Vector3:
	return Vector3(sin(at.x) * cos(at.y), sin(at.y), -cos(at.x) * cos(at.y))


static func _angles(way: Vector3) -> Vector2:
	return Vector2(atan2(way.x, -way.z), asin(clampf(way.y, -1.0, 1.0)))


func _circle(dt: float) -> void:
	_wheels = (_wheels + (_wheel_goal - _wheel) * 1.5 * dt) * exp(-dt * 1.7)
	_wheel += _wheels * dt
	for i in 3:
		var m := _moons[i]
		var loud: float = _band([0.04, 0.32, 0.66][i])
		m.usual = lerpf(m.usual, loud, 1.0 - exp(-dt / 4.0))
		m.tone = lerpf(m.tone, clampf((loud - m.usual) / maxf(0.12, 0.6 * m.usual), -1.0, 1.0) * (1.0 - _hush), 1.0 - exp(-dt / 0.12))
		var goal := _moon_home(i) + Vector2(sin(_time * 0.11 + i * 2.1) * 0.03, 0.05 * m.tone + sin(_time * 0.17 + i * 1.7) * 0.02)
		var size := 1.0 + 0.09 * m.tone + 0.14 * _open
		var hard := 9.0
		for h in _holds.size():
			if _holds[h] and _holds[h].moon == i:
				goal = _angles(_ray(h)[1]) + _holds[h].off
				goal.y = clampf(goal.y, -0.1, 1.35)
				size = clampf(exp(_holds[h].pulled * 3.0), 0.45, 2.6)
				hard = 40.0
		var way := goal - m.at
		way.x = wrapf(way.x, -PI, PI)
		m.speed = (m.speed + way * hard * dt) * exp(-dt * (2.6 if hard < 20.0 else 9.0))
		m.at += m.speed * dt
		m.swell = (m.swell + (size - m.size) * 22.0 * dt) * exp(-dt * 5.0)
		m.size = clampf(m.size + m.swell * dt, 0.3, 3.0)


# --- The hands

func _ray(hand: int) -> Array[Vector3]:
	var from := ((GpuSim.hands[hand].from as Vector3) - global_position).rotated(Vector3.UP, -_turn)
	var to := ((GpuSim.hands[hand].to as Vector3) - global_position).rotated(Vector3.UP, -_turn)
	return [from - Vector3(0, Body.ground, 0), (to - from).normalized()]


func _there(hand: int) -> bool:
	return GpuSim.hands.size() > hand and GpuSim.hands[hand].on > 0.0 and host.leading(self)


## The height of a flake's middle, from the ice.
func _top(i: int) -> float:
	return _feet[i].z * (0.5 + 0.5 * minf(_grown[i], 1.25))


## A flake one points at more or less, or else a moon.
func catch(hand: int) -> bool:
	if not _there(hand):
		return false
	var ray := _ray(hand)
	var best := 1.0
	var h := Hold.new()
	for i in 3:
		var off := ray[1].angle_to(_direction(_moons[i].at)) / (MOON_SIZES[i] * _moons[i].size + 0.07)
		if off < best:
			best = off
			h.moon = i
	best = 0.75 if h.moon >= 0 else 2.6
	for i in FLAKES:
		var to := Vector3(_stand[i].x, _top(i), _stand[i].y) - ray[0]
		var off := ray[1].angle_to(to) / atan(_stand[i].w * maxf(_grown[i], 0.4) / to.length())
		if off < best and to.length() < 9.0:
			best = off
			h.flake = i
			h.moon = -1
			h.reach = Vector2(to.x, to.z).length()
	if h.flake < 0 and h.moon < 0:
		return false
	if h.moon >= 0:
		h.off = _moons[h.moon].at - _angles(ray[1])
		h.off.x = wrapf(h.off.x, -PI, PI)
		h.pulled = log(_moons[h.moon].size) / 3.0
	h.palm = ray[0]
	_holds[hand] = h
	return true


func holding(hand: int) -> bool:
	return _holds[hand] != null


func _handle(dt: float) -> void:
	for i in 2:
		var h := _holds[i]
		if h:
			if not _there(i) or not host.grips[i]:
				_holds[i] = null
				host.plopped.emit(i)
			else:
				var ray := _ray(i)
				var along := (h.palm - ray[0]).dot(ray[1])
				h.palm = ray[0]
				h.pulled += along
				h.reach = clampf(h.reach - along * 8.0, 1.1, 12.0)
				h.off *= exp(-dt / 0.6)
		_shine(i, dt)
	for i in FLAKES:
		var home := Vector2(_feet[i].x, _feet[i].y)
		var goal := Vector2.ZERO
		var held := false
		for k in 2:
			if _holds[k] and _holds[k].flake == i:
				var ray := _ray(k)
				var flat := Vector2(ray[1].x, ray[1].z)
				var to := Vector2(ray[0].x, ray[0].z) + flat.normalized() * maxf(_holds[k].reach, 0.75 + _feet[i].w)
				goal = to - home
				held = true
		if not held and _slid[i] == Vector2.ZERO:
			continue
		_slides[i] = (_slides[i] + (goal - _slid[i]) * (70.0 if held else 3.0) * dt) * exp(-dt * (14.0 if held else 2.6))
		_slid[i] += _slides[i] * dt
		if not held and _slid[i].length() < 0.004 and _slides[i].length() < 0.01:
			_slid[i] = Vector2.ZERO
		var now := home + _slid[i]
		_stand[i] = Vector4(now.x, now.y, _feet[i].z, _feet[i].w)
		var way := Vector3(_ways[i].x, _ways[i].y, _ways[i].z).rotated(Vector3.UP, -home.angle_to(now))
		_turned[i] = Vector4(way.x, way.y, way.z, _ways[i].w)


## The beam ends at the first thing in its way. A raised hand that does nothing has a trace of it.
func _shine(i: int, dt: float) -> void:
	var goal := 0.0
	if _there(i):
		if GpuSim.hands[i].grab > 0.4 and _holds[i] == null:
			goal = 1.0
		elif Body.read(["left", "right"][i] + ".raised") > 0.4:
			goal = 0.12
		if goal > 0.0:
			var ray := _ray(i)
			var far := 45.0 if ray[1].y > -0.01 else minf(ray[0].y / -ray[1].y, 45.0)
			for k in FLAKES + BALLS:
				var at := Vector3(_stand[k].x, _top(k), _stand[k].y) if k < FLAKES else Vector3(_balls[k - FLAKES].x, _balls[k - FLAKES].z * 0.4, _balls[k - FLAKES].y)
				var wide := _stand[k].w * 0.7 * minf(_grown[k], 1.0) if k < FLAKES else _balls[k - FLAKES].z * 1.1
				var along := (at - ray[0]).dot(ray[1])
				if along > 0.3 and along < far and at.distance_squared_to(ray[0] + ray[1] * along) < wide * wide:
					far = along
			var last := _beams[i].length()
			_beams[i] = ray[1] * (lerpf(last, far, 1.0 - exp(-dt / 0.05)) if _power[i] > 0.02 else far)
	_power[i] = lerpf(_power[i], goal, 1.0 - exp(-dt / 0.12))


## How strongly a beam makes something grow there.
func _pointed(p: Vector3) -> float:
	var out := 0.0
	for i in 2:
		if _power[i] < 0.2 or not _there(i):
			continue
		var ray := _ray(i)
		var along := clampf((p - ray[0]).dot(ray[1]), 0.0, _beams[i].length() + 0.5)
		var off := p.distance_to(ray[0] + ray[1] * along) / (0.40 + 0.06 * along)
		out = maxf(out, exp(-off * off) * _power[i])
	return out


func turned(_delta: float) -> void:
	var ahead_now := grab * Vector3.FORWARD
	if Vector2(ahead_now.x, ahead_now.z).length() > 0.2:
		_turn = atan2(-ahead_now.x, -ahead_now.z)


func _paint() -> void:
	for i in get_child_count():
		var part := get_child(i) as Node3D
		part.rotation.y = _turn
		if i > 0:
			part.position.y = Body.ground
	var steps := PackedVector4Array()
	for s in Body.steps:
		var at := Vector2(s.x, s.y).rotated(_turn)
		steps.append(Vector4(at.x, at.y, s.z, s.w))
	var beams: Array = [PackedVector3Array(), PackedVector3Array()]
	for i in 2:
		var from := _ray(i)[0] if _there(i) else Vector3.ZERO
		beams[0].append(from)
		beams[1].append(from + _beams[i])
		if not _there(i):
			_power[i] = 0.0
	mats[-1].set_shader_parameter("starts", beams[0])
	mats[-1].set_shader_parameter("ends", beams[1])
	mats[-1].set_shader_parameter("power", _power)
	var sizes := Vector3(MOON_SIZES[0] * _moons[0].size, MOON_SIZES[1] * _moons[1].size, MOON_SIZES[2] * _moons[2].size)
	for m in mats:
		for p: Array in [["feet", _stand], ["ways", _turned], ["at_a", _direction(_moons[0].at)], ["at_b", _direction(_moons[1].at)], ["at_c", _direction(_moons[2].at)], ["sizes", sizes], ["grown", _grown], ["thick", _thick], ["steps", steps], ["high_up", _tints[0]], ["low_down", _tints[1]], ["ice", _tints[2]], ["glow", _tints[3]],
				["moon_a", _tints[4]], ["moon_b", _tints[5]], ["moon_c", _tints[6]], ["hush", _hush], ["open", _open], ["ring", _ring], ["shake", _shake], ["joy", _joy], ["throb", _throb], ["clock", _time]]:
			m.set_shader_parameter(p[0], p[1])

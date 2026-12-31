extends Visual
## A ride over the sea at night, standing on a glider in the shape of a manta ray, below a moon that
## is not quite real. The glider rides on a wave of its own. Every stroke of the bass is another one:
## it appears at the horizon seconds before it is heard, rolls in and breaks ahead right on the beat;
## its spray flies past on both sides. Neon dolphins leap out of the water beside the deck, highest
## right on the beat. The moon answers the snare: for a moment its picture slips, row by row, and
## so does its reflection.
## Before a drop the sea lies down, and the wave below the glider gets higher and higher. It falls,
## and one plunges down into the trough, between walls of water; at the bottom the whole pod leaps.
## The deck lies where the real floor is. It lights up under each step, and leaning steers. A fist
## pulls the wave up, and letting go is a plunge of one's own. The moon cannot be taken, but it
## leans a little towards raised hands, and higher up it draws the water with it. A pinch calls the
## dolphins: one after the other leaps right over the listener's head, and it leaves glowing traces
## on the water.
## The horizon stays level and the deck never moves away from under the feet: whoever has firm
## ground to look at does not get sick. It is the sea that sinks and rises.

const REEF := 5.0  # metres ahead to where the waves break, as in water.gdshaderinc
const HIGH := 1.42  # metres from the water to the deck
const SPLASHES := 5  # as in spray.gdshader
const WAVES := 26  # as in water.gdshaderinc
const AHEAD := 8.0  # seconds from the horizon to the reef
const NEAREST := 0.24  # seconds between two waves
const TRACES := 14  # as in water.gdshaderinc
const FISH := 6  # as in spray.gdshader
const DROPS := 60  # the same
const FAR := 4.8  # metres from the listener to where a dolphin that leaps over them leaves the water
const ABOVE := 0.85  # metres its middle stays above the head
const AGAIN := 1.1  # seconds between two of them while the fingers stay together
const LENGTH := 2.2  # metres from nose to tail
const PLUNGE := 3.4  # seconds
const CLIMB := 11.0  # seconds before a drop in which the wave grows
const COLOURS: Array[Array] = [  # night, what glows, and what glows against it
	[Color(0.030, 0.060, 0.170), Color(0.10, 0.80, 1.00), Color(1.00, 0.16, 0.62)],
	[Color(0.095, 0.030, 0.165), Color(1.00, 0.24, 0.70), Color(0.20, 0.62, 1.00)],
	[Color(0.012, 0.085, 0.110), Color(0.12, 1.00, 0.66), Color(0.56, 0.30, 1.00)],
	[Color(0.085, 0.045, 0.105), Color(1.00, 0.56, 0.24), Color(0.36, 0.42, 1.00)],
]


class Wave:
	var left: float  # seconds until it breaks, negative afterwards
	var hard: float
	var great := false  # the one of a drop
	var sure := true
	var grown := 0.0  # it does not pop up
	var own := randf()


class Dolphin:
	var at := Vector2.ZERO  # its nose, seen from the listener
	var way := 0.0  # 0 is ahead
	var age := 0.0
	var air := 1.3  # seconds from the water to the water
	var high := 1.8
	var level := 0.0
	var own := randf()
	var number := 0
	var pace := 0.0  # metres per second across the deck, 0 for one that swims along


var _waves: Array[Wave] = []
var _dolphins: Array[Dolphin] = []
var _beat_ahead := 0  # up to which beat the dolphins are planned
var _alone := 0.0  # seconds without a leap
var _side := 1.0
var _ride := 1.5  # metres above the calm sea
var _rides := 0.0
var _coming := 99.0  # seconds to the next drop, as far as anyone knows
var _plunged := 99.0  # seconds since the wave was let go
var _lift := 0.0  # how high the hands have pulled it
var _by_hand: Array[float] = [0.0, 0.0]
var _holds: Array[bool] = [false, false]
var _palms: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _outward: Array[Vector3] = [Vector3.FORWARD, Vector3.FORWARD]  # from the head to the hand when it closed
var _pinched: Array[float] = [-1.0, -1.0]  # seconds since the last call, -1 with open fingers
var _calls: Array[Vector2] = []  # dolphins that were called: seconds until they come, from which side
var _moon_off := Vector2.ZERO  # where the hands have drawn it: to the side and up
var _traces: Array[Vector4] = []  # x, z, age, strength
var _next_trace := [0.0, 0.0]
var _last := Audio.beat_count
var _time := 0.0
var _hush := 0.0  # before the drop: 1 is the held breath
var _fell := Audio.drop
var _fall := 99.0  # seconds since the last one
var _hard := 0.0  # how hard it was
var _lit := 1.0  # the moon
var _large := 1.0
var _growing := 0.0
var _slip := 0.0  # how much its picture is out of joint
var _seed := 0.0
var _struck := 0.0  # the snare, as it was in the last frame
var _swell := 0.3
var _az := 0.0  # where the moon stands
var _el := 0.2
var _tide := 0.0
var _throb := 9.0  # how far the ring of the last beat has run over the deck
var _splashes: Array[Vector3] = []  # age, how hard, a number of its own
var _lean := 0.0
var _heading := 0.0
var _from := 0.0  # where the waves come from; it follows the moon
var _speed := 5.0  # metres per second
var _gone_by := Vector2.ZERO
var _thrust := 0.5
var _joy := 0.0
var _phase := 0.0
var _part := Audio.part
var _look := 0
var _since := 0.0
var _tints: Array[Color] = []
var _last_beat := 0


func build() -> void:
	room = true
	made_of = SOLIDS
	peaks = true
	roam = 1.5
	hand_light = 0.35
	lasting = ["_swell"]
	link("head.x").dead(0.10).span(-0.30, 0.30, -1.0, 1.0).smooth(0.9).back().to("_lean")
	_look = int(chance * 7.99) % COLOURS.size()
	_tints.assign(COLOURS[_look])
	_time = chance * 300.0
	_phase = chance * TAU
	mesh(ball(230.0), "sky", -10)
	mesh(once("water", _sea.bind(rich)), "sea")
	mesh(once("glider", _glider), "glider")
	mesh(once("drops", ribbons.bind((720 if rich else 240) + FISH * DROPS, 1)), "spray", 5)
	mesh(once("pod", _pod.bind(rich)), "dolphin")


func ahead() -> Dictionary:
	return {"water": _sea(rich), "pod": _pod(rich)}


## A manta ray of metal: horns at the nose, wings that sweep back and curl up at their tips. In the
## middle it is flat and wide enough to dance on.
static func _glider() -> ArrayMesh:
	const ACROSS := 120
	const ALONG := 26
	const HALF := 2.7
	var front := func(s: float) -> float:
		return -1.72 + 2.25 * pow(s, 1.55) - 0.30 * exp(-pow((s - 0.15) * 13.0, 2.0)) + 0.10 * exp(-pow(s * 14.0, 2.0))
	var back := func(s: float) -> float:
		return lerpf(1.18 - 0.42 * exp(-pow(s * 9.0, 2.0)) * -1.0 + 0.42 * s * s, front.call(s) + 0.05, smoothstep(0.72, 1.0, s))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [1.0, -1.0]:
		var first := 0 if side > 0.0 else (ACROSS + 1) * (ALONG + 1)
		for i in ACROSS + 1:
			var u := 2.0 * i / ACROSS - 1.0
			u = signf(u) * (0.45 * absf(u) + 0.55 * u * u)  # finer around the horns
			var s := absf(u)
			var a: float = front.call(s)
			var b: float = back.call(s)
			for k in ALONG + 1:
				var v := 0.5 - 0.5 * cos(PI * k / ALONG)
				var z := lerpf(a, b, v)
				var rim := minf(minf(z - a, b - z) * (0.72 if s > 0.2 else 0.95), (1.0 - s) * HALF * 0.55)
				var lift := 0.52 * pow(smoothstep(0.46, 1.05, s), 1.6)
				var y := lift - 0.05 * exp(-rim * 14.0)
				if side < 0.0:
					y = lift - 0.05 - 0.17 * (1.0 - s * s) * smoothstep(0.0, 0.45, rim)
				st.set_uv(Vector2(u, v))
				st.set_uv2(Vector2(rim, side))
				st.set_smooth_group(0 if side > 0.0 else 1)
				st.add_vertex(Vector3(u * HALF, y, z))
		for i in ACROSS:
			for k in ALONG:
				var n := first + i * (ALONG + 1) + k
				for c: int in [n, n + 1, n + ALONG + 1, n + 1, n + ALONG + 2, n + ALONG + 1]:
					st.add_index(c)
	st.generate_normals()
	return st.commit()


## Six dolphins, along z from the nose to the tail. COLOR.a says which one.
static func _pod(fine: bool) -> ArrayMesh:
	const HIGH_AT: Array[Vector3] = [  # from the nose, half its height, where the middle lies
		Vector3(0.0, 0.012, -0.040), Vector3(0.03, 0.030, -0.040), Vector3(0.09, 0.044, -0.036), Vector3(0.115, 0.085, -0.010), Vector3(0.17, 0.140, 0.004),
		Vector3(0.28, 0.190, 0.0), Vector3(0.40, 0.205, 0.0), Vector3(0.54, 0.180, 0.0), Vector3(0.70, 0.112, 0.010), Vector3(0.84, 0.058, 0.014), Vector3(0.95, 0.032, 0.014), Vector3(1.0, 0.006, 0.014)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := 34 if fine else 20
	var around := 18 if fine else 10
	var form := func(x: float) -> Vector2:
		var k := 0
		while k < HIGH_AT.size() - 2 and HIGH_AT[k + 1].x < x:
			k += 1
		var a := HIGH_AT[k]
		var b := HIGH_AT[k + 1]
		var t := smoothstep(0.0, 1.0, (x - a.x) / (b.x - a.x)) * 0.35 + (x - a.x) / (b.x - a.x) * 0.65
		return Vector2(lerpf(a.y, b.y, t), lerpf(a.z, b.z, t))
	var fin := func(who: int, corner: Vector3, front: Array, rear: Array, group: int) -> void:
		# Between two curves that meet at the tip; the first and the last point of each are given with one between.
		const PARTS := 9
		var points: Array[Array] = []
		for i in PARTS + 1:
			var t := float(i) / PARTS
			var a: Vector3 = (front[0] as Vector3).lerp(front[1], t).lerp((front[1] as Vector3).lerp(front[2], t), t)
			var b: Vector3 = (rear[0] as Vector3).lerp(rear[1], t).lerp((rear[1] as Vector3).lerp(rear[2], t), t)
			points.append([corner + a, corner + b])
		for i in PARTS:
			for k in 4:
				for c: Array in [[i, k], [i + 1, k], [i, k + 1], [i, k + 1], [i + 1, k], [i + 1, k + 1]]:
					var a: Vector3 = points[c[0]][0]
					var b: Vector3 = points[c[0]][1]
					var t: float = c[1] / 4.0
					st.set_smooth_group(group)
					st.set_color(Color(0, 0, 0, who / 8.0))
					st.set_uv(Vector2(0.5, 0.0))
					st.set_uv2(Vector2(minf(minf(t, 1.0 - t) * a.distance_to(b), 1.0), 1.0))
					st.add_vertex(a.lerp(b, t))
	for who in FISH:
		for y in along:
			for x in around:
				for c: Array in [[x, y], [x, y + 1], [x + 1, y], [x + 1, y], [x, y + 1], [x + 1, y + 1]]:
					var s := float(c[1]) / along
					var f: Vector2 = form.call(s)
					var a: float = c[0] * TAU / around
					st.set_smooth_group(who * 10)
					st.set_color(Color(0, 0, 0, who / 8.0))
					st.set_uv(Vector2(s, cos(a)))
					st.set_uv2(Vector2(1.0, 0.0))
					st.add_vertex(Vector3(sin(a) * f.x * (0.86 - 0.35 * smoothstep(0.6, 0.95, s)), cos(a) * f.x + f.y, s * LENGTH))
		fin.call(who, Vector3(0, 0.17, 0), [Vector3(0, 0, 0.86), Vector3(0, 0.22, 1.02), Vector3(0, 0.27, 1.34)], [Vector3(0, -0.02, 1.26), Vector3(0, 0.08, 1.18), Vector3(0, 0.27, 1.34)], who * 10 + 1)
		for side: float in [-1.0, 1.0]:
			fin.call(who, Vector3(side * 0.13, -0.09, 0), [Vector3(0, 0, 0.56), Vector3(side * 0.24, -0.10, 0.64), Vector3(side * 0.33, -0.20, 0.96)],
				[Vector3(0, 0, 0.74), Vector3(side * 0.12, -0.07, 0.78), Vector3(side * 0.33, -0.20, 0.96)], who * 10 + 2 + int(side))
			fin.call(who, Vector3(0, 0.014, 0), [Vector3(0, 0, 1.98), Vector3(side * 0.22, 0, 2.02), Vector3(side * 0.40, 0, 2.34)],
				[Vector3(0, 0, 2.20), Vector3(side * 0.16, 0, 2.12), Vector3(side * 0.40, 0, 2.34)], who * 10 + 5 + int(side))
	st.generate_normals()
	st.index()
	return st.commit()


## Rings around the listener, close together near them and wide far out: x is the angle, y the distance.
static func _sea(fine: bool) -> ArrayMesh:
	var across := 420 if fine else 160
	var out := 330 if fine else 130
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	v.resize((across + 1) * (out + 1))
	idx.resize(across * out * 6)
	var n := 0
	for y in out + 1:
		var r := 0.35 * pow(620.0, float(y - 1) / (out - 1)) if y > 0 else 0.0  # up to 217 m
		for x in across + 1:
			var w := TAU * x / across
			v[n] = Vector3(sin(w) * r, 0.0, -cos(w) * r)
			n += 1
	n = 0
	for y in out:
		for x in across:
			var a := y * (across + 1) + x
			for i: int in [a, a + 1, a + across + 1, a + 1, a + across + 2, a + across + 1]:
				idx[n] = i
				n += 1
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func step(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_breathe(dt)
	_climb(dt)
	_listen(dt)
	_leap(dt)
	_slide(dt)
	_paint(dt)


func _breathe(dt: float) -> void:
	var much := 0.6 if gentle else 1.0
	var ease := 0.5 if Audio.tension > _hush else (0.35 if Audio.drop > 0.1 else 1.6)
	_hush = lerpf(_hush, Audio.tension, 1.0 - exp(-dt / ease))
	_fall += dt
	if Audio.drop > _fell + 0.05:
		_fall = 0.0
		_hard = Audio.drop
		_slip = 1.0
		_seed = fmod(_seed + 1.0, 512.0)
		if _ride < 4.0:  # it came without a warning: up first, then down
			_rides = 6.0 * much
		_plunged = 0.0
	_fell = Audio.drop
	_time += dt * lerpf(1.0, 0.12, _hush)
	_swell = lerpf(_swell, Audio.energy, 1.0 - exp(-dt / 3.0))
	# It goes out slowly and comes back at once, but softly enough not to be a flash.
	var want := 1.0 - 0.6 * smoothstep(0.22, 0.8, _hush)
	_lit = lerpf(_lit, want, 1.0 - exp(-dt / (0.22 if want > _lit else 0.5)))
	var size := 1.0 + 1.5 * much * _hard * exp(-_fall / 9.0) * smoothstep(0.0, 0.1, _fall) - 0.25 * _hush
	_growing += ((size - _large) * 40.0 - _growing * 9.0) * dt
	_large = clampf(_large + _growing * dt, 0.5, 3.0)
	_phase += dt * 0.02


## How high the glider rides. It climbs unhurried and falls like something that falls.
func _climb(dt: float) -> void:
	var much := 0.4 if gentle else 1.0
	_plunged += dt
	var pulled := maxf(_by_hand[0], _by_hand[1])
	if pulled < _lift - 2.0 and not _holds[0] and not _holds[1]:  # let go
		_plunged = 0.0
		_lift = 0.0
	_lift = lerpf(_lift, pulled, 1.0 - exp(-dt / 0.25))
	var goal := 1.0 + 1.7 * _swell + 0.3 * sin(_time * 0.6)
	var stiff := 1.3
	var slack := 1.0
	if _plunged < PLUNGE:
		goal *= 0.7
		stiff = 1.15
		slack = 0.28
	else:
		var near := clampf(1.0 - _coming / CLIMB, 0.0, 1.0)
		goal += (10.5 * maxf(0.6 * smoothstep(0.05, 1.0, _hush), near * near * 0.75 + near * 0.35) + _lift) * much
	var before := _rides
	_rides += ((goal - _ride) * stiff * stiff - 2.0 * slack * stiff * _rides) * dt
	_ride = clampf(_ride + _rides * dt, -2.3, 14.0)
	if before < -2.5 * much and _rides * before < 0.0 or before < -2.5 * much and _ride <= -2.29:  # down there
		_rides = maxf(_rides, 0.0)
		_splashes.push_front(Vector3(0.0, 2.4 * much, randf()))
	mats[1].set_shader_parameter("ride", _ride)


## The height of the ridden wave, as in water.gdshaderinc.
func _rise(p: Vector2) -> float:
	var up := maxf(_ride, 0.0)
	var far := p.length()
	var long := 5.0 + 1.7 * up
	var a := -p.y - 0.22 * (sqrt(p.x * p.x + 16.0) - 4.0) + 0.6 * sin(p.x * 0.31 + _time * 0.3) * smoothstep(3.0, 7.0, far)
	var body := (1.0 - smoothstep(1.9, 1.9 + long, a)) * smoothstep(-8.0 - 1.2 * long, -6.5, a)
	return (_ride * body + up * 0.30 * exp(-pow((a + 5.0) / 2.2, 2.0)) * smoothstep(3.0, 5.5, far)) * (0.35 + 0.65 * exp(-p.x * p.x * 0.0005))


# --- The dolphins

func _leap(dt: float) -> void:
	_alone += dt
	for d in _dolphins:
		if d.pace > 0.0 and d.age < d.air and d.age + dt >= d.air:
			_mark(d.at)
		d.age += dt
		var ahead_of := Vector2(sin(d.way), -cos(d.way))
		if d.pace > 0.0:
			d.at += ahead_of * d.pace * dt
		else:
			d.at = (d.at + ahead_of * 2.2 * dt).rotated(-_lean * 0.13 * (0.45 if gentle else 1.0) * dt)
		d.level = Body.ground - HIGH + 0.45 * _tide - _ride + _rise(d.at + Vector2(-sin(d.way), cos(d.way))) - 0.1
	_dolphins = _dolphins.filter(func(d: Dolphin) -> bool: return d.age < d.air + (1.4 if d.pace > 0.0 else LENGTH / 5.0))  # its splash outlasts it
	var bottom := _splashes.size() > 0 and _splashes[0].x == 0.0 and _plunged > 0.3 and _plunged < PLUNGE
	if bottom:  # the whole pod
		for i in FISH:
			_jump(Vector2((3.3 + 1.5 * (i / 2)) * (1.0 if i % 2 else -1.0), -0.6 - 1.9 * (i / 2)), randf_range(2.2, 3.0), -0.10 * (i / 2))
	_come(dt)
	# The top of a leap falls on a beat, so it begins half its time before.
	const AIR := 1.3
	var period := maxf(Audio.clock.period, 0.25)
	var beat := floori(Audio.clock.position + AIR * 0.5 / period)
	if Audio.clock.confidence > 0.4 and Audio.sounding():
		if beat != _beat_ahead and _hush < 0.35 and _plunged > PLUNGE * 0.7 and _calls.is_empty():
			var bar := posmod(beat, 16)
			if bar % 8 < 1 + int(_swell > 0.25) + int(_swell > 0.5 or _joy > 0.5):
				if bar % 8 == 0:
					_side = -_side
				_jump(Vector2(_side * randf_range(3.0, 5.0), randf_range(-3.6, -0.8)), randf_range(1.3, 2.1))
		_beat_ahead = beat
	elif _alone > 7.0:
		_side = -_side
		_jump(Vector2(_side * randf_range(3.0, 5.0), randf_range(-3.6, -0.8)), randf_range(1.2, 1.8))
	var fish := PackedVector4Array()
	var leaps := PackedVector4Array()
	fish.resize(FISH)
	leaps.resize(FISH)
	var paces := PackedVector2Array()
	paces.resize(FISH)
	for d in _dolphins:
		paces[d.number] = Vector2(d.pace if d.pace > 0.0 else _speed + 2.2, float(d.pace > 0.0))
		fish[d.number] = Vector4(d.at.x, d.at.y, d.way, d.level)
		leaps[d.number] = Vector4(d.age, d.air, d.high, d.own)
	for m: ShaderMaterial in [mats[3], mats[4]]:
		m.set_shader_parameter("fish", fish)
		m.set_shader_parameter("leaps", leaps)
		m.set_shader_parameter("paces", paces)
	mats[4].set_shader_parameter("throb", _throb)


## Those that were called leap over the listener: out of the water at the side they look to, right
## above the head, and in again behind them. The wave carries the glider, so the water beside it is
## as high as below it.
func _come(dt: float) -> void:
	for i in 2:
		var on: bool = _there(i) and GpuSim.hands[i].grab > 0.5 and not _holds[i]
		if not on:
			_pinched[i] = -1.0
			continue
		if _pinched[i] < 0.0 or _pinched[i] > AGAIN:
			var side := -1.0 if i == 0 else 1.0
			_calls.append(Vector2(0.0, side))
			if _pinched[i] < 0.0:  # a pinch calls two, from both sides
				_calls.append(Vector2(0.62, -side))
			_pinched[i] = 0.0
		_pinched[i] += dt
	for i in _calls.size():
		_calls[i].x -= dt
	while _calls.size() > 4:
		_calls.pop_back()
	if _calls.is_empty() or _calls[0].x > 0.0:
		return
	var head: Vector3 = Body.read("head.place") if Body.on("head.place") else Vector3.ZERO
	var looks: Vector3 = Body.read("head.looks") if Body.on("head.looks") else Vector3.FORWARD
	var face := atan2(looks.x, -looks.z) if Vector2(looks.x, looks.z).length() > 0.2 else 0.0
	var from := face + _calls[0].y * randf_range(0.95, 1.25)
	var high := HIGH - 0.45 * _tide + 0.1 + head.y - Body.ground + ABOVE + (0.5 if gentle else 0.0)
	var d := _jump(Vector2(head.x, head.z) + Vector2(sin(from), -cos(from)) * FAR + Vector2(sin(face), -cos(face)) * 0.3, high)
	if d == null:
		return  # all of them are in the air; the call stands
	_calls.pop_front()
	d.way = from + PI
	d.pace = 2.0 * FAR / d.air
	_mark(d.at)


func _mark(at: Vector2) -> void:
	var on := _on_water(at)
	_traces.append(Vector4(on.x, on.y, 0.0, 1.0))


func _jump(at: Vector2, high: float, late := 0.0) -> Dolphin:
	for number in FISH:
		if not _dolphins.any(func(o: Dolphin) -> bool: return o.number == number):
			var d := Dolphin.new()
			d.number = number
			d.at = at
			d.way = randf_range(-0.22, 0.22) + 0.12 * signf(at.x)
			d.high = high
			d.air = 1.3 * sqrt(high / 1.8)
			d.age = late
			_dolphins.append(d)
			_alone = 0.0
			return d
	return null


# --- The hands

func _there(hand: int) -> bool:
	return GpuSim.hands.size() > hand and GpuSim.hands[hand].on > 0.0 and host.leading(self)


func _way_of(hand: int) -> Vector3:
	return ((GpuSim.hands[hand].to as Vector3) - (GpuSim.hands[hand].from as Vector3)).normalized()


func _moon_way() -> Vector3:
	return Vector3(sin(_az) * cos(_el), sin(_el), -cos(_az) * cos(_el))


## A fist takes the water, wherever it is. Only above the head there is none.
func catch(hand: int) -> bool:
	if not _there(hand) or _way_of(hand).y > 0.6:
		return false
	_holds[hand] = true
	_palms[hand] = GpuSim.hands[hand].from
	var out: Vector3 = _palms[hand] - global_position - (Body.read("head.place") as Vector3)
	out.y = 0.0
	_outward[hand] = out.normalized() if out.length() > 0.1 else Vector3(_way_of(hand).x, 0, _way_of(hand).z).normalized()
	return true


func holding(hand: int) -> bool:
	return _holds[hand]


func _handle(dt: float) -> void:
	for i in 2:
		if not _holds[i]:
			_by_hand[i] = 0.0
			continue
		if not _there(i) or not host.grips[i]:
			_holds[i] = false
			host.plopped.emit(i)
			continue
		var by: Vector3 = (GpuSim.hands[i].from as Vector3) - _palms[i]
		_by_hand[i] = clampf((by.y - by.dot(_outward[i]) * 0.7) * 16.0, 0.0, 9.0)  # up, or towards oneself


## The moon leans towards raised hands, slowly and never far.
func _draw_moon(dt: float) -> void:
	var want := Vector2.ZERO
	var many := 0.0
	for side: String in ["left", "right"]:
		var up: float = Body.read(side + ".raised")
		var at: Vector3 = Body.read(side + ".at")
		if up < 0.01 or Vector2(at.x, at.z).length() < 0.12:
			continue
		var beside := wrapf(atan2(at.x, -at.z) - _az + _moon_off.x, -PI, PI)
		want += Vector2(clampf(beside, -1.0, 1.0) * 0.24 * smoothstep(2.4, 1.3, absf(beside)), clampf((at.y + 0.22) * 0.55, -0.06, 0.30)) * up
		many += up
	_moon_off = _moon_off.lerp(want / maxf(many, 1.0), 1.0 - exp(-dt / 1.4))


## What the score knows of the bass becomes waves. Without it the beat itself is followed.
func _listen(dt: float) -> void:
	var now := Audio.clock.time + Audio.offset
	for w in _waves:
		w.left -= dt
		w.sure = w.left <= 0.0
	var known := Audio.source != Audio.Source.SYNTH and Audio.score.until > now + 1.0 and Audio.sounding()
	var beat := maxf(Audio.clock.period, 0.25)
	_coming = 99.0
	if known:
		for e: Vector3 in Audio.score.events:
			var left := e.x - now
			if left > AHEAD:
				break
			var what := int(e.y)
			var off := absf(wrapf(Audio.clock.position + left / beat, -0.5, 0.5)) * beat
			if left > 0.0 and (what == Score.KICK or what == Score.THUMP and off < 0.05 and Audio.clock.confidence > 0.4):
				_expect(left, e.z)
		var fall: float = Audio.score.coming(Score.DROP, now)
		_coming = fall
		if fall < AHEAD:
			_expect(fall, 1.0, true)
	elif Audio.clock.confidence > 0.4 and (Audio.sounding() or Audio.source == Audio.Source.SYNTH):
		var left := (1.0 - fposmod(Audio.clock.position, 1.0)) * beat
		while left < AHEAD:
			_expect(left, 0.8)
			left += beat
	elif Audio.beat_count != _last:  # it can only be seen once it is there
		_expect(0.35, 0.8)
	_last = Audio.beat_count
	for w in _waves:
		w.grown = move_toward(w.grown, 1.0 if w.sure else 0.0, dt / (1.2 if w.sure else 0.6))
	_waves = _waves.filter(func(w: Wave) -> bool: return w.left > -5.0 and (w.sure or w.grown > 0.0))


func _expect(left: float, hard: float, great := false) -> void:
	for w in _waves:
		if absf(w.left - left) < (0.4 if great and not w.great else NEAREST * 0.5) and (great or not w.great or absf(w.left - left) < 0.1):
			w.left = lerpf(w.left, left, 0.2) if not great or w.great else left
			w.sure = true
			w.great = w.great or great
			return
		if absf(w.left - left) < NEAREST:
			return
	if _waves.size() >= WAVES:
		return
	var w := Wave.new()
	w.left = left
	w.hard = hard
	w.great = great
	_waves.append(w)


## Metres from the listener to a wave that breaks in so many seconds. Far out they race.
static func _way(left: float) -> float:
	return REEF + 8.0 * left + (1.5 * left * left if left > 0.0 else 0.0)


func _slide(dt: float) -> void:
	_slip *= exp(-dt / (0.35 if _fall < 3.0 else 0.13))
	# A stroke of the snare shifts the picture. Nothing gets brighter by that.
	if Audio.snare > _struck + 0.15 and _hush < 0.5:
		_slip = maxf(_slip, 0.25 + 0.45 * Audio.snare)
		_seed = fmod(_seed + 1.0, 512.0)
	_struck = Audio.snare
	var shaken := smoothstep(0.08, 0.35, _hush) * (1.0 - smoothstep(0.7, 1.0, _hush)) * 0.55
	if shaken > 0.05 and fmod(_time * 9.0, 1.0) < 0.15:  # it struggles before it goes out
		_slip = maxf(_slip, shaken)
		_seed = fmod(_seed + 1.0, 512.0)
	_since += dt
	if Audio.part != _part and _since > 24.0:
		_part = Audio.part
		_since = 0.0
		_look = (_look + 1) % COLOURS.size()
	for i in 3:
		_tints[i] = _tints[i].lerp(COLOURS[_look][i], 1.0 - exp(-dt / 5.0))


## The hands hold the moon, not the sea: the horizon never tilts.
func turned(delta: float) -> void:
	var dt := minf(delta, 0.05)
	var to := grab * Vector3(0, sin(0.21), -cos(0.21)).rotated(Vector3.UP, _heading)
	_el = clampf(asin(clampf(to.y, -1.0, 1.0)), 0.07, 1.15)
	if Vector2(to.x, to.z).length() > 0.15:
		_az = atan2(to.x, -to.z)
	_az = wrapf(_az + _moon_off.x, -PI, PI)
	_el = clampf(_el + _moon_off.y, 0.04, 1.3)
	_handle(dt)
	_draw_moon(dt)
	_tide = lerpf(_tide, smoothstep(0.21, 1.1, _el), 1.0 - exp(-dt / 2.0))
	var moon := _moon_way()
	for m in mats:
		m.set_shader_parameter("moon", moon)
	_from += wrapf(_az - _from, -PI, PI) * (1.0 - exp(-dt / 2.0))
	var water := Body.ground - HIGH + 0.45 * _tide
	(get_child(1) as Node3D).position.y = water - _ride
	var deck := get_child(2) as Node3D
	deck.position.y = Body.ground
	deck.basis = Basis(Vector3.BACK, -0.09 * _lean)
	mats[1].set_shader_parameter("from", _from)
	mats[3].set_shader_parameter("from", _from)
	mats[3].set_shader_parameter("sea_level", water)
	_trace(dt, water)
	_walk(dt)
	_fly(dt)


## Where the light of a hand touches the water it goes on glowing for a while.
func _trace(dt: float, water: float) -> void:
	for i in _traces.size():
		_traces[i].z += dt
	for i in 2:
		var l := host.lamps[i]
		_next_trace[i] -= dt
		if l.w > 0.12 and l.y < -0.06 and _next_trace[i] <= 0.0 and host.leading(self):
			var far := water / l.y
			for k in 40:  # the wave falls away from the glider
				var p := Vector2(l.x, l.z) * far
				if l.y * far <= water - _ride + _rise(p):
					break
				far *= 1.06
			var at := Vector2(l.x, l.z) * far
			at = _on_water(at)
			var same := _traces.any(func(t: Vector4) -> bool: return t.z < 0.6 and Vector2(t.x, t.y).distance_to(at) < 0.5)
			if at.length() < 40.0 and not same:
				_traces.append(Vector4(at.x, at.y, 0.0, l.w))
				_next_trace[i] = 0.09
	while _traces.size() > TRACES or not _traces.is_empty() and _traces[0].z > 4.0:
		_traces.pop_front()


func _on_water(p: Vector2) -> Vector2:
	return Vector2(p.x * cos(_heading) - p.y * sin(_heading), p.x * sin(_heading) + p.y * cos(_heading)) + _gone_by


## It glides on while the breath is held and shoots ahead when the drop falls. Whoever leans turns,
## unhurried, for the whole world turns around them.
func _fly(dt: float) -> void:
	var much := 0.45 if gentle else 1.0
	var want := (3.6 + 3.2 * _swell) * (1.0 - 0.65 * _hush) + 4.5 * _hard * exp(-_fall / 4.0)
	_speed = lerpf(_speed, want * much, 1.0 - exp(-dt / 0.9))
	_thrust = lerpf(_thrust, (0.35 + 0.5 * Audio.calm) * (1.0 - 0.8 * _hush) + 0.9 * _hard * exp(-_fall / 3.0), 1.0 - exp(-dt / 0.4))
	_heading = wrapf(_heading + _lean * 0.13 * much * dt, -PI, PI)
	_gone_by += Vector2(sin(_heading), -cos(_heading)) * _speed * dt
	if _gone_by.length() > 400.0:  # noise gets coarse far out
		for i in _traces.size():
			_traces[i] -= Vector4(_gone_by.x, _gone_by.y, 0, 0)
		_gone_by = Vector2.ZERO
	for m in [mats[1], mats[3]]:
		m.set_shader_parameter("heading", _heading)
		m.set_shader_parameter("gone_by", _gone_by)
		m.set_shader_parameter("speed", _speed)
	for m in mats.slice(1):
		m.set_shader_parameter("thrust", _thrust)


## Steps light up on the deck, and whoever dances sends a ring over it with every beat.
func _walk(dt: float) -> void:
	_joy = lerpf(_joy, smoothstep(0.15, 0.7, Body.groove), 1.0 - exp(-dt / 1.5))
	_throb += dt * 4.5
	if Audio.beat_count != _last_beat:
		_last_beat = Audio.beat_count
		_throb = 0.0
	mats[2].set_shader_parameter("steps", Body.steps)
	mats[2].set_shader_parameter("throb", _throb)
	mats[2].set_shader_parameter("joy", _joy)


func _paint(dt: float) -> void:
	var much := 0.55 if gentle else 1.0
	var out := PackedVector4Array()
	for i in _splashes.size():
		_splashes[i].x += dt
	for w in _waves:
		if w.left <= 0.0 and w.left > -dt * 1.5 and w.grown > 0.3:
			_splashes.push_front(Vector3(0.0, (2.2 if w.great else 0.4 + 0.7 * w.hard * _swell) * (1.0 - _hush if not w.great else 1.0), randf()))
		var rest := (1.0 - 0.92 * smoothstep(0.1, 0.8, _hush)) if not w.great else 1.0
		var high := (0.30 + 0.60 * w.hard) * (0.55 + 0.75 * _swell) * rest * (1.0 + 0.5 * exp(-_fall / 5.0) * _hard)
		if w.great:
			high = 1.4
		out.append(Vector4(_way(w.left), high * much * smoothstep(0.0, 1.0, w.grown), w.left, w.own))
	while out.size() < WAVES:
		out.append(Vector4.ZERO)
	var traces := PackedVector4Array(_traces)
	traces.resize(TRACES)
	for m in mats:
		for p: Array in [["night", _tints[0]], ["glow", _tints[1]], ["spark", _tints[2]], ["lit", _lit], ["large", 0.135 * _large],
				["slip", _slip], ["seed", _seed], ["phase", _phase], ["clock", _time], ["hush", _hush],
				["torn", exp(-_fall / 4.0) * _hard]]:
			m.set_shader_parameter(p[0], p[1])
	_splashes.resize(mini(_splashes.size(), SPLASHES))
	var fly := PackedVector4Array()
	for s in _splashes:
		fly.append(Vector4(s.x, s.y, s.z, 0.0))
	while fly.size() < SPLASHES:
		fly.append(Vector4(9.0, 0.0, 0.0, 0.0))
	mats[3].set_shader_parameter("splashes", fly)
	mats[1].set_shader_parameter("waves", out)
	mats[1].set_shader_parameter("many", mini(_waves.size(), WAVES))
	mats[1].set_shader_parameter("traces", traces)
	mats[1].set_shader_parameter("swell", (0.35 + 0.9 * _swell) * (1.0 - 0.85 * _hush))

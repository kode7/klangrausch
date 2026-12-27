extends Visual
## A flight over the sea at night, standing on a glider in the shape of a manta ray, below a moon
## that is not quite real. Every stroke of the bass is a wave: it appears at the horizon seconds
## before it is heard, rolls in and breaks ahead right on the beat; its spray flies past on both
## sides. The moon answers the snare: for a moment its picture slips, row by row, and so does its
## reflection. Before a drop the sea lies down and the moon goes out. One great wave comes through
## the dark, and when it breaks the drop falls, the moon is back, far larger, and the way leads
## between two walls of water.
## The deck lies where the real floor is. It lights up under each step, and leaning steers. A grip
## takes the moon, and lifted higher it draws the water up with it. The light of a hand leaves
## glowing traces on the water.
## The horizon stays level and the deck never moves away from under the feet: whoever has firm
## ground to look at does not get sick.

const REEF := 5.0  # metres ahead to where the waves break, as in water.gdshaderinc
const HIGH := 1.42  # metres from the water to the deck
const SPLASHES := 5  # as in spray.gdshader
const WAVES := 26  # as in water.gdshaderinc
const AHEAD := 8.0  # seconds from the horizon to the reef
const NEAREST := 0.24  # seconds between two waves
const TRACES := 14  # as in water.gdshaderinc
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


var _waves: Array[Wave] = []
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
	mesh(once("drops", ribbons.bind(720 if rich else 240, 1)), "spray", 5)


func ahead() -> Dictionary:
	return {"water": _sea(rich)}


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
	_listen(dt)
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
	_fell = Audio.drop
	_time += dt * lerpf(1.0, 0.12, _hush)
	_swell = lerpf(_swell, Audio.energy, 1.0 - exp(-dt / 3.0))
	# It goes out slowly and comes back at once, but softly enough not to be a flash.
	var want := 1.0 - smoothstep(0.22, 0.55, _hush)
	_lit = lerpf(_lit, want, 1.0 - exp(-dt / (0.22 if want > _lit else 0.5)))
	var size := 1.0 + 1.5 * much * _hard * exp(-_fall / 9.0) * smoothstep(0.0, 0.1, _fall) - 0.25 * _hush
	_growing += ((size - _large) * 40.0 - _growing * 9.0) * dt
	_large = clampf(_large + _growing * dt, 0.5, 3.0)
	_phase += dt * 0.02


## What the score knows of the bass becomes waves. Without it the beat itself is followed.
func _listen(dt: float) -> void:
	var now := Audio.clock.time + Audio.offset
	for w in _waves:
		w.left -= dt
		w.sure = w.left <= 0.0
	var known := Audio.source != Audio.Source.SYNTH and Audio.score.until > now + 1.0 and Audio.sounding()
	var beat := maxf(Audio.clock.period, 0.25)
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
	_tide = lerpf(_tide, smoothstep(0.21, 1.1, _el), 1.0 - exp(-dt / 2.0))
	var moon := Vector3(sin(_az) * cos(_el), sin(_el), -cos(_az) * cos(_el))
	for m in mats:
		m.set_shader_parameter("moon", moon)
	_from += wrapf(_az - _from, -PI, PI) * (1.0 - exp(-dt / 2.0))
	var water := Body.ground - HIGH + 0.45 * _tide
	(get_child(1) as Node3D).position.y = water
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
			high = 3.0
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

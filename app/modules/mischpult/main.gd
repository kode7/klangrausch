extends Visual
## A round studio in which every wall is a piece of equipment: loudspeakers, banks of knobs, faders,
## meters, pads. They never stay what they are: with the bars one kind melts into the next, knobs
## sink and a loudspeaker opens where they were. How far a piece stands out of the wall is how
## loud its part of the music is, low on the left and high on the right.
## The listener stands inside a curved desk, one fader for each part, moved by the music as if by
## motors. A bare hand pushes them, a grip takes one from afar. What is pushed up grows out of the
## wall, what is pulled down goes flat and dark, until the motors take over again.
## Before a drop all faders run down and the walls close in. When it falls everything flies apart
## and comes together as another studio.

const CHANNELS := 16  # as in desk.gdshaderinc
const EACH := TAU / 24.0  # the angle a channel takes up; the desk is open at the back
const NEAR := 0.90  # metres from the middle of the desk to where the faders are closed ..
const TRAVEL := 0.30  # .. and from there to where they are open
const DESK := 0.93  # metres above the floor
const RINGS := 7
const STAYS := 7.0  # seconds before the motors take a fader back
const COLOURS: Array[Array] = [  # the housing, what is dark on it, two lamps, the light from above
	[Color(0.84, 0.85, 0.87), Color(0.060, 0.062, 0.072), Color(1.00, 0.36, 0.06), Color(0.10, 0.85, 0.80), Color(1.00, 0.98, 0.95)],
	[Color(0.46, 0.48, 0.56), Color(0.045, 0.048, 0.060), Color(0.05, 0.80, 1.00), Color(1.00, 0.10, 0.52), Color(0.70, 0.82, 1.00)],
	[Color(0.70, 0.72, 0.90), Color(0.070, 0.056, 0.11), Color(1.00, 0.12, 0.36), Color(0.62, 1.00, 0.20), Color(0.92, 0.88, 1.00)],
	[Color(0.80, 0.74, 0.56), Color(0.075, 0.055, 0.040), Color(1.00, 0.20, 0.08), Color(0.10, 0.72, 0.62), Color(1.00, 0.88, 0.66)],
]

var _level := PackedFloat32Array()  # what each fader shows
var _user := PackedFloat32Array()  # where a hand has put it
var _stay := PackedFloat32Array()  # seconds that lasts
var _gain := PackedFloat32Array()  # what that does to the wall
var _held: Array[int] = [-1, -1]
var _aim := PackedFloat32Array()
var _at := Vector2.ZERO  # the desk comes along with whoever dances
var _bars := 0.0  # runs on with the music, 1 for four beats
var _rings: Array[Vector2] = []
var _struck := 0.0
var _hush := 0.0
var _fell := Audio.drop
var _fall := 99.0
var _hard := 0.0
var _open := 0.0
var _rise := 0.0
var _spread := 0.5
var _joy := 0.0
var _part := Audio.part
var _since := 0.0
var _look := 0
var _tints: Array[Color] = []
var _time := 0.0
var _turn := 0.0


func _init() -> void:
	peaks = true


func ahead() -> Dictionary:
	return {"wall": _wall(), "desk": _desk(), "caps": _caps()}


func build() -> void:
	hand_light = 0.3
	roam = 1.6
	lasting = ["_bars"]
	_look = int(chance * 7.99) % COLOURS.size()
	_tints.assign(COLOURS[_look])
	_time = chance * 200.0
	_bars = floorf(chance * 40.0)
	_level.resize(CHANNELS)
	_level.fill(0.2)
	_user = _level.duplicate()
	_stay.resize(CHANNELS)
	_stay.fill(0.0)
	_gain.resize(CHANNELS)
	_gain.fill(1.0)
	_aim.resize(CHANNELS)
	_aim.fill(0.0)
	mesh(ball(60.0), "sky", -10)
	mesh(once("wall", _wall), "wall")
	mesh(once("floor", _floor), "floor")
	mesh(once("desk", _desk), "desk")
	mesh(once("caps", _caps), "caps")


# --- Shapes

## The wall is a grid of 48 by 9 fields. Squares of three, two and one of them are laid in it like
## bricks; each becomes a box whose front the shader fills. uv: where its middle is, in fields; uv2:
## its size; color: numbers of its own.
static func _wall() -> ArrayMesh:
	const ACROSS := 48
	const UP := 9
	var luck := RandomNumberGenerator.new()
	luck.seed = 11
	var full := {}
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var own := PackedColorArray()
	var idx := PackedInt32Array()
	var sizes: Array[Vector2i] = [Vector2i(3, 3), Vector2i(2, 2), Vector2i(4, 2), Vector2i(2, 1), Vector2i(1, 2), Vector2i(3, 1), Vector2i(1, 1)]
	for try in sizes.size():
		var s := sizes[try]
		var tries: int = [34, 210, 120, 260, 200, 90, 0][try]
		var spots: Array[Vector2i] = []
		if tries > 0:
			for i in tries:
				spots.append(Vector2i(luck.randi_range(0, ACROSS - 1), luck.randi_range(0, UP - s.y)))
		else:
			for x in ACROSS:
				for y in UP:
					spots.append(Vector2i(x, y))
		for at in spots:
			var free := true
			for x in s.x:
				for y in s.y:
					free = free and not full.has(Vector2i((at.x + x) % ACROSS, at.y + y))
			if not free:
				continue
			for x in s.x:
				for y in s.y:
					full[Vector2i((at.x + x) % ACROSS, at.y + y)] = true
			var base := v.size()
			var c := Color(luck.randf(), luck.randf(), luck.randf(), luck.randf())
			for ring in 4:  # the front, its worn edge, the back end
				for k in 4:
					v.append(Vector3([-1, 1, 1, -1][k], [-1, -1, 1, 1][k], ring))
					uv.append(Vector2(at.x + s.x * 0.5, at.y + s.y * 0.5))
					uv2.append(Vector2(s))
					own.append(c)
			idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
			for ring: int in [0, 2]:
				for k in 4:
					var l := (k + 1) % 4
					var a := base + ring * 4
					idx.append_array([a + k, a + 4 + k, a + l, a + l, a + 4 + k, a + 4 + l])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = own
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func _floor() -> PlaneMesh:
	var p := PlaneMesh.new()
	p.size = Vector2(24, 24)
	return p


## Two thirds of a ring, with rounded edges.
static func _desk() -> ArrayMesh:
	const AROUND := 128
	var cut: Array[Vector2] = [Vector2(0.93, -0.16), Vector2(0.850, -0.075), Vector2(0.838, -0.05), Vector2(0.838, -0.022), Vector2(0.845, -0.006), Vector2(0.860, 0.0),
		Vector2(1.300, 0.0), Vector2(1.312, 0.004), Vector2(1.42, 0.135), Vector2(1.436, 0.140), Vector2(1.452, 0.132), Vector2(1.455, 0.115), Vector2(1.43, -0.06), Vector2(1.30, -0.17), Vector2(0.93, -0.16)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := EACH * CHANNELS * 0.5 + 0.03
	for k in cut.size() - 1:
		var flat := (cut[k + 1] - cut[k]).orthogonal().normalized()  # looks outwards all around the cut
		for i in AROUND:
			var a := lerpf(-half, half, float(i) / AROUND)
			var b := lerpf(-half, half, float(i + 1) / AROUND)
			for c: Array in [[a, cut[k]], [b, cut[k]], [a, cut[k + 1]], [b, cut[k]], [b, cut[k + 1]], [a, cut[k + 1]]]:
				st.set_normal(Vector3(sin(c[0]) * -flat.x, -flat.y, -cos(c[0]) * -flat.x))
				st.set_uv(Vector2(c[0], (c[1] as Vector2).x))
				st.add_vertex(Vector3(sin(c[0]) * c[1].x, c[1].y, -cos(c[0]) * c[1].x))
	for side: float in [-1.0, 1.0]:
		var a := half * side
		for k in cut.size() - 1:
			for p: Vector2 in [Vector2(1.1, -0.06), cut[k], cut[k + 1]]:
				st.set_normal(Vector3(cos(a) * side, 0, sin(a) * side))
				st.set_uv(Vector2(9.0, p.x))
				st.add_vertex(Vector3(sin(a) * p.x, p.y, -cos(a) * p.x))
	return st.commit()


## A cap for each fader and three knobs above it. uv: channel and which of them.
static func _caps() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ch in CHANNELS:
		for what in 4:
			st.set_uv(Vector2(ch, what))
			var put := func(p: Vector3, n: Vector3, mark: Vector2) -> void:
				st.set_normal(n)
				st.set_uv(Vector2(ch, what))
				st.set_uv2(mark)
				st.add_vertex(p)
			var sides := 4 if what == 0 else 28
			var rims: Array[Vector2] = [Vector2(1.0, 0.0), Vector2(0.94, 0.84), Vector2(0.84, 1.0)]
			for i in sides:
				var a := TAU * (i + 0.5) / sides
				var b := TAU * (i + 1.5) / sides
				var span := sqrt(2.0) if what == 0 else 1.0
				for r in 2:
					var mid := (a + b) * 0.5
					for c: Array in [[a, r], [b, r], [a, r + 1], [b, r], [b, r + 1], [a, r + 1]]:
						var w: float = mid if what == 0 else c[0]
						var up := 0.10 if r == 0 else 1.0
						put.call(Vector3(sin(c[0]) * rims[c[1]].x * span, rims[c[1]].y, cos(c[0]) * rims[c[1]].x * span), Vector3(sin(w), up, cos(w)).normalized(), Vector2(r, 0))
				for c: Array in [[a, 0.84], [b, 0.84], [0.0, 0.0]]:
					put.call(Vector3(sin(c[0]) * c[1] * span, 1.0, cos(c[0]) * c[1] * span), Vector3.UP, Vector2(2, 0))
	return st.commit()


# --- What the music does

func step(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_time += dt
	_breathe(dt)
	_touch(dt)
	_paint()


func _breathe(dt: float) -> void:
	var much := 0.6 if gentle else 1.0
	_hush = lerpf(_hush, Audio.tension * much, 1.0 - exp(-dt / (0.5 if Audio.tension * much > _hush else (0.12 if Audio.drop > 0.1 else 1.6))))
	_fall += dt
	if Audio.drop > _fell + 0.05:
		_fall = 0.0
		_hard = Audio.drop
		_rings.push_front(Vector2(0.0, 2.2 * _hard * much))
		_bars += 1.0  # every piece becomes another one
		_look = (_look + 1) % COLOURS.size()
		_since = 0.0
	_fell = Audio.drop
	var goal := _hard * much * (1.0 - smoothstep(3.0, 9.0, _fall)) if _fall < 9.0 else 0.0
	_rise += ((goal - _open) * (16.0 if goal > _open else 1.2) - _rise * (5.2 if goal > _open else 2.2)) * dt
	_open = clampf(_open + _rise * dt, 0.0, 1.3)
	var beat := Audio.clock.period if Audio.clock.confidence > 0.3 else 0.5
	_bars += dt / clampf(beat, 0.3, 1.0) * 0.25 * (1.0 - _hush)
	_spread = lerpf(_spread, Audio.wide, 1.0 - exp(-dt / 2.0))
	_joy = lerpf(_joy, smoothstep(0.15, 0.7, Body.groove), 1.0 - exp(-dt / 1.5))
	if Audio.kick > _struck + 0.2:
		_rings.push_front(Vector2(0.0, (0.4 + 0.5 * Audio.kick) * much))
	_struck = Audio.kick
	for i in _rings.size():
		_rings[i].x += dt
	while _rings.size() > RINGS or not _rings.is_empty() and _rings[-1].x > 2.5:
		_rings.pop_back()
	_since += dt
	if Audio.part != _part and _since > 24.0:
		_look = (_look + 1) % COLOURS.size()
		_since = 0.0
	_part = Audio.part
	for i in 5:
		_tints[i] = _tints[i].lerp(COLOURS[_look][i], 1.0 - exp(-dt / 2.5))


# --- The hands on the desk

## Seen from the middle of the desk: x right, y up from its surface, -z ahead.
func _on_desk(p: Vector3) -> Vector3:
	return (p - global_position - Vector3(_at.x, Body.ground + DESK, _at.y)).rotated(Vector3.UP, -_turn)


## Where a hand has to do with the desk: the point it is above, or the one it aims at.
func _spot(hand: int, from_afar: bool) -> Vector2:
	var h := GpuSim.hands[hand]
	var from := _on_desk(h.from)
	if from.y > -0.12 and from.y < 0.20 and Vector2(from.x, from.z).length() < 1.5:
		return Vector2(from.x, from.z)
	if not from_afar:
		return Vector2.INF
	var way := ((h.to as Vector3) - (h.from as Vector3)).normalized().rotated(Vector3.UP, -_turn)
	if way.y > -0.05 or from.y < 0.0:
		return Vector2.INF
	var at := from - way * (from.y / way.y)
	return Vector2(at.x, at.z)


static func _channel(p: Vector2) -> int:
	if not p.is_finite() or p.length() < NEAR - 0.12 or p.length() > NEAR + TRAVEL + 0.22:
		return -1
	var n := floori(atan2(p.x, -p.y) / EACH + CHANNELS * 0.5)
	return n if n >= 0 and n < CHANNELS else -1


func catch(hand: int) -> bool:
	if GpuSim.hands.size() <= hand or GpuSim.hands[hand].on == 0.0:
		return false
	_held[hand] = _channel(_spot(hand, true))
	return _held[hand] >= 0


func holding(hand: int) -> bool:
	return _held[hand] >= 0


func _touch(dt: float) -> void:
	if Body.on("head.place"):
		var me: Vector3 = Body.read("head.place")
		var off := Vector2(me.x, me.z) - _at
		_at += off.limit_length(maxf(off.length() - 0.22, 0.0)) * (1.0 - exp(-dt * 2.5))
	var lit := PackedFloat32Array()
	lit.resize(CHANNELS)
	lit.fill(0.0)
	for i in mini(GpuSim.hands.size(), 2):
		if GpuSim.hands[i].on == 0.0 or not host.leading(self):
			_held[i] = -1
			continue
		if _held[i] >= 0 and not host.grips[i]:
			_held[i] = -1
		var spot := _spot(i, true)
		var n := _held[i] if _held[i] >= 0 else _channel(spot)
		if n < 0 or not spot.is_finite():
			continue
		lit[n] = 0.5
		if _held[i] >= 0 or _channel(_spot(i, false)) >= 0:
			lit[n] = 1.0
			_user[n] = lerpf(_user[n] if _stay[n] > 0.0 else _level[n], clampf((spot.length() - NEAR) / TRAVEL, 0.0, 1.0), 1.0 - exp(-dt * 16.0))
			_stay[n] = STAYS
	for n in CHANNELS:
		var x := (n + 0.5) / CHANNELS
		var loud := clampf(_band(x) * (0.85 + 0.5 * x), 0.0, 1.0) * (1.0 - _hush) + 0.35 * _open
		_stay[n] = maxf(_stay[n] - dt, 0.0)
		var goal := _user[n] if _stay[n] > 0.0 else clampf(loud, 0.0, 1.0)
		_level[n] = lerpf(_level[n], goal, 1.0 - exp(-dt * (30.0 if _stay[n] > 0.0 else (16.0 if goal > _level[n] else 4.0))))
		_gain[n] = lerpf(_gain[n], 2.6 * _user[n] if _stay[n] > 0.0 else 1.0, 1.0 - exp(-dt * (6.0 if _stay[n] > 0.0 else 1.0)))
		_aim[n] = lerpf(_aim[n], maxf(lit[n], 0.35 if _stay[n] > 0.0 else 0.0), 1.0 - exp(-dt * 9.0))


static func _band(x: float) -> float:
	var i := x * (Audio.BANDS - 1)
	return lerpf(Audio.bands[int(i)], Audio.bands[mini(int(i) + 1, Audio.BANDS - 1)], fposmod(i, 1.0))


## Hands turn the studio around the listener, but never tilt the floor.
func turned(_delta: float) -> void:
	var ahead_now := grab * Vector3.FORWARD
	if Vector2(ahead_now.x, ahead_now.z).length() > 0.2:
		_turn = atan2(-ahead_now.x, -ahead_now.z)


func _paint() -> void:
	for i in range(1, get_child_count()):
		var part := get_child(i) as Node3D
		part.position = Vector3(0, Body.ground, 0) if i < 3 else Vector3(_at.x, Body.ground + DESK, _at.y)
		part.rotation.y = _turn
	var rings := PackedVector2Array()
	for r in _rings:
		rings.append(Vector2(r.x, r.y * smoothstep(0.0, 0.06, r.x) * exp(-r.x * 1.7)))
	rings.resize(RINGS)
	var steps := PackedVector4Array()
	for s in Body.steps:
		var at := Vector2(s.x, s.y).rotated(_turn)
		steps.append(Vector4(at.x, at.y, s.z, s.w))
	for m in mats:
		for p: Array in [["rings", rings], ["steps", steps], ["level", _level], ["gain", _gain], ["aim", _aim], ["shell", _tints[0]], ["dark", _tints[1]], ["lamp", _tints[2]],
				["lamp2", _tints[3]], ["above", _tints[4]], ["hush", _hush], ["open", _open], ["bars", _bars], ["spread", _spread], ["joy", _joy], ["clock", _time]]:
			m.set_shader_parameter(p[0], p[1])

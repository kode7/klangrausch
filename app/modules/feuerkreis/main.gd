extends Visual
## A circle of standing stones at night, and one stands in the middle of the fire. Around a floor of
## black glass burns a ring, behind it six bowls of fire, one for each range of tones. Both hands burn too.
## Hands apart and raised let the ring blaze up, hands together make it small and blue. A quick stroke
## throws a flame, and where it lands the ring flares. A pinch feeds the flame in the hand until it is
## a big one, and letting go flings it. A fist takes the fire out of the bowl it points at, pulls it
## close and swings it around, and it flies home when let go. Every step sends small flames across the floor.
## Before a drop all fire shrinks to blue roots. When it falls the ring shoots up and closes over the
## head, so that one stands inside a single large flame, and salts climb up in it and give it new colours.

const BOWLS := 6
const BALLS := 4
const FAR := 5.4  # metres to the bowls, as in the shaders
const RING := 2.75
const TILE := 1.0  # the cloud repeats after this
const COLOURS: Array[Array] = [  # root, tip, body, heart: what salts do to a flame
	[Color(0.10, 0.32, 1.00), Color(0.62, 0.07, 0.02), Color(1.00, 0.40, 0.06), Color(1.00, 0.86, 0.48)],
	[Color(0.30, 0.18, 1.00), Color(0.42, 0.03, 0.50), Color(1.00, 0.16, 0.52), Color(1.00, 0.76, 0.86)],
	[Color(0.08, 0.30, 1.00), Color(0.02, 0.26, 0.30), Color(0.08, 0.92, 0.46), Color(0.82, 1.00, 0.72)],
	[Color(0.45, 0.12, 0.95), Color(0.10, 0.08, 0.62), Color(0.16, 0.52, 1.00), Color(0.82, 0.94, 1.00)],
]

var might := 1.0  # what the hands make of the fire
var _palms: Array[float] = [0.0, 0.0]
var _speeds: Array[float] = [0.0, 0.0]
var _flames := MultiMesh.new()
var _root := Node3D.new()
var _was: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _drift: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _wait: Array[float] = [0.0, 0.0]  # until this hand can throw again
var _fed: Array[float] = [0.0, 0.0]  # how much light a pinch has put into the flame of the hand
var _held: Array[int] = [-1, -1]  # the bowl whose fire this hand has
var _reach: Array[float] = [4.0, 4.0]  # how far away it holds it
var _grasp: Array[float] = [0.0, 0.0]  # how far the hand was from the head when it closed
var _loose: Array[Vector3] = []  # how far each fire has left its bowl
var _loose_v: Array[Vector3] = []
var _balls: Array[Dictionary] = []
var _flares: Array[Vector4] = []  # direction (x, z), strength, age
var _high: Array[float] = []  # how high each bowl burns
var _high_v: Array[float] = []
var _streams: Array[float] = []  # how far the cloud has moved in each flame
var _stream := 0.0
var _power := 0.3
var _power_v := 0.0
var _inside := 0.0
var _struck := 0.0
var _gust := 0.0
var _hush := 0.0
var _fell := Audio.drop
var _fall := 99.0
var _hard := 0.0
var _joy := 0.0
var _part := Audio.part
var _since := 0.0
var _look := 0
var _next_look := 0
var _risen := -1.0
var _lift := 0.0
var _jolt := 0.0
var _turn := 0.0
var _step_seen := 99.0


func _init() -> void:
	peaks = true
	lasting = ["_stream", "_lift"]


func ahead() -> Dictionary:
	return {"cloud_images": _cloud(), "stones": _stones()}


func build() -> void:
	room = true
	sharpness = 0.6 if rich else 1.0
	hand_light = 0.35
	roam = 1.2
	_look = int(chance * 3.99)
	_next_look = _look
	_stream = chance * 7.0
	_lift = chance * 9.0
	var cloud: ImageTexture3D = once("cloud", func() -> ImageTexture3D:
		var images: Array[Image] = []
		images.assign(once("cloud_images", _cloud))
		var t := ImageTexture3D.new()
		t.create(images[0].get_format(), images[0].get_width(), images[0].get_height(), images.size(), false, images)
		return t)
	mesh(ball(60.0), "night", -10)
	var stones: Mesh = once("stones", _stones)
	mesh(stones, "stone")
	mesh(stones, "stone")
	mats[2].set_shader_parameter("side", -1.0)
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE * 26.0
	mesh(flat, "floor", 1).reparent(_root, false)
	add_child(_root)
	var tube := CylinderMesh.new()
	tube.top_radius = 3.9
	tube.bottom_radius = 3.9
	tube.height = 7.6
	tube.radial_segments = 40
	for s: float in [1.0, -1.0]:
		var m := mesh(tube, "wall", 3)
		m.reparent(_root, false)
		m.position.y = 3.8 * s
		mats[-1].set_shader_parameter("side", s)
		mats[-1].set_shader_parameter("most", (30 if s > 0.0 else 16) if rich else (18 if s > 0.0 else 8))
	mesh(once("sparks", ribbons.bind(700 if rich else 220, 1)), "sparks", 5)
	_flames.transform_format = MultiMesh.TRANSFORM_3D
	_flames.use_custom_data = true
	_flames.mesh = once("box", _box)
	_flames.instance_count = (BOWLS + 2 + BALLS) * 2
	_flames.custom_aabb = AABB(Vector3.ONE * -50.0, Vector3.ONE * 100.0)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _flames
	mi.material_override = material("flame")
	mats[-1].set_shader_parameter("most", 18 if rich else 12)
	mats[-1].render_priority = 4
	_root.add_child(mi)
	for m in mats:
		m.set_shader_parameter("cloud", cloud)
	for i in BOWLS:
		_high.append(0.8)
		_high_v.append(0.0)
		_loose.append(Vector3.ZERO)
		_loose_v.append(Vector3.ZERO)
	for i in BOWLS + 2 + BALLS:
		_streams.append(fposmod(i * 0.37 + chance, TILE))
	link(["hands.apart", "left.y", "right.y"], _blaze).only("hands.raised").smooth(0.45).back().to("might")
	for i in 2:
		var side: String = ["left", "right"][i]
		link(side + ".raised").smooth(0.35).back().to(func(x: float) -> void: _palms[i] = x)
		link(side + ".speed").only(side + ".raised").smooth(0.05).back().to(func(x: float) -> void: _speeds[i] = x)
	_paint()


## Far apart and high up it blazes, close together it shrinks.
static func _blaze(apart: float, left: float, right: float) -> float:
	return lerpf(0.12, 1.35, smoothstep(0.08, 1.2, apart)) + 0.75 * smoothstep(-0.25, 0.35, minf(left, right))


# --- Shapes

static func _cloud() -> Array[Image]:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 11
	noise.frequency = 0.055
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.45
	return noise.get_seamless_image_3d(64, 64, 64, false, 0.25, true)


static func _box() -> Mesh:
	var s := SurfaceTool.new()
	var box := BoxMesh.new()
	box.size = Vector3(2, 1, 2)
	s.append_from(box, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)))
	return s.commit()


## Twelve rough stones and six bowls on their feet, all in one.
static func _stones() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 12:
		var a := (i + 0.5) * TAU / 12.0
		var out := Vector3(sin(a), 0, -cos(a))
		var along := Vector3(cos(a), 0, sin(a))
		var tall := rng.randf_range(3.4, 5.6)
		var wide := rng.randf_range(0.62, 0.92)
		var deep := rng.randf_range(0.35, 0.5)
		var lean := rng.randf_range(-0.05, 0.05)
		var rows: Array[PackedVector3Array] = []
		for y in 7:
			var h := y / 6.0
			var row := PackedVector3Array()
			var slim := 1.0 - 0.30 * h * h - (0.35 if y == 6 else 0.0)
			for c: Vector2 in [Vector2(-1, -0.55), Vector2(-0.6, -1), Vector2(0.6, -1), Vector2(1, -0.55), Vector2(1, 0.6), Vector2(0.55, 1), Vector2(-0.55, 1), Vector2(-1, 0.6)]:
				var v := c * Vector2(wide, deep) * slim * rng.randf_range(0.9, 1.1)
				row.append(out * (7.6 + v.y) + along * (v.x + lean * h * tall) + Vector3(0, h * tall + (rng.randf_range(-0.12, 0.12) if y > 0 else 0.0), 0))
			rows.append(row)
		s.set_color(Color(i / 12.0, 0, 0))
		_skin(s, rows)
	for i in BOWLS:
		var a := i * TAU / BOWLS
		var out := Vector3(sin(a), 0, -cos(a)) * FAR
		var rows: Array[PackedVector3Array] = []
		for q: Vector2 in [Vector2(0.34, 0.0), Vector2(0.16, 0.16), Vector2(0.13, 0.62), Vector2(0.24, 0.78), Vector2(0.56, 0.98), Vector2(0.60, 1.10), Vector2(0.50, 1.10), Vector2(0.10, 0.94)]:
			var row := PackedVector3Array()
			for k in 12:
				row.append(out + Vector3(cos(k * TAU / 12.0) * q.x, q.y, sin(k * TAU / 12.0) * q.x))
			rows.append(row)
		s.set_color(Color(i / 12.0, 1, 0))
		_skin(s, rows)
	s.generate_normals()
	return s.commit()


static func _skin(s: SurfaceTool, rows: Array[PackedVector3Array]) -> void:
	s.set_smooth_group(-1)
	for y in rows.size() - 1:
		var n := rows[y].size()
		for k in n:
			var a := rows[y][k]
			var b := rows[y][(k + 1) % n]
			var c := rows[y + 1][(k + 1) % n]
			var d := rows[y + 1][k]
			for v: Vector3 in [a, b, c, a, c, d]:
				s.add_vertex(v)
	var last := rows[-1]
	for k in range(1, last.size() - 1):
		for v: Vector3 in [last[0], last[k], last[k + 1]]:
			s.add_vertex(v)


# --- The hands

func _here(p: Vector3) -> Vector3:
	return (p - global_position).rotated(Vector3.UP, -_turn) - Vector3(0, Body.ground, 0)


func turned(_delta: float) -> void:
	var ahead_now := grab * Vector3.FORWARD
	if Vector2(ahead_now.x, ahead_now.z).length() > 0.2:
		_turn = atan2(-ahead_now.x, -ahead_now.z)
	_root.transform = Transform3D(Basis(Vector3.UP, _turn), Vector3(0, Body.ground, 0))


static func _bowl(i: int) -> Vector3:
	var a := i * TAU / BOWLS
	return Vector3(sin(a) * FAR, 1.35, -cos(a) * FAR)


func _way(hand: int) -> Vector3:
	return ((GpuSim.hands[hand].to as Vector3) - (GpuSim.hands[hand].from as Vector3)).normalized().rotated(Vector3.UP, -_turn)


## The bowl a hand points at, or its fire if that is on its way.
func catch(hand: int) -> bool:
	if GpuSim.hands.size() <= hand or GpuSim.hands[hand].on == 0.0 or not host.leading(self):
		return false
	var from := _here(GpuSim.hands[hand].from)
	var best := 0.42  # radians
	for i in BOWLS:
		if i in _held:
			continue
		var to := _bowl(i) + _loose[i] + Vector3(0, 0.35, 0) - from
		var off := _way(hand).angle_to(to)
		if off < best:
			best = off
			_held[hand] = i
			_reach[hand] = clampf(to.length(), 0.6, 7.0)
			_grasp[hand] = (GpuSim.hands[hand].from as Vector3).distance_to(global_position)
	return _held[hand] >= 0


func holding(hand: int) -> bool:
	return _held[hand] >= 0


## A held fire hangs on the hand as on a rubber band; let go, it flies back into its bowl.
func _swing_fire(dt: float) -> void:
	var goals: Array[Vector3] = []
	for i in BOWLS:
		goals.append(Vector3.INF)
	for h in 2:
		var n := _held[h]
		if n < 0:
			continue
		if GpuSim.hands[h].on == 0.0 or not host.grips[h] or not host.leading(self):
			_held[h] = -1
			host.plopped.emit(h)
			var home := _bowl(n)
			_flare(Vector2(home.x, home.z).normalized(), clampf(_loose[n].length() * 0.7, 0.3, 1.8))
			continue
		var pulled := _grasp[h] - (GpuSim.hands[h].from as Vector3).distance_to(global_position)
		var far := clampf(_reach[h] * exp(-pulled * 5.0), 0.9, 7.0)
		var at := _here(GpuSim.hands[h].from) + _way(h) * far
		at.y = maxf(at.y - 0.35, 0.15)
		goals[n] = at - _bowl(n)
	for i in BOWLS:
		var there := goals[i].is_finite()
		_loose_v[i] = (_loose_v[i] + ((goals[i] if there else Vector3.ZERO) - _loose[i]) * (60.0 if there else 22.0) * dt) * exp(-dt * (9.0 if there else 3.4))
		_loose[i] += _loose_v[i] * dt


func _feed_hands(dt: float) -> void:
	for h in 2:
		var pinches: bool = GpuSim.hands.size() > h and GpuSim.hands[h].on > 0.0 and GpuSim.hands[h].grab > 0.5 and host.leading(self) and _held[h] < 0
		if pinches:
			_fed[h] = minf(_fed[h] + dt / 2.5, 1.0)
		elif _fed[h] > 0.35 and _was[h] != Vector3.ZERO:
			_throw(h, _way(h) + _drift[h] * 0.35, 1.0 + 1.6 * _fed[h])
			_fed[h] = 0.0
		else:
			_fed[h] = maxf(_fed[h] - dt * 1.5, 0.0)


func _throw(hand: int, way: Vector3, big: float) -> void:
	_wait[hand] = 0.45
	_balls.push_front({"at": _was[hand], "v": (way.normalized() + Vector3.UP * 0.12).normalized() * 5.5, "age": 0.0, "big": big})
	if _balls.size() > BALLS:
		_balls.pop_back()


func _follow_hands(dt: float) -> void:
	for i in 2:
		_wait[i] = maxf(_wait[i] - dt, 0.0)
		if GpuSim.hands.size() <= i or GpuSim.hands[i].on == 0.0:
			_drift[i] = Vector3.ZERO
			continue
		var from: Vector3 = GpuSim.hands[i].from
		var at := _here(from + ((GpuSim.hands[i].to as Vector3) - from).normalized() * 0.10)
		var v := ((at - _was[i]) / maxf(dt, 0.004)).limit_length(5.0) if _was[i] != Vector3.ZERO else Vector3.ZERO
		_was[i] = at
		_drift[i] = _drift[i].lerp(v, 1.0 - exp(-dt * 9.0))
		var away := Vector3(at.x, at.y - 1.3, at.z)
		if _speeds[i] > 1.9 and _wait[i] == 0.0 and _palms[i] > 0.5 and _drift[i].dot(away) > 0.0 and host.leading(self):
			_throw(i, _drift[i].normalized() + away.normalized() * 0.6, 1.0 + 1.6 * _fed[i])
			_fed[i] = 0.0


func _fly(dt: float) -> void:
	for b in _balls:
		b.age += dt
		b.v += Vector3(0, -1.2, 0) * dt
		b.at += b.v * dt
	for b: Dictionary in _balls.duplicate():
		var flat := Vector2(b.at.x, b.at.z)
		if flat.length() > RING or b.at.y < 0.1 or b.age > 2.0:
			_balls.erase(b)
			_flare(flat.normalized(), 1.4 + 0.4 * b.big)


func _flare(way: Vector2, hard: float) -> void:
	_flares.push_front(Vector4(way.x, way.y, hard, 0.0))
	if _flares.size() > 5:
		_flares.pop_back()


# --- The music

func _salt() -> void:
	if _next_look != _look and _risen > 3.0:
		_look = _next_look
	_next_look = (_look + 1) % COLOURS.size()
	_risen = -0.6
	_since = 0.0


func step(delta: float) -> void:
	var dt := minf(delta, 0.04)
	var much := 0.55 if gentle else 1.0
	_since += dt
	_fall += dt
	_hush = lerpf(_hush, Audio.tension * much, 1.0 - exp(-dt / (0.5 if Audio.tension * much > _hush else (0.15 if Audio.drop > 0.1 else 1.6))))
	if Audio.drop > _fell + 0.05:
		_fall = 0.0
		_hard = Audio.drop
		_gust += 0.8 * _hard * much
		_salt()
	_fell = Audio.drop
	if Audio.part != _part:
		_part = Audio.part
		if _since > 22.0:
			_salt()
	if _next_look != _look:
		_risen += dt * (0.7 + 2.4 * _inside)
		if _risen > 9.0:
			_look = _next_look
			_risen = -1.0
	var goal := _hard * much * (1.0 - smoothstep(5.0, 14.0, _fall)) if _fall < 14.0 else 0.0
	_inside = lerpf(_inside, goal, 1.0 - exp(-dt / (0.55 if goal > _inside else 1.6)))
	_joy = lerpf(_joy, smoothstep(0.15, 0.7, Body.groove), 1.0 - exp(-dt / 1.5))
	# A stroke fans the fire: it streams faster for a moment, and the flames stretch.
	if Audio.kick > _struck + 0.2:
		_gust += 0.55 * Audio.kick * much * (1.0 - _hush)
	_struck = Audio.kick
	_gust *= exp(-dt * 3.2)
	_jolt = lerpf(_jolt, Audio.hat, 1.0 - exp(-dt * 14.0))
	_lift += dt * (0.055 + 0.05 * _joy + 0.14 * _gust + 0.12 * _inside) * (1.0 - 0.92 * _hush) * much
	var pace := (0.16 + 0.10 * Audio.energy + 0.20 * _gust + 0.10 * _inside) * (1.0 - 0.6 * _hush) * (0.75 + 0.25 * might) * lerpf(0.7, 1.0, much)
	_stream = fposmod(_stream + dt * pace, 20.0)
	var full := clampf(Audio.energy * 1.2, 0.0, 1.0)
	var burn := (0.05 + 0.32 * full + 0.10 * _joy + 0.16 * _gust) * might * (1.0 - 0.96 * _hush) + 0.25 * _inside
	_power_v = (_power_v + (burn - _power) * 26.0 * dt) * exp(-dt * 6.5)
	_power = clampf(_power + _power_v * dt, 0.0, 1.3)
	for i in BOWLS:
		var band := Audio.bands[[2, 7, 14, 40, 26, 11][i]] as float
		var want := (1.05 + 1.9 * clampf(band, 0.0, 1.2) + 0.8 * _gust * (1.0 if i % 2 == 0 else 0.5)) * lerpf(1.0, might, 0.35) * (1.0 - 0.8 * _hush) + 0.9 * _inside
		_high_v[i] = (_high_v[i] + (want - _high[i]) * 34.0 * dt) * exp(-dt * 6.0)
		_high[i] = clampf(_high[i] + _high_v[i] * dt, 0.15, 4.2)
	for i in _streams.size():
		_streams[i] = fposmod(_streams[i] + dt * (pace * 1.25 if i < BOWLS else 0.55 + 0.5 * _gust), 20.0)
	for i in range(_flares.size() - 1, -1, -1):
		_flares[i].w += dt
		if _flares[i].w > 3.0:
			_flares.remove_at(i)
	# What a step sends out reaches the ring a second later.
	if not Body.steps.is_empty():
		var s: Vector4 = Body.steps[0]
		if s.w > 0.0 and s.z > 1.0 and _step_seen <= 1.0:
			_flare(Vector2(s.x, s.y).rotated(_turn).normalized(), 0.6 * s.w)
		_step_seen = s.z
	_follow_hands(dt)
	_feed_hands(dt)
	_swing_fire(dt)
	_fly(dt)
	_burn()
	_paint()


## Sets up all single flames and their mirror images.
func _burn() -> void:
	var n := 0
	var all: Array[Array] = []  # root, axis with its length, width, light
	for i in BOWLS:
		# Out of its bowl a fire is a ball with a tail that trails behind.
		var out := smoothstep(0.1, 1.2, _loose[i].length())
		var axis := (Vector3(0, _high[i] * lerpf(1.35, 0.75, out), 0) - _loose_v[i] * 0.10 * out).limit_length(4.5)
		all.append([_bowl(i) + _loose[i] - Vector3(0, 0.37, 0), axis, (0.70 + 0.12 * _high[i]) * lerpf(1.0, 0.75, out), 1.0])
	for i in 2:
		var there: bool = GpuSim.hands.size() > i and GpuSim.hands[i].on > 0.0
		var size := _palms[i] * (0.55 + 0.55 * might + 0.25 * _gust + 0.12 * _drift[i].length() + 1.5 * _fed[i]) * (1.0 - 0.5 * _hush)
		var axis := (Vector3.UP - _drift[i] * 0.55).normalized() * 0.62 * size
		all.append([_was[i] - axis * 0.10, axis, (0.17 + 0.10 * _fed[i]) * sqrt(maxf(size, 0.0)), 0.85 * _palms[i] if there else 0.0])
	for i in BALLS:
		if i < _balls.size():
			var b := _balls[i]
			var axis: Vector3 = (-(b.v as Vector3) * 0.16 + Vector3.UP * 0.25) * (0.6 + 0.4 * b.big)
			all.append([b.at - axis * 0.15, axis, 0.24 * b.big, 0.9 * smoothstep(0.0, 0.08, b.age)])
		else:
			all.append([Vector3.ZERO, Vector3.UP, 0.1, 0.0])
	for i in all.size():
		var up: Vector3 = all[i][1]
		if up.length() < 0.02:
			up = Vector3.UP * 0.02
		var x := up.cross(Vector3.BACK if absf(up.normalized().z) < 0.9 else Vector3.RIGHT).normalized()
		var z := x.cross(up).normalized()
		var frame := Transform3D(Basis(x * all[i][2], up, z * all[i][2]), all[i][0])
		for flip: float in [1.0, -1.0]:
			var m := Basis.from_scale(Vector3(1, flip, 1))
			_flames.set_instance_transform(n, Transform3D(m * frame.basis, m * frame.origin))
			_flames.set_instance_custom_data(n, Color(i * 0.137, _streams[i], all[i][3], 0.0 if flip > 0.0 else 1.0))
			n += 1


func _paint() -> void:
	var salt := PackedVector3Array()
	var fresh := PackedVector3Array()
	for i in 4:
		for list: Array in [[salt, _look], [fresh, _next_look]]:
			var c: Color = COLOURS[list[1]][i]
			list[0].append(Vector3(c.r, c.g, c.b))
	var steps := PackedVector4Array()
	for s in Body.steps:
		var at := Vector2(s.x, s.y).rotated(_turn)
		steps.append(Vector4(at.x, at.y, s.z, s.w))
	var flares := PackedVector4Array()
	for i in 5:
		if i < _flares.size():
			var f := _flares[i]
			flares.append(Vector4(f.x, f.y, f.z * smoothstep(0.0, 0.25, f.w) * exp(-f.w * 1.7), 7.0))
		else:
			flares.append(Vector4(0, -1, 0, 7.0))
	for m in mats:
		for p: Array in [["salt", salt], ["fresh", fresh], ["risen", _risen if _next_look != _look else -9.0], ["ground", Body.ground], ["power", _power], ["hush", _hush],
				["inside", _inside], ["turn", _turn], ["stream", _stream], ["steps", steps], ["flares", flares], ["bowls", PackedFloat32Array(_high)], ["lift", _lift], ["jolt", _jolt]]:
			m.set_shader_parameter(p[0], p[1])

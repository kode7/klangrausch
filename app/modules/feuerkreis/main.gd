extends Visual
## In the middle of the fire, on a floor of black glass. Around it burns a ring, farther out six
## whirls of fire wander over the glass, one for each range of tones, and the horizon burns too.
## Hands apart and raised let the ring blaze up, hands together make it small and blue. A pinch is
## a jet of fire out of that hand: where it strikes the ring blazes up and goes on burning for a
## while. A fist holds the fire: a tongue leaps from the ring to it and stays there. Lifted, the
## wall rises with it, swung around it comes along, and let go two waves run away from there around the
## circle. A fist that points at a whirl takes that one, pulls it close and swings it about, and it
## goes back to its place when let go. Every step sends small flames across the floor.
## Before a drop all fire shrinks to blue roots. When it falls the ring shoots up and closes over the
## head, so that one stands inside a single large flame, and salts climb up in it and give it new colours.

const WHIRLS := 6
const FLARES := 6  # as in wall.gdshader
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
var _wait := 0.0  # until a moving hand can fan the ring again
var _jet: Array[float] = [0.0, 0.0]  # how far the fire of a pinching hand has got
var _long: Array[float] = [0.0, 0.0]  # metres to what it strikes
var _held: Array[int] = [-1, -1]  # the whirl this hand has
var _tongue: Array[float] = [0.0, 0.0]  # how far the fire of the ring has come to a fist
var _pulls: Array[bool] = [false, false]
var _root_of: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # where in the ring it comes from
var _tense: Array[float] = [0.0, 0.0]  # how high the hand was when it closed
var _reach: Array[float] = [4.0, 4.0]  # how far away it holds a whirl
var _grasp: Array[float] = [0.0, 0.0]  # how far the hand was from the head when it closed
var _loose: Array[Vector3] = []  # how far each whirl has left its place
var _loose_v: Array[Vector3] = []
var _aimed: Array[float] = []  # 1 while a hand points at it
var _roam := 0.0
var _flares: Array[Dictionary] = []  # where the ring burns higher, see _flare()
var _high: Array[float] = []  # how high each whirl burns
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
	return {"cloud_images": _cloud()}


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
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE * 110.0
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
	_flames.instance_count = (WHIRLS + 6) * 2
	_flames.custom_aabb = AABB(Vector3.ONE * -50.0, Vector3.ONE * 100.0)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _flames
	mi.material_override = material("flame")
	mats[-1].set_shader_parameter("most", 18 if rich else 12)
	mats[-1].render_priority = 4
	_root.add_child(mi)
	for m in mats:
		m.set_shader_parameter("cloud", cloud)
	for i in WHIRLS:
		_high.append(0.8)
		_high_v.append(0.0)
		_loose.append(Vector3.ZERO)
		_loose_v.append(Vector3.ZERO)
		_aimed.append(0.0)
	for i in WHIRLS + 6:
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


# --- The hands

func _here(p: Vector3) -> Vector3:
	return (p - global_position).rotated(Vector3.UP, -_turn) - Vector3(0, Body.ground, 0)


func turned(_delta: float) -> void:
	var ahead_now := grab * Vector3.FORWARD
	if Vector2(ahead_now.x, ahead_now.z).length() > 0.2:
		_turn = atan2(-ahead_now.x, -ahead_now.z)
	_root.transform = Transform3D(Basis(Vector3.UP, _turn), Vector3(0, Body.ground, 0))


## The foot of a whirl. They wander, none ever comes near by itself.
func _place(i: int) -> Vector3:
	var a := (i + 0.5) * TAU / WHIRLS + 0.22 * sin(_roam * 0.7 + i * 2.1) + _roam * 0.12
	var r := 6.4 + 0.9 * sin(_roam * 0.9 + i * 1.7)
	return Vector3(sin(a) * r, 0.0, -cos(a) * r)


func _there(hand: int) -> bool:
	return GpuSim.hands.size() > hand and GpuSim.hands[hand].on > 0.0 and host.leading(self)


func _way(hand: int) -> Vector3:
	return ((GpuSim.hands[hand].to as Vector3) - (GpuSim.hands[hand].from as Vector3)).normalized().rotated(Vector3.UP, -_turn)


## The whirl a hand points at, or -1.
func _pointed(hand: int) -> int:
	var from := _here(GpuSim.hands[hand].from)
	var way := _way(hand)
	var best := 0.32  # radians
	var which := -1
	for i in WHIRLS:
		if i in _held:
			continue
		var foot := _place(i) + _loose[i] - from
		var to := foot + Vector3(0, clampf(way.y * foot.length() - foot.y, 0.8, 0.8 * _high[i] * 1.6), 0)  # anywhere along it
		var off := way.angle_to(to)
		if off < best:
			best = off
			which = i
	return which


## A fist always gets fire: the whirl it points at, or else a tongue out of the ring.
func catch(hand: int) -> bool:
	if not _there(hand):
		return false
	_grasp[hand] = (GpuSim.hands[hand].from as Vector3).distance_to(global_position)
	var which := _pointed(hand) if _way(hand).y > -0.12 else -1
	if which >= 0:
		_held[hand] = which
		_reach[hand] = clampf((_place(which) + _loose[which] - _here(GpuSim.hands[hand].from)).length(), 0.6, 8.0)
		return true
	_pulls[hand] = true
	_tense[hand] = _here(GpuSim.hands[hand].from).y
	_root_of[hand] = _on_ring(hand)
	_hold_flare(hand, _root_of[hand], 0.8)
	return true


func holding(hand: int) -> bool:
	return _held[hand] >= 0 or _pulls[hand]


## Where in the ring a hand points, or where it is when it points at the floor or the sky.
func _on_ring(hand: int) -> Vector3:
	var at := _here(GpuSim.hands[hand].from)
	var way := _way(hand)
	var flat := Vector3(way.x, 0, way.z)
	if flat.length() < 0.45:
		flat = Vector3(at.x, 0, at.z)
	if flat.length() < 0.05:
		flat = Vector3.FORWARD
	return flat.normalized() * RING


## A held whirl hangs on the hand as on a rubber band; let go, it goes back to its place.
func _swing_whirls(dt: float) -> void:
	var goals: Array[Vector3] = []
	for i in WHIRLS:
		goals.append(Vector3.INF)
	var seen := [_pointed(0) if _there(0) and _palms[0] > 0.5 else -1, _pointed(1) if _there(1) and _palms[1] > 0.5 else -1]
	for h in 2:
		var n := _held[h]
		if n < 0:
			continue
		if not _there(h) or not host.grips[h]:
			_held[h] = -1
			host.plopped.emit(h)
			var home := _place(n)
			_flare(Vector2(home.x, home.z), clampf(_loose[n].length() * 0.7, 0.3, 1.8))
			continue
		var pulled := _grasp[h] - (GpuSim.hands[h].from as Vector3).distance_to(global_position)
		var far := clampf(_reach[h] * exp(-pulled * 5.0), 1.5, 9.0)
		var at := _here(GpuSim.hands[h].from) + _way(h) * far
		at.y = maxf(at.y - 1.0, 0.0)
		goals[n] = at - _place(n)
	for i in WHIRLS:
		var there := goals[i].is_finite()
		_loose_v[i] = (_loose_v[i] + ((goals[i] if there else Vector3.ZERO) - _loose[i]) * (60.0 if there else 14.0) * dt) * exp(-dt * (9.0 if there else 3.4))
		_loose[i] += _loose_v[i] * dt
		_aimed[i] = lerpf(_aimed[i], 1.0 if i in _held else (0.6 if i in seen else 0.0), 1.0 - exp(-dt / 0.2))


## The fist and the tongue of fire that has come to it.
func _pull_ring(dt: float) -> void:
	for h in 2:
		if _pulls[h] and not (_there(h) and host.grips[h]):
			_pulls[h] = false
			host.plopped.emit(h)
			var f := _flare_of(h)
			if not f.is_empty():
				f.hand = -1
				for way: float in [-1.0, 1.0]:  # the waves
					_flare(Vector2(_root_of[h].x, _root_of[h].z), clampf(f.hard * 0.8, 0.8, 2.6), way * 1.7)
		_tongue[h] = lerpf(_tongue[h], 1.0 if _pulls[h] else 0.0, 1.0 - exp(-dt / (0.10 if _pulls[h] else 0.22)))
		if not _pulls[h]:
			continue
		var goal := _on_ring(h)
		var a := atan2(_root_of[h].x, -_root_of[h].z)
		a += wrapf(atan2(goal.x, -goal.z) - a, -PI, PI) * (1.0 - exp(-dt / 0.30))
		_root_of[h] = Vector3(sin(a), 0, -cos(a)) * RING
		_hold_flare(h, _root_of[h], clampf(0.9 + (_here(GpuSim.hands[h].from).y - _tense[h]) * 5.5, 0.15, 5.2))


## A pinch throws fire where the hand points, for as long as it lasts.
func _blow(dt: float) -> void:
	for h in 2:
		var pinches: bool = _there(h) and GpuSim.hands[h].grab > 0.5 and not holding(h)
		_jet[h] = lerpf(_jet[h], 1.0 if pinches else 0.0, 1.0 - exp(-dt / (0.09 if pinches else 0.16)))
		if not pinches:
			if not _pulls[h]:
				var old := _flare_of(h)
				if not old.is_empty():
					old.hand = -1
			continue
		var at := _was[h]
		var way := _way(h)
		# Out to the ring, or down to the glass.
		var flat := Vector2(way.x, way.z)
		var here := Vector2(at.x, at.z)
		var far := 3.4
		if flat.length() > 0.05:
			var along := here.dot(flat) / flat.length()
			far = (sqrt(maxf(along * along - here.length_squared() + RING * RING, 0.01)) - along) / flat.length()
		if way.y < -0.02:
			far = minf(far, at.y / -way.y)
		far = clampf(far, 0.4, 3.6)
		_long[h] = lerpf(_long[h] if _jet[h] > 0.3 else far, far, 1.0 - exp(-dt / 0.08))
		var hit := at + way * far
		if hit.y < 3.0:
			var f := _hold_flare(h, Vector3(hit.x, 0, hit.z), 0.0)
			f.hard = minf(maxf(f.hard, 1.0) + dt * 1.3, 3.0)


func _follow_hands(dt: float) -> void:
	_wait = maxf(_wait - dt, 0.0)
	for i in 2:
		if GpuSim.hands.size() <= i or GpuSim.hands[i].on == 0.0:
			_drift[i] = Vector3.ZERO
			continue
		var from: Vector3 = GpuSim.hands[i].from
		var at := _here(from + ((GpuSim.hands[i].to as Vector3) - from).normalized() * 0.10)
		var v := ((at - _was[i]) / maxf(dt, 0.004)).limit_length(5.0) if _was[i] != Vector3.ZERO else Vector3.ZERO
		_was[i] = at
		_drift[i] = _drift[i].lerp(v, 1.0 - exp(-dt * 9.0))
		if _speeds[i] > 1.7 and _wait == 0.0 and _palms[i] > 0.5 and host.leading(self) and not holding(i):
			_wait = 0.4
			_flare(Vector2(at.x, at.z), 0.9)


## The ring burns `hard` metres higher there for a while. `run`: and that wanders around, in radians per second.
func _flare(way: Vector2, hard: float, run := 0.0) -> Dictionary:
	var f := {"a": atan2(way.x, -way.y), "hard": hard, "run": run, "age": 0.0, "g": 0.0, "hand": -1}
	_flares.push_front(f)
	if _flares.size() > 12:
		_flares.pop_back()
	return f


func _flare_of(hand: int) -> Dictionary:
	for f in _flares:
		if f.hand == hand:
			return f
	return {}


## The one that belongs to this hand goes there; when that is too far off it stays behind and a new one begins.
func _hold_flare(hand: int, at: Vector3, hard: float) -> Dictionary:
	var a := atan2(at.x, -at.z)
	var f := _flare_of(hand)
	if not f.is_empty() and absf(wrapf(a - f.a, -PI, PI)) > 0.7:
		f.hand = -1
		f = {}
	if f.is_empty():
		f = _flare(Vector2(at.x, at.z), maxf(hard, 0.8))
		f.hand = hand
	f.a += wrapf(a - f.a, -PI, PI) * 0.16
	if hard > 0.0:
		f.hard = hard
	return f


func _burn_on(dt: float) -> void:
	for f in _flares:
		f.age += dt
		f.a += f.run * dt
		var grows: bool = f.hand >= 0 or f.age < 0.25
		f.g = lerpf(f.g, 1.0 if grows else 0.0, 1.0 - exp(-dt / (0.13 if grows else (0.75 if f.run != 0.0 else 1.9))))
	_flares = _flares.filter(func(f: Dictionary) -> bool: return f.hand >= 0 or f.age < 0.25 or f.g > 0.03)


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
	for i in WHIRLS:
		var band := Audio.bands[[2, 7, 14, 40, 26, 11][i]] as float
		var want := (1.5 + 2.4 * clampf(band, 0.0, 1.2) + 0.8 * _gust * (1.0 if i % 2 == 0 else 0.5)) * lerpf(1.0, might, 0.35) * (1.0 - 0.8 * _hush) + 0.9 * _inside + 1.1 * _aimed[i]
		_high_v[i] = (_high_v[i] + (want - _high[i]) * 34.0 * dt) * exp(-dt * 6.0)
		_high[i] = clampf(_high[i] + _high_v[i] * dt, 0.15, 5.2)
	for i in _streams.size():
		_streams[i] = fposmod(_streams[i] + dt * (pace * 1.1 if i < WHIRLS else (0.55 + 0.5 * _gust if i < WHIRLS + 2 else (1.9 if i < WHIRLS + 4 else 0.9))), 20.0)
	_roam += dt * (0.05 + 0.05 * Audio.energy) * much
	# What a step sends out reaches the ring a second later.
	if not Body.steps.is_empty():
		var s: Vector4 = Body.steps[0]
		if s.w > 0.0 and s.z > 1.0 and _step_seen <= 1.0:
			_flare(Vector2(s.x, s.y).rotated(_turn), 0.6 * s.w)
		_step_seen = s.z
	_follow_hands(dt)
	_blow(dt)
	_pull_ring(dt)
	_swing_whirls(dt)
	_burn_on(dt)
	_burn()
	_paint()


## Sets up all single flames and their mirror images: the whirls, the hands, their jets, the tongues.
func _burn() -> void:
	var n := 0
	var all: Array[Array] = []  # root, axis with its length, width, light, 2 for a whirl and 4 for a rope
	for i in WHIRLS:
		var axis := (Vector3(0, _high[i] * 2.1, 0) - _loose_v[i] * 0.16).limit_length(9.5)
		all.append([_place(i) + _loose[i], axis, 0.66 + 0.13 * _high[i], 1.5 + 0.35 * _aimed[i], 2.0])
	for i in 2:
		var there := 1.0 if GpuSim.hands.size() > i and GpuSim.hands[i].on > 0.0 else 0.0
		var size := _palms[i] * (0.40 + 0.35 * might + 0.2 * _gust + 0.9 * _tongue[i] + 0.3 * _jet[i]) * (1.0 - 0.5 * _hush)
		var axis := (Vector3.UP - _drift[i] * 0.55).normalized() * 0.55 * size
		all.append([_was[i] - axis * 0.10, axis, 0.16 * sqrt(maxf(size, 0.0)), 0.85 * _palms[i] * there, 0.0])
	for i in 2:
		var way := _way(i) if GpuSim.hands.size() > i and GpuSim.hands[i].on > 0.0 else Vector3.UP
		all.append([_was[i], way * maxf(_long[i] * 1.12 * _jet[i], 0.05), 0.10 + 0.24 * _jet[i], 1.5 * smoothstep(0.05, 0.5, _jet[i]), 0.0])
	for i in 2:
		var root := _root_of[i] + Vector3(0, 0.12, 0)
		var pulled := _grasp[i] - (GpuSim.hands[i].from as Vector3).distance_to(global_position) if _pulls[i] else 0.0
		all.append([root, (_was[i] - root) * 1.22 * maxf(_tongue[i], 0.02), 0.24 + 0.30 * clampf(pulled, 0.0, 0.5), 1.1 * smoothstep(0.05, 0.6, _tongue[i]), 4.0])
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
			_flames.set_instance_custom_data(n, Color(i * 0.137, _streams[i], all[i][3], (0.0 if flip > 0.0 else 1.0) + all[i][4]))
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
	_flares.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.g * a.hard > b.g * b.hard)
	var flares := PackedVector4Array()
	for i in FLARES:
		var f: Dictionary = _flares[i] if i < _flares.size() else {}
		flares.append(Vector4(0, -1, 0, 7.0) if f.is_empty() else Vector4(sin(f.a), -cos(f.a), f.g * f.hard, 7.0))
	var whirls := PackedVector4Array()
	for i in WHIRLS:
		var at := _place(i) + _loose[i]
		whirls.append(Vector4(at.x, at.y, at.z, _high[i]))
	for m in mats:
		for p: Array in [["salt", salt], ["fresh", fresh], ["risen", _risen if _next_look != _look else -9.0], ["ground", Body.ground], ["power", _power], ["hush", _hush],
				["inside", _inside], ["turn", _turn], ["stream", _stream], ["steps", steps], ["flares", flares], ["whirls", whirls], ["lift", _lift], ["jolt", _jolt]]:
			m.set_shader_parameter(p[0], p[1])

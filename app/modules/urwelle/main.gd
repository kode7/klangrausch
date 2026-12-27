extends Visual
## The listener stands on black glass. Ahead hovers a swarm of crystals: one, folded into a thousand,
## and with every bar the folds turn on. Each stroke of the bass drum sends a sphere of light out of
## it, which pushes the crystals aside, runs across the floor and passes over the listener.
## Turned wrists fold the swarm, hands far apart spread it, a grip takes it along and lets it snap
## back. Raised hands dent the waves, steps run through the glass.
## Before a drop the swarm folds up into a single jewel, and everything is drawn into it. When it
## falls the jewel bursts, and for a while the listener stands in the middle of the swarm.

const COLOURS: Array[Array] = [  # outside, between, the core; then the night
	[Color(1.00, 0.22, 0.78), Color(0.42, 0.24, 1.00), Color(0.25, 0.75, 1.00), Color(0.085, 0.030, 0.150)],
	[Color(1.00, 0.66, 0.26), Color(0.94, 0.28, 0.64), Color(0.58, 0.58, 1.00), Color(0.130, 0.040, 0.085)],
	[Color(0.10, 0.85, 0.80), Color(0.12, 0.38, 1.00), Color(0.45, 1.00, 0.62), Color(0.015, 0.070, 0.135)],
	[Color(1.00, 0.44, 0.58), Color(0.28, 0.50, 1.00), Color(1.00, 0.80, 0.52), Color(0.090, 0.035, 0.110)],
]
const SHIFTS: Array[Vector3] = [  # metres from fold to fold
	Vector3(0.74, 0.0, 0.52), Vector3(0.50, 0.22, 0.30), Vector3(0.36, -0.10, 0.24), Vector3(0.24, 0.12, 0.15), Vector3(0.15, 0.0, 0.17),
]
const ORDERS: Array[Array] = [  # how the five folds are turned: around y, then around x
	[0.60, 0.95, 0.40, 1.20, 0.75, 0.30, 0.55, 0.90, 0.20, 0.65],
	[0.79, 0.79, 0.79, 0.79, 0.79, 0.0, 1.57, 0.0, 1.57, 0.0],
	[1.10, 0.35, 1.30, 0.55, 0.20, 0.80, 0.80, 0.80, 0.80, 0.80],
	[0.52, 1.05, 0.52, 1.05, 0.52, 1.05, 0.52, 1.05, 0.52, 1.05],
]
const HOME := Vector3(0, 0.45, -4.4)
const SPEED := 5.0  # metres per second, of what a stroke sends out

var spread := 1.0  # hands apart
var left_fold := 0.0  # turned wrists
var right_fold := 0.0
var _palms: Array[float] = [0.0, 0.0]
var _core := HOME
var _v := Vector3.ZERO
var _held: Array[bool] = [false, false]
var _reach := 4.0
var _grasp := Vector3.ZERO  # from where the hand points to the middle, for nobody aims that well
var _fronts: Array[Vector4] = []  # age, strength, where it cuts the rows, speed
var _struck := 0.0
var _hush := 0.0
var _fell := Audio.drop
var _fall := 99.0
var _hard := 0.0
var _open := 0.0
var _run := 0.0
var _amp := 0.6
var _wind := 0.0  # how far the folds have turned on
var _kick := 0.0  # and with what swing
var _dir := 1.0
var _round := 0.0  # how far the ring of tall ones has turned
var _late := 0.2
var _full := 0.4
var _joy := 0.0
var _part := Audio.part
var _since := 0.0
var _look := 0
var _order := PackedFloat32Array()
var _tints: Array[Color] = []
var _turn := 0.0
var _time := 0.0


func _init() -> void:
	peaks = true


func build() -> void:
	room = true
	sharpness = 0.7 if rich else 1.0
	edges = true
	hand_light = 0.3
	roam = 1.4
	_look = int(chance * 3.99)
	_order = PackedFloat32Array(ORDERS[_look])
	_wind = chance * 20.0
	_tints.assign(COLOURS[_look])
	_run = chance * 60.0
	mesh(ball(60.0), "look")
	link("left.raised").smooth(0.4).back().to(func(x: float) -> void: _palms[0] = x)
	link("right.raised").smooth(0.4).back().to(func(x: float) -> void: _palms[1] = x)
	link("hands.apart").span(0.25, 1.4, 0.6, 1.55).only("hands.raised").smooth(0.35).back().to("spread")
	link("left.roll").only("left.raised").smooth(0.25).back().to("left_fold")
	link("right.roll").only("right.raised").smooth(0.25).back().to("right_fold")


# --- The hands

func _here(p: Vector3) -> Vector3:
	return (p - global_position).rotated(Vector3.UP, -_turn)


func _way(hand: int) -> Vector3:
	return ((GpuSim.hands[hand].to as Vector3) - (GpuSim.hands[hand].from as Vector3)).normalized().rotated(Vector3.UP, -_turn)


## Whoever points at the swarm, wherever, takes it along. Otherwise the grip turns the room.
func catch(hand: int) -> bool:
	if GpuSim.hands.size() <= hand or GpuSim.hands[hand].on == 0.0:
		return false
	var to := _core - _here(GpuSim.hands[hand].from)
	var along := to.dot(_way(hand))
	if to.length() > 0.6 and (along < 0.0 or (to - _way(hand) * along).length() > 0.7 * spread + 0.12 * along):
		return false
	_held[hand] = true
	_reach = maxf(along, 0.15)
	_grasp = to - _way(hand) * _reach
	return true


func holding(hand: int) -> bool:
	return _held[hand]


func turned(_delta: float) -> void:
	var ahead_now := grab * Vector3.FORWARD
	if Vector2(ahead_now.x, ahead_now.z).length() > 0.2:
		_turn = atan2(-ahead_now.x, -ahead_now.z)


func _pull(dt: float) -> void:
	var home := HOME + Vector3(sin(_time * 0.23) * 0.5, sin(_time * 0.31) * 0.22, sin(_time * 0.17) * 0.35)
	home.z += 1.6 * clampf(pull, -1.0, 1.0)
	var taken := false
	for i in 2:
		if not _held[i]:
			continue
		if GpuSim.hands.size() <= i or not host.grips[i] or not host.leading(self):
			_held[i] = false
			var strain := _core.distance_to(home)
			if strain > 0.4:
				_send(clampf(strain * 0.4, 0.3, 1.2), 6.5)
				host.plopped.emit(i)
			continue
		taken = true
		_reach = lerpf(_reach, minf(_reach, 1.3), 1.0 - exp(-dt * 1.2))
		_grasp *= exp(-dt * 0.8)
		var want := _here(GpuSim.hands[i].from) + _way(i) * _reach + _grasp
		var next := _core.lerp(want, 1.0 - exp(-dt * 12.0))
		_v = ((next - _core) / maxf(dt, 0.004)).limit_length(6.0)
		_core = next
	if not taken:  # on a spring, and it swings over a few times
		_v = (_v + (home - _core) * 22.0 * dt) * exp(-dt * 2.2)
		_core += _v * dt
	_core.y = maxf(_core.y, Body.ground + 0.35)


# --- The music

func _send(hard: float, speed := SPEED) -> void:
	_fronts.push_front(Vector4(0.0, hard, 2.3 + 1.6 * randf(), speed))
	if _fronts.size() > 5:
		_fronts.pop_back()


func step(delta: float) -> void:
	var dt := minf(delta, 0.04)
	var much := 0.55 if gentle else 1.0
	_time += dt
	_hush = lerpf(_hush, Audio.tension * much, 1.0 - exp(-dt / (0.5 if Audio.tension * much > _hush else (0.12 if Audio.drop > 0.1 else 1.6))))
	_fall += dt
	if Audio.drop > _fell + 0.05:
		_fall = 0.0
		_hard = Audio.drop
		_send(1.3 * _hard * much, 8.0)
		_next()
	_fell = Audio.drop
	var goal := _hard * much * (1.0 - smoothstep(5.0, 14.0, _fall)) if _fall < 14.0 else 0.0
	_open = lerpf(_open, goal, 1.0 - exp(-dt / (0.45 if goal > _open else 1.5)))
	_joy = lerpf(_joy, smoothstep(0.15, 0.7, Body.groove), 1.0 - exp(-dt / 1.5))
	for i in _fronts.size():
		_fronts[i].x += dt
	if Audio.kick > _struck + 0.2:
		_send((0.40 + 0.35 * Audio.kick) * much * (1.0 - 0.85 * _hush))
		_kick += 0.55 * Audio.kick * much * (1.0 - _hush)
	_struck = Audio.kick
	_since += dt
	if Audio.part != _part:
		_part = Audio.part
		if _since > 20.0:
			_next()
	# The folds turn a little all the time and swing on with each stroke.
	_kick *= exp(-dt * 3.0)
	_round += dt * _dir * (0.022 + 0.05 * _kick) * much
	_wind += dt * _dir * (0.10 * much + _kick * 0.9 + 0.12 * _joy)
	var pace := (1.5 + 1.6 * Audio.surge * (0.4 + Audio.energy)) * much
	_run += dt * lerpf(pace, -5.5 * much, smoothstep(0.25, 0.9, _hush))
	_amp = lerpf(_amp, 0.45 + 0.55 * clampf(Audio.bass, 0.0, 1.2) + 0.2 * _joy, 1.0 - exp(-dt / 0.35))
	_late = lerpf(_late, 0.09 + 0.20 * clampf(Audio.treb, 0.0, 1.0) + 0.10 * _joy + 0.12 * _open, 1.0 - exp(-dt / 0.6))
	_full = lerpf(_full, clampf(Audio.energy * 1.3, 0.0, 1.0), 1.0 - exp(-dt / 1.2))
	for i in 10:
		_order[i] = lerpf(_order[i], ORDERS[_look][i], 1.0 - exp(-dt / (0.7 if _fall < 3.0 else 3.0)))
	for i in 4:
		_tints[i] = _tints[i].lerp(COLOURS[_look][i], 1.0 - exp(-dt / 3.0))
	_pull(dt)
	_paint()


func _next() -> void:
	_since = 0.0
	_look = (_look + 1) % COLOURS.size()
	_dir = -_dir


func _paint() -> void:
	var palms := PackedVector4Array()
	for i in 2:
		var there: bool = GpuSim.hands.size() > i and GpuSim.hands[i].on > 0.0
		var p := _here(GpuSim.hands[i].from) + _way(i) * 0.12 if there else Vector3.ZERO
		palms.append(Vector4(p.x, p.y, p.z, _palms[i] if there else 0.0))
	var steps := PackedVector4Array()
	for s in Body.steps:
		var at := Vector2(s.x, s.y).rotated(_turn)
		steps.append(Vector4(at.x, at.y, s.z, s.w))
	# Wide apart when it is open, all in one when it holds its breath.
	var wide := spread * (0.92 + 0.16 * Audio.wide + 0.10 * _full) * lerpf(1.0, 0.20, smoothstep(0.1, 0.95, _hush)) * (1.0 + 1.7 * _open)
	var size := lerpf(1.0, 2.4, smoothstep(0.1, 0.95, _hush)) * (1.0 + 0.7 * _open)
	var turns: Array[Basis] = []
	var shifts := PackedVector3Array()
	var bound := 0.0
	for i in 5:
		var own := sin(_wind * (0.9 - 0.13 * i) + i * 1.9) * (0.30 + 0.05 * i)
		var by: float = [left_fold, right_fold, -left_fold, -right_fold, left_fold][i] * 0.45
		turns.append(Basis(Vector3.RIGHT, _order[5 + i] + own * 0.7 + by) * Basis(Vector3.UP, _order[i] + own + (_wind * 0.35 if i == 0 else 0.0) + by))
		shifts.append(SHIFTS[i] * wide)
		bound += SHIFTS[i].length() * wide
	var gem := Vector3(0.085, 0.15, 0.085) * size
	var fronts := PackedVector4Array()
	for s in _fronts:
		var hard := s.y * smoothstep(0.0, 0.15, s.x) * exp(-s.x * 0.62)
		fronts.append(Vector4(0.15 + s.x * s.w, hard, 0.30 * hard, s.z + 0.9 * s.x))
	while fronts.size() < 5:
		fronts.append(Vector4(0.1, 0, 0, 1))
	for p: Array in [["heart", Vector4(_core.x, _core.y, _core.z, (0.8 + 0.3 * _full) * (1.0 - 0.25 * _open))], ["folds", turns], ["shifts", shifts], ["bound", bound + 0.35 * size],
			["gem", gem], ["fronts", fronts], ["palms", palms], ["steps", steps], ["one", _tints[0]], ["two", _tints[1]], ["three", _tints[2]], ["night", _tints[3]],
			["ground", Body.ground], ["turn", _turn], ["run", _run], ["amp", _amp], ["wave", 2.4 * (1.0 + 0.4 * _hush)], ["late", _late * (1.0 - 0.7 * _hush)],
			["round_way", _round], ["ring", 7.8 + 1.6 * _open - 1.4 * _hush], ["rise", 1.5 * _open - 0.4 * _hush],
			["hush", _hush], ["full", _full], ["clock", _time]]:
		mats[0].set_shader_parameter(p[0], p[1])

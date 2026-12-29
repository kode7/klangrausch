extends Visual
## On a raft of dark glass through a tunnel whose walls carry the last seconds of the music. It
## leads from hall to hall: blossoms, a square temple, a labyrinth, and where a drop falls the
## tunnel tears open into a cage of ribs inside a far wider one, or into a cathedral. Whoever leans
## to a side, ducks or stretches flies into a bend that way. Open sounds widen it, dry ones close in.
## A fist takes hold of the wall, which comes towards it: pulled, it brings the listener forward hand
## over hand, and let go one glides on. A pinch puts light into the wall, blossoms that go by with it.
## Before a drop it holds its breath, and new colours race ahead through it when it falls. Loud
## passages are bright, quiet ones dark, and it takes seconds from one to the other.

const GENTLE := 1.5  # metres per second, for whoever gets sick easily
const CLOSED: Array[int] = [1, 3, 0]  # halls as in tunnel_deep.gdshader: temple, labyrinth, blossoms
const OPEN: Array[int] = [2, 4]  # cage, cathedral
const WIDE: Array[float] = [1.0, 1.35, 2.9, 1.15, 2.5]
const LINGER := 14.0  # seconds a hall lasts at least
const LONGEST := 32.0
const NEXT := 46.0  # metres ahead the next one begins, in the dark
const SIGHT := 58.0  # metres; what changes farther away nobody sees
const LOW := 0.35
const CLIMB := 5.0  # metres the tunnel moves for one of the hand
const DAWN := 0.15  # how much brighter it may get in a second, of 1

class Fist:
	var z := 0.0  # where the hand was a moment ago
	var pace := 0.0
	var a := 0.0  # what it holds: the angle, and the place along the way
	var s := 0.0


var _hall := 0
var _next := 0
var _gate := 0.0  # where the next one begins
var _coming := 0.0  # 1 once it is there
var _tears := false  # a drop opened it, right ahead
var _undo := false
var _since := 0.0
var _part := Audio.part
var _closed := 0
var _opened := 0
var _fists: Array[Fist] = [null, null]
var _grasp := 0.0  # 1 while they hold on
var _fling := 0.0  # metres per second the hands have given
var _pushes: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO]
var _blooms: Array[Vector4] = []
var _wait := 0.0
var _deck: MeshInstance3D
var _travel := 0.0
var _pace := 2.0
var _calm_pace := 2.0
var _now_loud := 0.0
var _usual_loud := 0.3
var _clock := 0.0
var _roll := 0.0
var _slack := 0.0  # the far end follows the roll later
var _room := 1.0  # how wide it is
var _ripple := 9.0  # seconds since the last snare, whose wave runs along the walls
var _hard := 0.0  # and how hard that was
var _snare := 0.0
var _glow := 0.5
var _glow_speed := 0.0
var _hues := Vector2(0.375, 0.0)  # how far the colours are turned: behind the wave of the last drop, and ahead of it
var _wave := -30.0  # metres it has come; the first one opens the flight
var _burst := 0.0  # how brightly it lights up the lines
var _fallen := Audio.drop
var _dance := 0.0  # follows the groove of the listener over seconds
var _loudest := 0.6
var _flight := 0.0  # of the light version


func build() -> void:
	room = true
	peaks = true
	lasting = ["_pace", "_calm_pace", "_now_loud", "_usual_loud", "_room", "_glow", "_loudest"]
	_travel = float(OS.get_environment("KR_TRAVEL")) + chance * 1024.0
	_clock = chance * 77.0  # once through all colours
	_flight = chance * 600.0
	if rich:
		sharpness = 0.7
		mesh(ball(40.0), "tunnel_deep").get_surface_override_material(0) \
			.set_shader_parameter("history", Audio.history)
	else:
		mesh(once("grid", grid.bind(144, 200)), "tunnel")
	var plate := PlaneMesh.new()
	plate.size = Vector2.ONE * 3.1
	_deck = mesh(plate, "deck", 6)
	link(["head.x", "head.y"], func(x: float, y: float) -> Vector2: return Vector2(x, y * 1.3)) \
		.dead(0.05).then(func(lean: Vector2) -> Vector2: return (lean / 0.3).limit_length()) \
		.back().smooth(0.55).to("steer")


## Flight speed follows how the music compares with its own last seconds: breakdowns
## drift, drops surge, and every kick gives a small push. With a dancer it breathes deeply.
func step(delta: float) -> void:
	var much := 0.5 if gentle else 1.0
	_deck.position.y = Body.ground
	mats[1].set_shader_parameter("steps", Body.steps)
	_dance = lerpf(_dance, Body.groove, 1.0 - exp(-delta / 3.0))
	var goal_room := lerpf(0.78, 1.42, Audio.wide) * (1.0 - 0.28 * much * Audio.tension) * (1.0 + 0.4 * much * Audio.drop)
	_room = lerpf(_room, goal_room, 1.0 - exp(-delta / 0.35))
	var breath := 0.5 - 0.5 * cos(Audio.clock.position * TAU / 8.0)
	mats[0].set_shader_parameter("room", clampf(_room * (1.0 + _dance * much * (0.10 + 0.22 * breath)), 0.80, 1.7))
	if not rich:
		_flight = fmod(_flight + delta * (GENTLE * 0.28 if gentle else (0.25 + Audio.energy * 1.6) * Audio.surge), 3600.0)
		mats[0].set_shader_parameter("flight", _flight)
		return
	# How loud it is for this track. Much too slow to flash, and nobody shall be dazzled in the dark.
	_loudest = maxf(lerpf(_loudest, Audio.energy, 1.0 - exp(-delta / (0.5 if Audio.energy > _loudest else 45.0))), 0.35)
	var goal_glow := clampf((Audio.energy / _loudest - 0.70) / 0.24, 0.2, 1.0) * (0.55 if gentle else 1.0) * (1.0 - 0.7 * Audio.tension)
	_glow_speed = lerpf(_glow_speed, clampf((goal_glow - _glow) / 0.8, -0.35, DAWN * much), 1.0 - exp(-delta / 0.5))
	_glow = clampf(_glow + _glow_speed * delta, 0.0, 1.0)
	_wave += delta * 26.0
	if Audio.drop > _fallen + 0.1 and _wave > 60.0:
		_wave = 0.0
		_hues = Vector2(_hues.x + 0.375, _hues.x)
		_lead(true)
	_fallen = Audio.drop
	_halls(delta)
	_burst = lerpf(_burst, Audio.drop * much, 1.0 - exp(-delta / 0.4))
	_ripple += delta
	if Audio.snare > _snare + 0.2:
		_ripple = 0.0
		_hard = Audio.snare
	_snare = Audio.snare
	mats[0].set_shader_parameter("ripple", Vector2(_ripple * 22.0, _hard * exp(-_ripple * 1.8)))
	_now_loud = lerpf(_now_loud, Audio.energy, 1.0 - exp(-delta / 0.25))
	_usual_loud = lerpf(_usual_loud, Audio.energy, 1.0 - exp(-delta / 9.0))
	var drive := clampf(_now_loud + (_now_loud / maxf(_usual_loud, 0.06) - 1.0) * 0.5, 0.0, 1.2)
	var goal := minf((0.9 + 4.0 * pow(drive, 1.4)) * (1.0 - 0.6 * Audio.tension) + 3.2 * Audio.drop, 7.0) * pow(2.0, 1.3 * clampf(pull, -1.0, 1.0))
	goal = minf(goal, 8.0)
	if gentle:
		_pace = lerpf(_pace, GENTLE, 1.0 - exp(-delta / 2.0))
	else:
		_pace = lerpf(_pace, goal, 1.0 - exp(-delta / (0.45 if goal > _pace else 0.9)))
	_travel = fposmod(_travel + delta * _climb(delta, _pace * lerpf(1.0, Audio.surge, 0.0 if gentle else 0.7)), 1024.0)
	_shine(delta)
	_calm_pace = lerpf(_calm_pace, _pace, 1.0 - exp(-delta / (0.15 if _pace > _calm_pace else 0.8)))  # the walls blur in time
	_clock += delta
	for p: Array in [["travel", _travel], ["halls", Vector4(_hall, _next, _gate, _coming)], ["pushes", PackedVector4Array(_pushes)], ["blooms", _lights()], ["calm_speed", _calm_pace],
			["clock", _clock], ["glow", _glow], ["hues", _hues], ["wave", _wave], ["burst", _burst], ["dance", _dance]]:
		mats[0].set_shader_parameter(p[0], p[1])
	mats[1].set_shader_parameter("glow", _glow)


# --- From hall to hall

## Decides what comes next. After a drop it is wide, otherwise close.
func _lead(drop := false) -> void:
	if drop and _next != _hall:
		if wrapf(_travel - _gate, -512.0, 512.0) > 10.0:  # it is through already
			_hall = _next
		else:
			_undo = not _tears
			return
	if _next != _hall or _since < (6.0 if drop else LINGER):
		return
	if drop:
		_next = OPEN[_opened % OPEN.size()]
		_opened += 1
	else:
		_next = CLOSED[_closed % CLOSED.size()]
		_closed += 1
	if _next == _hall:
		return
	_since = 0.0
	_tears = drop
	_coming = 0.0 if drop else 1.0
	_gate = fposmod(_travel + (13.0 if drop else NEXT), 1024.0)


func _halls(delta: float) -> void:
	_since += delta
	if _undo:  # what was coming gives way to what the drop opens
		_coming = maxf(_coming - delta / 0.4, 0.0)
		if _coming == 0.0:
			_undo = false
			_next = _hall
			_since = 99.0
			_lead(true)
	elif _tears and _next != _hall:
		_coming = minf(_coming + delta / (2.0 if gentle else 0.9), 1.0)
	if _next != _hall and wrapf(_travel - _gate, -512.0, 512.0) > SIGHT:  # it lies far behind
		_hall = _next
		_coming = 0.0
	var near_drop := Audio.score.coming(Score.DROP, Audio.clock.time + Audio.offset) < 15.0
	if not near_drop and (Audio.part != _part or _since > LONGEST):
		_lead()
	_part = Audio.part


func _wide(s: float) -> float:
	var k := _coming * smoothstep(-5.0, 5.0, wrapf(s - _gate, -512.0, 512.0))
	return lerpf(WIDE[_hall], WIDE[_next], k)


## As in the shader: where the middle of the tunnel runs.
static func _course(s: float) -> Vector2:
	const W := TAU / 1024.0
	return Vector2(sin(s * W * 9.0) * 1.9 + sin(s * W * 21.0) * 0.55, cos(s * W * 7.0) * 1.5 + sin(s * W * 17.0) * 0.6)


func _middle(z: float) -> Vector2:
	var bend: Vector2 = mats[0].get_shader_parameter("steer") if mats[0].get_shader_parameter("steer") else Vector2.ZERO
	return _course(_travel - z) - _course(_travel) + (_course(_travel + 0.5) - _course(_travel - 0.5)) * z + bend * 0.6 * (sqrt(z * z + 25.0) - 5.0) - Vector2(0, LOW)


# --- The hands

func _there(hand: int) -> bool:
	return rich and GpuSim.hands.size() > hand and GpuSim.hands[hand].on > 0.0 and host.leading(self)


## Where a hand points at the wall: the angle, and how many metres ahead.
func _touch(hand: int) -> Vector2:
	var at: Vector3 = (GpuSim.hands[hand].from as Vector3) - global_position
	var way := ((GpuSim.hands[hand].to as Vector3) - (GpuSim.hands[hand].from as Vector3)).normalized()
	var off := Vector2.ZERO
	var square := false
	for i in 16:
		off = Vector2(at.x, at.y) - _middle(at.z)
		square = _gated(_travel - at.z) == 1
		var free := 2.45 * _wide(_travel - at.z) * _room - (maxf(absf(off.x), absf(off.y)) if square else off.length())
		if free < 0.08 or absf(at.z) > 15.0:
			break
		at += way * free * 0.85
	return Vector2(_around(off) if square else atan2(off.x, -off.y), -at.z)


## Which hall this place belongs to.
func _gated(s: float) -> int:
	return _next if _coming * smoothstep(-5.0, 5.0, wrapf(s - _gate, -512.0, 512.0)) > 0.5 else _hall


## The angle as the shader counts it in the square hall: evenly along the sides.
static func _around(off: Vector2) -> float:
	var b := off.abs()
	var f := minf(b.x, b.y) / maxf(maxf(b.x, b.y), 0.001) * PI / 4.0
	f = f if b.x < b.y else PI / 2.0 - f
	f = f if off.y < 0.0 else PI - f
	return -f if off.x < 0.0 else f


func catch(hand: int) -> bool:
	if not _there(hand):
		return false
	var f := Fist.new()
	var at := _touch(hand)
	f.z = (GpuSim.hands[hand].from as Vector3).z
	f.a = at.x
	f.s = _travel + at.y
	_fists[hand] = f
	return true


func holding(hand: int) -> bool:
	return _fists[hand] != null


## The flight, with what the hands make of it: metres per second.
func _climb(delta: float, pace: float) -> float:
	var held := 0
	var given := 0.0
	for i in 2:
		var f := _fists[i]
		if f == null:
			continue
		if not (_there(i) and host.grips[i]):
			host.plopped.emit(i)
			_fists[i] = null
			continue
		var z := (GpuSim.hands[i].from as Vector3).z
		f.pace = lerpf(f.pace, clampf((z - f.z) / maxf(delta, 0.004), -2.5, 2.5), 1.0 - exp(-delta / 0.06))
		f.z = z
		given += f.pace
		held += 1
	if held > 0:
		var most := 3.5 if gentle else 9.0
		var goal := clampf(given / held * CLIMB, -0.5 * most, most)
		_fling = lerpf(_fling, goal, 1.0 - exp(-delta / 0.10))
		_grasp = lerpf(_grasp, 1.0, 1.0 - exp(-delta / 0.18))
	else:
		_fling *= exp(-delta / 1.5)
		_grasp = lerpf(_grasp, 0.0, 1.0 - exp(-delta / 0.6))
	return pace * (1.0 - 0.75 * _grasp) + _fling


## The light of a pinch, and what the wall does under the hands.
func _shine(delta: float) -> void:
	_wait -= delta
	for i in 2:
		var goal := 0.0
		var hot := 0.0
		var f := _fists[i]
		if f:
			_pushes[i].x = f.a
			_pushes[i].y = wrapf(f.s - _travel, -512.0, 512.0)
			goal = -0.85
			hot = 0.55
		elif _there(i) and GpuSim.hands[i].grab > 0.5:
			var at := _touch(i)
			if absf(_pushes[i].z) < 0.03:
				_pushes[i].x = at.x
				_pushes[i].y = at.y
			_pushes[i].x += wrapf(at.x - _pushes[i].x, -PI, PI) * (1.0 - exp(-delta / 0.08))
			_pushes[i].y = lerpf(_pushes[i].y, at.y, 1.0 - exp(-delta / 0.10))
			goal = 0.75
			hot = 1.0
			if _wait <= 0.0:
				_wait = 0.36
				_blooms.push_front(Vector4(at.x, fposmod(_travel + at.y, 1024.0), 1.0, 0.0))
				if _blooms.size() > 12:
					_blooms.pop_back()
		_pushes[i].z = lerpf(_pushes[i].z, goal, 1.0 - exp(-delta / (0.10 if goal != 0.0 else 0.35)))
		if goal == 0.0 and absf(_pushes[i].z) < 0.01:
			_pushes[i].z = 0.0
		_pushes[i].w = lerpf(_pushes[i].w, hot, 1.0 - exp(-delta / 0.15))
	for i in _blooms.size():
		_blooms[i].w += delta
	while not _blooms.is_empty() and _blooms[-1].w > 9.0:
		_blooms.pop_back()


func _lights() -> PackedVector4Array:
	var out := PackedVector4Array(_blooms)
	for i in out.size():
		out[i].z *= smoothstep(0.0, 0.10, out[i].w)
	out.resize(12)
	return out


func turned(delta: float) -> void:
	if not rich:
		return
	var by := (spin.z - 0.6 * spin.y) * delta
	_roll = fposmod(_roll + by, TAU)
	_slack = (_slack + by) * exp(-delta / 1.6)
	mats[0].set_shader_parameter("roll", _roll)
	mats[0].set_shader_parameter("coil", clampf(-_slack / 14.0, -0.12, 0.12))

extends Visual
## A flight through a tunnel whose walls carry the last seconds of the music. Whoever leans to
## a side, ducks or stretches flies into a bend that way. Open sounds widen it, dry ones close in.
## A fist holds on to the walls: pulled, they bring the listener forward, pushed away they slow the flight.
## Before a drop it holds its breath; the drop throws it wide open, and new colours race ahead
## through it. Loud passages are bright, quiet ones dark, and it takes seconds from one to the other.

const GENTLE := 1.5  # metres per second, for whoever gets sick easily
const DAWN := 0.15  # how much brighter it may get in a second, of 1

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
	link(["head.x", "head.y"], func(x: float, y: float) -> Vector2: return Vector2(x, y * 1.3)) \
		.dead(0.05).then(func(lean: Vector2) -> Vector2: return (lean / 0.3).limit_length()) \
		.back().smooth(0.55).to("steer")


## Flight speed follows how the music compares with its own last seconds: breakdowns
## drift, drops surge, and every kick gives a small push. With a dancer it breathes deeply.
func step(delta: float) -> void:
	var much := 0.5 if gentle else 1.0
	_dance = lerpf(_dance, Body.groove, 1.0 - exp(-delta / 3.0))
	var goal_room := lerpf(0.78, 1.42, Audio.wide) * (1.0 - 0.28 * much * Audio.tension) * (1.0 + 0.4 * much * Audio.drop)
	_room = lerpf(_room, goal_room, 1.0 - exp(-delta / 0.35))
	var breath := 0.5 - 0.5 * cos(Audio.clock.position * TAU / 8.0)
	mats[0].set_shader_parameter("room", clampf(_room * (1.0 + _dance * much * (0.10 + 0.22 * breath)), 0.7, 1.9))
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
	_fallen = Audio.drop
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
	var goal := minf((0.7 + 4.0 * pow(drive, 1.4)) * (1.0 - 0.6 * Audio.tension) + 3.2 * Audio.drop, 7.0) * pow(2.0, 1.3 * clampf(pull, -1.0, 1.0))
	goal = minf(goal, 8.0)
	if gentle:
		_pace = lerpf(_pace, GENTLE, 1.0 - exp(-delta / 2.0))
	else:
		_pace = lerpf(_pace, goal, 1.0 - exp(-delta / (0.45 if goal > _pace else 0.9)))
	_travel = fposmod(_travel + delta * _pace * lerpf(1.0, Audio.surge, 0.0 if gentle else 0.7), 1024.0)
	_calm_pace = lerpf(_calm_pace, _pace, 1.0 - exp(-delta / (0.15 if _pace > _calm_pace else 0.8)))  # the walls blur in time
	_clock += delta
	for p: Array in [["travel", _travel], ["speed", _pace], ["calm_speed", _calm_pace],
			["clock", _clock], ["glow", _glow], ["hues", _hues], ["wave", _wave], ["burst", _burst], ["dance", _dance]]:
		mats[0].set_shader_parameter(p[0], p[1])


func turned(delta: float) -> void:
	if not rich:
		return
	var by := (spin.z - 0.6 * spin.y) * delta
	_roll = fposmod(_roll + by, TAU)
	_slack = (_slack + by) * exp(-delta / 1.6)
	mats[0].set_shader_parameter("roll", _roll)
	mats[0].set_shader_parameter("coil", clampf(-_slack / 14.0, -0.12, 0.12))

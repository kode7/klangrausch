extends Visual
## A flight through a tunnel whose walls carry the last seconds of the music. Whoever leans to
## a side, ducks or stretches flies into a bend that way. Open sounds widen it, dry ones close in,
## and before a drop it holds its breath. Loud passages are bright, quiet ones dark.

const GENTLE := 1.5  # metres per second, for whoever gets sick easily

var _travel := float(OS.get_environment("KR_TRAVEL"))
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
var _loudest := 0.6
var _flight := 0.0  # of the light version


func build() -> void:
	peaks = true
	lasting = ["_travel", "_pace", "_calm_pace", "_now_loud", "_usual_loud", "_clock", "_room", "_glow", "_loudest", "_flight"]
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
## drift, drops surge, and every kick gives a small push.
func step(delta: float) -> void:
	var goal_room := lerpf(0.78, 1.42, Audio.wide) * (1.0 - 0.2 * Audio.tension) * (1.0 + 0.15 * Audio.drop)
	_room = lerpf(_room, goal_room, 1.0 - exp(-delta / 0.35))
	mats[0].set_shader_parameter("room", clampf(_room, 0.7, 1.6))
	if not rich:
		_flight = fmod(_flight + delta * (GENTLE * 0.28 if gentle else (0.25 + Audio.energy * 1.6) * Audio.surge), 3600.0)
		mats[0].set_shader_parameter("flight", _flight)
		return
	# How loud it is for this track. Too slow to flash.
	_loudest = maxf(lerpf(_loudest, Audio.energy, 1.0 - exp(-delta / (0.5 if Audio.energy > _loudest else 45.0))), 0.35)
	var goal_glow := clampf((Audio.energy / _loudest - 0.70) / 0.24, 0.2, 1.0) * (1.0 - 0.7 * Audio.tension) + 0.5 * Audio.drop
	_glow = lerpf(_glow, minf(goal_glow, 1.0), 1.0 - exp(-delta / 1.5))
	_ripple += delta
	if Audio.snare > _snare + 0.2:
		_ripple = 0.0
		_hard = Audio.snare
	_snare = Audio.snare
	mats[0].set_shader_parameter("ripple", Vector2(_ripple * 22.0, _hard * exp(-_ripple * 1.8)))
	_now_loud = lerpf(_now_loud, Audio.energy, 1.0 - exp(-delta / 0.25))
	_usual_loud = lerpf(_usual_loud, Audio.energy, 1.0 - exp(-delta / 9.0))
	var drive := clampf(_now_loud + (_now_loud / maxf(_usual_loud, 0.06) - 1.0) * 0.5, 0.0, 1.2)
	var goal := minf((0.7 + 4.0 * pow(drive, 1.4)) * (1.0 - 0.6 * Audio.tension) + 2.0 * Audio.drop, 6.0)
	if gentle:
		_pace = lerpf(_pace, GENTLE, 1.0 - exp(-delta / 2.0))
	else:
		_pace = lerpf(_pace, goal, 1.0 - exp(-delta / (0.45 if goal > _pace else 0.9)))
	_travel = fposmod(_travel + delta * _pace * lerpf(1.0, Audio.surge, 0.0 if gentle else 0.7), 1024.0)
	_calm_pace = lerpf(_calm_pace, _pace, 1.0 - exp(-delta / 0.8))
	_clock += delta
	for p: Array in [["travel", _travel], ["speed", _pace], ["calm_speed", _calm_pace],
			["clock", _clock], ["glow", _glow]]:
		mats[0].set_shader_parameter(p[0], p[1])


func turned(delta: float) -> void:
	if not rich:
		return
	var by := (spin.z - 0.6 * spin.y) * delta
	_roll = fposmod(_roll + by, TAU)
	_slack = (_slack + by) * exp(-delta / 1.6)
	mats[0].set_shader_parameter("roll", _roll)
	mats[0].set_shader_parameter("coil", clampf(-_slack / 14.0, -0.12, 0.12))

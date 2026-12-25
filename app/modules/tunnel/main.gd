extends Visual
## A flight through a tunnel whose walls carry the last seconds of the music. Whoever leans to
## a side, ducks or stretches flies into a bend that way.

var _travel := float(OS.get_environment("KR_TRAVEL"))
var _pace := 2.0
var _calm_pace := 2.0
var _now_loud := 0.0
var _usual_loud := 0.3
var _clock := 0.0
var _roll := 0.0
var _slack := 0.0  # the far end follows the roll later


func build() -> void:
	lasting = ["_travel", "_pace", "_calm_pace", "_now_loud", "_usual_loud", "_clock"]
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
	if not rich:
		return
	_now_loud = lerpf(_now_loud, Audio.energy, 1.0 - exp(-delta / 0.25))
	_usual_loud = lerpf(_usual_loud, Audio.energy, 1.0 - exp(-delta / 9.0))
	var drive := clampf(_now_loud + (_now_loud / maxf(_usual_loud, 0.06) - 1.0) * 0.5, 0.0, 1.2)
	var goal := 0.7 + 4.0 * pow(drive, 1.4)
	_pace = lerpf(_pace, goal, 1.0 - exp(-delta / (0.45 if goal > _pace else 0.9)))
	_travel = fposmod(_travel + delta * _pace * lerpf(1.0, Audio.surge, 0.7), 1024.0)
	_calm_pace = lerpf(_calm_pace, _pace, 1.0 - exp(-delta / 0.8))
	_clock += delta
	for p: Array in [["travel", _travel], ["speed", _pace], ["calm_speed", _calm_pace],
			["clock", _clock]]:
		mats[0].set_shader_parameter(p[0], p[1])


func turned(delta: float) -> void:
	if not rich:
		return
	var by := (spin.z - 0.6 * spin.y) * delta
	_roll = fposmod(_roll + by, TAU)
	_slack = (_slack + by) * exp(-delta / 1.6)
	mats[0].set_shader_parameter("roll", _roll)
	mats[0].set_shader_parameter("coil", clampf(-_slack / 14.0, -0.12, 0.12))

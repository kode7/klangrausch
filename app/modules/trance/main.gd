extends Visual
## Woven patterns in slow, deep breaths.

var _time := float(OS.get_environment("KR_TRANCE"))  # start time, for tests
var _drift := 0.0
var _breath := 0.0


func build() -> void:
	sharpness = 1.0
	roam = 0.5  # its innermost shell is 1.3 m away
	lasting = ["_time", "_drift", "_breath"]
	mesh(ball(40.0), "trance").get_surface_override_material(0) \
		.set_shader_parameter("shells", 14.0 if rich else 5.0)


## Music may only push slowly here: the smoothing (time constant 0.9 s) keeps every
## brightness change far below three per second, whatever is playing.
func step(delta: float) -> void:
	_breath += (clampf(Audio.energy * 1.3, 0.0, 1.0) - _breath) * (1.0 - exp(-delta / 0.9))
	_time += delta
	_drift += delta * (0.05 + 0.13 * _breath) * lerpf(1.0, Audio.surge, 0.5)
	var place := fposmod(_time / 22.0, 4.0)
	var form := Vector4.ZERO
	form[int(place)] = 1.0 - smoothstep(0.45, 1.0, fposmod(place, 1.0))
	form[(int(place) + 1) % 4] = 1.0 - form[int(place)]
	for p: Array in [["form", form], ["drift", _drift], ["breath", _breath], ["clock", _time]]:
		mats[0].set_shader_parameter(p[0], p[1])

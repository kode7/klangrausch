extends Visual
## Woven patterns in slow, deep breaths.

const STAY := Vector2(18.0, 40.0)  # seconds from one form to the next: at least, and at most
const MELT := 12.0  # seconds one takes to become the other

var _time := float(OS.get_environment("KR_TRANCE"))  # start time, for tests
var _form := int(_time / 22.0)
var _since := maxf(fmod(_time, 22.0), float(_time == 0.0) * MELT)  # seconds since this form began to appear
var _part := Audio.part
var _drift := 0.0
var _breath := 0.0
var _usual := 0.5  # how loud this piece mostly is


func build() -> void:
	sharpness = 1.0
	roam = 0.5  # its innermost shell is 1.3 m away
	lasting = ["_time", "_drift", "_breath", "_form", "_since", "_usual"]
	mesh(ball(40.0), "trance").get_surface_override_material(0) \
		.set_shader_parameter("shells", 14.0 if rich else 5.0)


## Music may only push slowly here: the smoothing (time constant 0.9 s) keeps every
## brightness change far below three per second, whatever is playing.
func step(delta: float) -> void:
	# It breathes with what is louder or quieter than the rest of the piece, or it would hold its
	# breath all through a loud one.
	_usual = lerpf(_usual, Audio.energy, 1.0 - exp(-delta / 30.0))
	_breath += (clampf(0.6 + 1.6 * (Audio.energy / maxf(_usual, 0.1) - 1.0), 0.0, 1.0) - _breath) * (1.0 - exp(-delta / 0.9))
	_time += delta
	_drift += delta * (0.05 + 0.13 * _breath) * lerpf(1.0, Audio.surge, 0.5)
	# A new part of the music brings the next form.
	_since += delta
	if _since > STAY.y or (_part != Audio.part and _since > STAY.x):
		_form = (_form + 1) % 4
		_since = 0.0
	_part = Audio.part
	var form := Vector4.ZERO
	form[_form] = smoothstep(0.0, MELT, _since)
	form[posmod(_form - 1, 4)] = 1.0 - form[_form]
	for p: Array in [["form", form], ["drift", _drift], ["breath", _breath], ["clock", _time]]:
		mats[0].set_shader_parameter(p[0], p[1])

extends Visual
## A fractal ball between mirrors.

const CLOSES := 7.0  # seconds
const OPENS := 10.0
const STAY := [12.0, 24.0]  # seconds at least that the mirrors are away, that they are there
const LONGEST := [26.0, 60.0]  # and at most, for music without sections

var _time := float(OS.get_environment("KR_FRACTAL"))
var _there := false  # the mirrors: closing in, or already here
var _since := 22.0  # seconds since that changed; long enough for the mirrors to come soon
var _shut := 0.0
var _part := Audio.part


func build() -> void:
	sharpness = 0.7 if rich else 1.0
	lasting = ["_time", "_there", "_since", "_shut"]
	edges = true
	mesh(ball(40.0), "fractal")


## One ball at first; soon mirrors close in from all sides until twelve of them, merging and
## parting, surround the listener. They come and go where the music turns a page.
func step(delta: float) -> void:
	_time += delta
	_since += delta
	var turned_page := Audio.part != _part
	_part = Audio.part
	if _since > (STAY if turned_page else LONGEST)[int(_there)]:
		_there = not _there
		_since = 0.0
	_shut = move_toward(_shut, float(_there), delta / (CLOSES if _there else OPENS))
	mats[0].set_shader_parameter("mirror", smoothstep(0.0, 1.0, _shut))
	mats[0].set_shader_parameter("clock", _time)

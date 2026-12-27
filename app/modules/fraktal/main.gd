extends Visual
## A fractal ball between mirrors. Before a drop it closes like a bud, alone or in every mirror;
## when that falls it springs open and grows on into the next shape.

const CLOSES := 7.0  # seconds
const OPENS := 10.0
const STAY := [12.0, 24.0]  # seconds at least that the mirrors are away, that they are there
const LONGEST := [26.0, 60.0]  # and at most, for music without sections

var _time := float(OS.get_environment("KR_FRACTAL"))
var _there := false  # the mirrors: closing in, or already here
var _since := 22.0  # seconds since that changed; long enough for the mirrors to come soon
var _shut := 0.0
var _part := Audio.part
var _bud := 0.0  # how far it has closed
var _open := 0.0  # how far the last drop has opened it
var _size := 1.0
var _speed := 0.0  # of that
var _leap := 0.0  # how far drops have carried it from shape to shape


func build() -> void:
	sharpness = 0.7 if rich else 1.0
	peaks = true
	lasting = ["_time", "_there", "_since", "_shut", "_leap"]
	edges = true
	mesh(ball(40.0), "fractal")


## One ball at first; soon mirrors close in from all sides until twelve of them, merging and
## parting, surround the listener. They come and go where the music turns a page. A drop that is
## coming calls them too, just in time, and as long as it rings they stay.
func step(delta: float) -> void:
	_bloom(minf(delta, 0.05))
	_time += delta * (1.0 - 0.7 * _bud)
	_since += delta
	var coming := Audio.tension > 0.02
	var turn := Audio.part != _part or (coming and not _there)
	_part = Audio.part
	if _since > (STAY if turn else LONGEST)[int(_there)] and not (_there and (coming or Audio.drop > 0.1)):
		_there = not _there
		_since = 0.0
	_shut = move_toward(_shut, float(_there), delta / (CLOSES if _there else OPENS))
	mats[0].set_shader_parameter("mirror", smoothstep(0.0, 1.0, _shut))
	mats[0].set_shader_parameter("clock", _time)
	mats[0].set_shader_parameter("size", _size)
	mats[0].set_shader_parameter("away", 0.30 * sin(_time * 0.55) * (1.0 - minf(_bud + _open, 1.0)))
	mats[0].set_shader_parameter("leap", _leap)


func _bloom(delta: float) -> void:
	var much := 0.5 if gentle else 1.0
	var fell := Audio.drop * much
	# When the drop does not come after all, it opens slowly.
	var goal := Audio.tension * much * (1.0 - fell)
	_bud = lerpf(_bud, goal, 1.0 - exp(-delta / (0.25 if goal > _bud or Audio.drop > 0.1 else 1.6)))
	_open = lerpf(_open, fell, 1.0 - exp(-delta / (0.15 if fell > _open else 3.0)))
	_leap += delta * (3.0 * fell - _bud)
	_speed += (((1.0 - 0.45 * _bud) * (1.0 + 0.3 * _open) - _size) * 25.0 - _speed * 7.5) * delta
	_size += _speed * delta

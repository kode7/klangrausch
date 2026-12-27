extends Visual
## Mirrors folded in 3D, all around the listener. Turning a raised hand turns the mirrors
## against each other, as in the tube of a real one: the left one the large shapes, the right
## one what is inside them. Before a drop more mirrors close in and cut the pattern into a finer
## and finer mosaic; when that falls they spring apart and its rings turn against each other.

var _close := 0.0
var _open := 0.0
var _narrow := 0.0  # 1: the mirrors are close, below 0: farther apart than usual
var _speed := 0.0  # of that
var _whirl := 0.0  # how far drops have turned the rings
var _flow := 0.0  # how far they are ahead of the music on their way outwards


func build() -> void:
	room = true
	peaks = true
	lasting = ["_whirl", "_flow"]
	sharpness = 0.7 if rich else 1.0
	edges = true
	roam = 0.4  # from the side the ridges fray
	mesh(ball(40.0), "look")
	link("left.roll").only("left.raised").unless_held().dead(0.1).spring(0.7, 0.8).to("outer")
	link("right.roll").only("right.raised").unless_held().dead(0.1).spring(0.7, 0.8).to("inner")


func step(delta: float) -> void:
	delta = minf(delta, 0.05)
	var much := 0.5 if gentle else 1.0
	var fell := Audio.drop * much
	var goal := Audio.tension * much * (1.0 - fell)
	# When the drop does not come after all, it opens slowly.
	_close = lerpf(_close, goal, 1.0 - exp(-delta / (0.25 if goal > _close or Audio.drop > 0.1 else 1.6)))
	_open = lerpf(_open, fell, 1.0 - exp(-delta / (0.15 if fell > _open else 1.5)))
	_speed += ((_close - _open - _narrow) * 20.0 - _speed * 7.5) * delta
	_narrow += _speed * delta
	_whirl = fposmod(_whirl + delta * 0.8 * _open, TAU * 10.0)
	_flow += delta * (1.5 * _open - 1.2 * _close)
	for p: Array in [["narrow", _narrow], ["whirl", _whirl], ["flow", _flow]]:
		mats[0].set_shader_parameter(p[0], p[1])

extends Visual
## Mirrors folded in 3D, all around the listener. Turning a raised hand turns the mirrors
## against each other, as in the tube of a real one: the left one the large shapes, the right
## one what is inside them. Hands that move leave rings of light in all the mirrors, a pinch makes
## them burn. A fist has hold of the relief: drawn back, its ridges come out to within reach, pushed
## away, they sink far into the wall. Before a drop more mirrors close in and cut the pattern into a
## finer and finer mosaic; when that falls they spring apart and its rings turn against each other.

const GAIN := 3.0  # all of it with 33 centimetres of the arm, either way
const STAYS := 2.0  # seconds it stays as it was left

var _palms: Array[Vector4] = [Vector4(0, 0, -1, 0), Vector4(0, 0, -1, 0)]
var _close := 0.0
var _open := 0.0
var _narrow := 0.0  # 1: the mirrors are close, below 0: farther apart than usual
var _speed := 0.0  # of that
var _whirl := 0.0  # how far drops have turned the rings
var _bulge := 0.0  # 1: the relief has come out all the way, -1: it has sunk back
var _want := 0.0
var _was: Array[float] = [-1.0, -1.0]  # how far each fist was from the chest in the last frame, -1 while it is open
var _left := 99.0  # seconds since the last one opened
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
	_shine(delta)
	_draw_out(delta)
	var clock := Audio.clock
	mats[0].set_shader_parameter("pulse", fposmod(clock.position / 2.0, 1.0) if clock.confidence > 0.35 else fposmod(Time.get_ticks_msec() * 0.001, 1.0))
	for p: Array in [["narrow", _narrow], ["whirl", _whirl], ["flow", _flow], ["bulge", _bulge],
			["near", lerpf(2.4, 1.35 if not gentle else 1.8, _bulge) if _bulge > 0.0 else lerpf(2.4, 4.4, -_bulge)], ["deep", lerpf(4.8, 9.0, maxf(-_bulge, 0.0))]]:
		mats[0].set_shader_parameter(p[0], p[1])


## The relief follows the fist to the hand's breadth, and the wall stays where it is while nobody
## holds it. Letting go and taking hold again goes on from there.
func _draw_out(delta: float) -> void:
	var chest: Vector3 = (Body.read("head.place") as Vector3) + Vector3(0, -0.2, 0)
	_left += delta
	for i in 2:
		if GpuSim.hands.size() <= i or GpuSim.hands[i].on == 0.0 or not host.grips[i] or not host.leading(self):
			_was[i] = -1.0
			continue
		var far := ((GpuSim.hands[i].from as Vector3) - global_position).distance_to(chest)
		if _was[i] >= 0.0:
			_want = clampf(_want + (_was[i] - far) * GAIN, -1.0, 1.0)
		_was[i] = far
		_left = 0.0
	if _left > STAYS:
		_want *= exp(-delta / 2.5)
	_bulge = lerpf(_bulge, _want, 1.0 - exp(-delta / 0.09))


## A hand that moves is always seen. It fades slowly when it rests.
func _shine(delta: float) -> void:
	for i in 2:
		var goal := 0.0
		var side: String = ["left", "right"][i]
		if GpuSim.hands.size() > i and GpuSim.hands[i].on > 0.0 and host.leading(self):
			goal = maxf(0.22 + 0.45 * smoothstep(0.08, 0.5, Body.read(side + ".speed") as float), 0.0)
			var way := ((GpuSim.hands[i].to as Vector3) - global_position).normalized()
			var now := Vector3(_palms[i].x, _palms[i].y, _palms[i].z)
			now = way if _palms[i].w < 0.02 else now.lerp(way, 1.0 - exp(-delta / 0.22)).normalized()
			_palms[i] = Vector4(now.x, now.y, now.z, _palms[i].w)
		goal = maxf(goal, host.lamps[i].w)
		_palms[i].w = lerpf(_palms[i].w, goal, 1.0 - exp(-delta / (0.25 if goal > _palms[i].w else 1.6)))
	mats[0].set_shader_parameter("palms", _palms)

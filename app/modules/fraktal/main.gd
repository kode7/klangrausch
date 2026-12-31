extends Visual
## A fractal ball between mirrors. Before a drop it closes like a bud, alone or in every mirror;
## when that falls it springs open and grows on into the next shape. A hand turns it like a globe as
## long as it is alone, later the whole room of mirrors. Two raised hands press it together and
## pull it apart, and with that its petals.

const CLOSES := 7.0  # seconds
const OPENS := 10.0
const STAY := [12.0, 24.0]  # seconds at least that the mirrors are away, that they are there
const LONGEST := [26.0, 60.0]  # and at most, for music without sections
const AHEAD := 2.15  # metres to the ball when it is alone
const NEAR := 0.45  # how far the mirrors have come when there is more to see than the one ball
const CHAMBER := Basis(Vector3(-0.850651, 0, 0.525731), Vector3.UP, Vector3(-0.525731, 0, -0.850651))  # from the room into it, see aim()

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
var _apart := 0.5  # how far two hands have pulled it apart: 0 a bud, 1 many petals
var _globe := Node3D.new()  # where the ball is
var _own := Basis.IDENTITY  # how the ball has been turned, and how the room
var _room := Basis.IDENTITY
var _shades := 0.0  # 1: every reflection in a colour of its own
var _dance := 0.0  # follows the groove of the listener over seconds


func build() -> void:
	sharpness = 0.7 if rich else 1.0
	peaks = true
	lasting = ["_time", "_there", "_since", "_shut"]
	edges = true
	mesh(ball(40.0), "fractal")
	_leap = chance * 90.0
	mats[0].set_shader_parameter("tint", chance)
	add_child(_globe)
	link("hands.apart").only("hands.raised").unless_held().span(0.15, 0.9).smooth(2.5).to("_apart")  # slowly: petals that come and go on the beat flicker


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
	mats[0].set_shader_parameter("size", _size * lerpf(0.78, 1.14, _apart))
	mats[0].set_shader_parameter("apart", _apart)
	mats[0].set_shader_parameter("away", 0.30 * sin(_time * 0.55) * (1.0 - minf(_bud + _open, 1.0)))
	mats[0].set_shader_parameter("leap", _leap)
	mats[0].set_shader_parameter("dance", _dance)
	_dance = lerpf(_dance, Body.groove, 1.0 - exp(-delta / 3.0))
	_globe.position = Vector3(0, 0, -AHEAD * pow(2.0, -0.6 * pull))
	pinned = _globe if _shut < NEAR else null
	room = pinned == null  # one stands among the mirrors


## What the hands turn is the ball while it is alone, and the room once the mirrors are near.
func turned(delta: float) -> void:
	var share := smoothstep(NEAR, 0.8, _shut)
	if spin.length() > 0.0005:
		_own = (Basis(spin.normalized(), spin.length() * delta * (1.0 - share)) * _own).orthonormalized()
		_room = (Basis(spin.normalized(), spin.length() * delta * share) * _room).orthonormalized()
	_room = (_room * Basis(CHAMBER.inverse() * Vector3.BACK, -0.05 * delta * share)).orthonormalized()
	_shades = move_toward(_shades, float(_there), delta)
	if not _there and _shut > 0.0 and _shades == 0.0:
		# The ball that stays has to be the one ahead. Twelve look alike: the nearest will do.
		if _shut > 0.8:
			_room = _nearest(_room)
		var left := (_shut - NEAR) * OPENS
		_room = _room.slerp(Basis.IDENTITY, minf(delta / maxf(left, delta), 1.0) * smoothstep(0.9, 0.75, _shut)) if left > 0.0 else Basis.IDENTITY
	mats[0].set_shader_parameter("room", _room)
	mats[0].set_shader_parameter("ball", CHAMBER * _own.inverse() * CHAMBER.inverse())
	mats[0].set_shader_parameter("shades", _shades)


## Among all turns of the room that show the same picture, the one that has turned least.
func _nearest(room: Basis) -> Basis:
	var best := room
	for same: Basis in once("same", _alike):
		if (room * same).get_rotation_quaternion().get_angle() < best.get_rotation_quaternion().get_angle() - 0.001:
			best = room * same
	return best


## The sixty turns of an icosahedron, out of pairs of its mirrors.
static func _alike() -> Array[Basis]:
	var mirror := func(n: Vector3) -> Basis:
		return Basis(Vector3.RIGHT - 2.0 * n * n.x, Vector3.UP - 2.0 * n * n.y, Vector3.BACK - 2.0 * n * n.z)
	var across: Basis = mirror.call(Vector3(-0.5, -0.809017, 0.309017))
	var all: Array[Basis] = [Basis.IDENTITY]
	var i := 0
	while i < all.size():
		for n: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			var next := all[i] * across * (mirror.call(n) as Basis)
			if not all.any(func(b: Basis) -> bool: return b.is_equal_approx(next)):
				all.append(next)
		i += 1
	for k in all.size():
		all[k] = CHAMBER.inverse() * all[k] * CHAMBER
	return all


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

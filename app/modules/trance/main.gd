extends Visual
## Woven patterns in slow, deep breaths. While a drop is coming the stream comes to rest and the
## layers close up, and by the time it falls the next form has grown out of the last: with that the
## stream sets in again. Quiet music leaves thin bands in the dark, loud music fills them. Where a
## hand points, another eye opens in its own colours, and the pattern winds around it: to the left
## for the left hand, to the right for the right one. The eye takes after the hand: spiral arms for
## stretched fingers, a whirl that runs into a fist, a blossom for spread fingers, and all the rest
## slowly turns towards the same pattern. A fist also takes hold of the stream: pulled, it comes
## nearer faster, pushed away it turns back. All of it takes its time, only the hands are
## answered within a second.

const STAY := Vector2(18.0, 40.0)  # seconds from one form to the next: at least, and at most
const MELT := 12.0  # seconds one takes to become the other
const HURRY := 6.0  # and at least, to be ready when a drop falls

var _time := float(OS.get_environment("KR_TRANCE"))  # start time, for tests
var _form := int(_time / 22.0)
var _since := maxf(fmod(_time, 22.0), float(_time == 0.0) * MELT)  # seconds since this form began to appear
var _melt := minf(_since / MELT, 1.0)  # how far it has come
var _part := Audio.part
var _hush := 0.0  # before a drop: 1 is a held breath
var _swing := 0.0  # after one: the stream has set in
var _deep := 0.75  # how far the layers lie apart
var _drift := 0.0
var _breath := 0.0
var _usual := 0.5  # how loud this piece mostly is
var _full := 0.3  # how loud it is right now, whatever is usual
var _dance := 0.0  # moves along with the beat, unhurried
var _signs: Array[Vector4] = [Vector4(0, 0, 0, 1), Vector4(0, 0, 0, 1)]  # for each hand: a fist, spread fingers, what has streamed out of its eye, how large that is
var _shaped := Vector2.ZERO  # how far fists and spread fingers have changed all of it
var _eyes: Array[Vector4] = [Vector4(0, 0, -1, 0), Vector4(0, 0, -1, 0)]  # where they are, and how far open


func build() -> void:
	room = true
	made_of = PIXELS
	peaks = true
	roam = 0.5  # its innermost shell is 1.3 m away
	lasting = ["_usual", "_full"]
	_time += chance * 400.0
	_form = (_form + int(chance * 4.0)) % 4
	_drift = chance * 7.0
	mesh(ball(40.0), "trance").get_surface_override_material(0) \
		.set_shader_parameter("shells", 14.0 if rich else 5.0)
	mats[0].set_shader_parameter("turns", 1.0 if fmod(chance * 10.0, 2.0) < 1.0 else -1.0)


## Music may only push slowly here: the smoothing (time constant 0.9 s) keeps every
## brightness change far below three per second, whatever is playing.
func step(delta: float) -> void:
	# It breathes with what is louder or quieter than the rest of the piece, or it would hold its
	# breath all through a loud one.
	_usual = lerpf(_usual, Audio.energy, 1.0 - exp(-delta / 30.0))
	var ease := 1.0 - exp(-delta / 1.0)
	_hush = lerpf(_hush, Audio.tension, ease)
	_swing = lerpf(_swing, Audio.drop * (0.4 if gentle else 1.0), ease)
	var breath := clampf(0.6 + 1.6 * (Audio.energy / maxf(_usual, 0.1) - 1.0), 0.0, 1.0)
	_breath += (breath * (1.0 - 0.8 * _hush) + 0.6 * _swing - _breath) * (1.0 - exp(-delta / 0.9))
	_deep = lerpf(_deep, (0.60 + 0.30 * Audio.wide) * (1.0 - 0.5 * _hush) + 0.45 * _swing, ease)
	_full = lerpf(_full, smoothstep(0.35, 0.65, Audio.energy), 1.0 - exp(-delta / 3.0))
	_dance = lerpf(_dance, Body.groove, 1.0 - exp(-delta / 4.0))
	_time += delta
	var stream := 0.05 + (0.10 * _breath + 0.15 * _full) * (0.6 if gentle else 1.0)
	_drift += delta * (stream * lerpf(1.0, Audio.surge, 0.5) * (1.0 - 0.96 * _hush) + 0.30 * _swing + 0.45 * clampf(pull, -1.0, 1.0))
	_grow(delta)
	var form := Vector4.ZERO
	form[_form] = smoothstep(0.0, 1.0, _melt)
	form[posmod(_form - 1, 4)] = 1.0 - form[_form]
	# Tunnel for a fist, honeycomb for spread fingers; what the music has chosen still shows through.
	form = form * (1.0 - 0.7 * (_shaped.x + _shaped.y)) + Vector4(_shaped.x, 0.0, _shaped.y, 0.0) * 0.7
	for p: Array in [["form", form], ["drift", _drift], ["breath", _breath], ["deep", _deep], ["clock", _time],
			["full", _full], ["dance", _dance], ["shaped", _shaped]]:
		mats[0].set_shader_parameter(p[0], p[1])


func turned(delta: float) -> void:
	_read_fingers(delta)
	for i in GpuSim.hands.size():
		var eye := _eyes[i]
		# A hand that merely moves opens it; one held up keeps it open, the more the clearer its shape.
		var held := maxf(0.55 * Body.read(["left.raised", "right.raised"][i]), 0.85 * (_signs[i].x + _signs[i].y))
		var open := maxf(1.0 - exp(-4.0 * host.lamps[i].w), held if GpuSim.hands[i].on > 0.0 else 0.0)
		var to := (grab.inverse() * ((GpuSim.hands[i].to as Vector3) - global_position)).normalized()
		var at := Vector3(eye.x, eye.y, eye.z)
		if GpuSim.hands[i].on > 0.0:
			at = to if eye.w < 0.02 else at.lerp(to, 1.0 - exp(-delta / 0.4)).normalized()
		_eyes[i] = Vector4(at.x, at.y, at.z, lerpf(eye.w, open, 1.0 - exp(-delta / (0.18 if open > eye.w else 1.4))))
	mats[0].set_shader_parameter("eyes", PackedVector4Array(_eyes))
	mats[0].set_shader_parameter("signs", PackedVector4Array(_signs))


## From stretched to closed and from side by side to spread, everything between exists as well. The
## eye follows within half a second, all of the pattern takes several.
func _read_fingers(delta: float) -> void:
	var goal := Vector2.ZERO
	for i in 2:
		var hand: String = ["left", "right"][i]
		var there: float = Body.read(hand + ".raised")
		var fist := smoothstep(0.35, 0.85, Body.read(hand + ".curl")) * there
		var fan := smoothstep(0.5, 0.85, Body.read(hand + ".fan")) * there * (1.0 - fist)
		var sign := _signs[i]
		var ease := 1.0 - exp(-delta / 0.45)
		sign.x = lerpf(sign.x, fist, ease)
		sign.y = lerpf(sign.y, fan, ease)
		sign.z += delta * lerpf(0.35, -0.55, sign.x)  # into a fist it runs, out of an open hand it streams
		sign.w = lerpf(sign.w, 1.0 - 0.25 * fist + 0.7 * fan, ease)
		_signs[i] = sign
		goal += Vector2(sign.x, sign.y) * 0.5
	# One hand turns it two thirds of the way.
	goal = goal * 1.35 / maxf((goal.x + goal.y) * 1.35, 1.0)
	_shaped = _shaped.lerp(goal, 1.0 - exp(-delta / 1.6))


## A new part of the music brings the next form, and so does a drop in sight: then it has to be
## there in time.
func _grow(delta: float) -> void:
	var wait := Audio.score.coming(Score.DROP, Audio.clock.time + Audio.offset)
	_since += delta
	var least := STAY.y
	if wait < MELT:
		least = MELT + 2.0
	elif _part != Audio.part:
		least = STAY.x
	if _since > least and wait > HURRY:
		_form = (_form + 1) % 4
		_since = 0.0
		_melt = 0.0
	_part = Audio.part
	var pace := 1.0 / MELT if wait > MELT * 1.5 else minf((1.0 - _melt) / maxf(wait, 0.1), 1.0 / HURRY)
	_melt = minf(_melt + pace * delta, 1.0)

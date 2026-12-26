class_name Level
extends RefCounted
## How much louder or softer a track is played, so that all of them sound equally loud. It is
## measured in what still waits to be heard, and as EBU R 128 has it: quiet passages do not count.

const GOAL := -14.0  # LUFS, about what the streaming services have agreed on
const FIRST := 3.0  # decibels a track is raised at most in the beginning: a quiet opening is no quiet track
const LEAST := -14.0
const MOST := 8.0
const SLOW := 0.1  # decibels per second, once the track is under way
const GATE := 10.0  # what is so much quieter than the rest is a pause

var gain := -5.0  # decibels; most tracks are louder than wanted
var age := 0.0  # seconds it has been heard
var usual := -INF  # LUFS, of all that is known so far
var _bins := PackedFloat32Array()  # how many tenths of a second are how loud, from -60 upwards
var _loud := PackedFloat32Array()  # for each tenth of a second
var _first := 0  # the tenth that _loud[0] is


func _init() -> void:
	_bins.resize(61)


## This place in the track is so loud.
func note(place: float, loud: float) -> void:
	var at := roundi(place * 10.0) - _first
	if at < _loud.size() or at > _loud.size() + 50:  # goes on somewhere else
		_first += at
		_loud.clear()
	else:
		_loud.resize(at)
	_loud.append(loud)
	if loud > -50.0:
		_bins[clampi(roundi(loud) + 60, 0, 60)] += 1.0
		_weigh()


func _weigh() -> void:
	var gate := -INF
	for go in 2:
		var power := 0.0
		var count := 0.0
		for i in _bins.size():
			if i - 60 >= gate:
				power += _bins[i] * pow(10.0, (i - 60) * 0.1)
				count += _bins[i]
		usual = 10.0 * log(power / count) / log(10.0)
		gate = usual - GATE


## Before the first sound.
func settle() -> void:
	if is_finite(usual):
		gain = clampf(GOAL - usual, LEAST, FIRST)


## Call once a frame while it is heard.
func follow(delta: float, place: float) -> void:
	age += delta
	var at := roundi(place * 10.0) - _first
	if at >= 0 and at < _loud.size() and _loud[at] < usual - GATE or not is_finite(usual):
		return
	if at > 600:
		_loud = _loud.slice(at)
		_first += at
	var young := age < 30.0
	var goal := clampf(GOAL - usual, LEAST, FIRST if young else MOST)
	# Without a reserve the first seconds have to do. What is far too loud is known half a minute ahead.
	gain = move_toward(gain, goal, delta * maxf(3.0 / maxf(age, 0.3) if young else SLOW, (gain - goal) / 25.0))


## For how many seconds before this place it has been so quiet that something else may set in.
func hushed(place: float) -> float:
	var at := mini(roundi(place * 10.0) - _first, _loud.size())
	var n := 0
	while n < at and _loud[at - 1 - n] < usual - 16.0:
		n += 1
	return n * 0.1

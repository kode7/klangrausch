class_name Pulse
extends RefCounted
## The bass drum in the hands: a short knock for every stroke, one long one when everything
## breaks loose, nothing while the music pauses for breath.

const NAMES: Array[String] = ["Aus", "Sanft", "Kräftig"]
const POWER: Array[float] = [0.0, 1.0, 1.7]
const AHEAD := 0.04  # seconds a knock takes to the hand; a guess, only a headset can tell
const KNOCK := 0.035
const LONG := 0.25
const ALIVE := 0.003  # metres: a hand never keeps this still, a table does
const PATIENCE := 10.0

var level := 1
var _seen := 0.0
var _hush := 0.0  # while the long one lasts
var _full := 0.0  # how much bass this music has at its fullest
var _last := 0.0
var _spot: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _still: Array[float] = [0.0, 0.0]


## What the controllers do from this frame on: how strongly, 0 for nothing, and how many seconds.
func beat(delta: float) -> Vector2:
	_hush -= delta
	var now := Audio.clock.time + Audio.offset + AHEAD
	if absf(now - _seen) > 0.5:  # another track, or another place in it
		_seen = now
		_full = 0.0
	_full = maxf(_full, Audio.calm)
	var hard := 0.0
	var falls := false
	if not Audio.sounding():
		pass
	elif Audio.score.until - now > 0.3:
		for e in Audio.score.struck(_seen, now):
			falls = falls or int(e.y) == Score.DROP
			hard = maxf(hard, e.z if int(e.y) == Score.KICK else 0.0)
	elif Audio.kick > _last + 0.1:  # nothing is known ahead
		hard = Audio.kick
	_last = Audio.kick
	_seen = maxf(_seen, now)
	if level == 0 or (_hush > 0.0 and not falls):
		return Vector2.ZERO
	if falls:
		_hush = LONG + 0.05
		return Vector2(minf(0.5 * POWER[level], 1.0), LONG)
	return Vector2(strength(hard, Audio.calm / maxf(_full, 0.15), Audio.tension, Audio.clock.confidence) * POWER[level], KNOCK)


## `share` is how much of its usual bass the music has right now. In a break there is little, and
## what is taken for a drum there is none.
static func strength(hard: float, share: float, tension: float, sure: float) -> float:
	if hard <= 0.0:
		return 0.0
	var there := smoothstep(0.4, 0.7, share) * (1.0 - tension) * smoothstep(0.1, 0.3, sure)
	return lerpf(0.12, 0.4, clampf((hard - 0.35) / 0.65, 0.0, 1.0)) * there if there > 0.3 else 0.0


## Is somebody holding this controller? One that hums on the table would never fall asleep,
## and bare hands would never get their turn.
func held(i: int, at: Vector3, delta: float) -> bool:
	_still[i] += delta
	if at.distance_to(_spot[i]) > ALIVE:
		_spot[i] = at
		_still[i] = 0.0
	return _still[i] < PATIENCE

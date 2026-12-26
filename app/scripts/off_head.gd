class_name OffHead
extends RefCounted
## What becomes of the music while nobody wears the headset: it fades, waits, and goes on from the
## same place. Here it is only decided, from what is told once a frame; main.gd does it.

enum { NOTHING, FADE, HOLD, RISE, GO_ON, ANEW }  # RISE: it had not stopped yet. ANEW: a station is far ahead by now.
const SLIP := 1.5  # seconds; until then it has only slipped
const OUT := 2.0  # seconds the music takes to leave
const IN := 1.0  # and to come back
const STALE := 20.0  # seconds after which a station is entered anew

enum { ON, FADING, WAITING, WANTED }  # WANTED: somebody wants to hear it all the same
var _state := ON
var _off := 0.0  # seconds since it was taken off
var _long := 0.0  # seconds since the state changed


## `plays`: the music is on. If somebody has paused it, it is nobody's business here.
func follow(off: bool, plays: bool, delta: float) -> int:
	if not off:
		_off = 0.0
		return _back(ON)
	_off += delta
	_long += delta
	if _state == ON and plays and _off >= SLIP:
		_turn(FADING)
		return FADE
	if _state == FADING and not plays:
		return _back(ON)
	if _state == FADING and _long >= OUT:
		_turn(WAITING)
		return HOLD
	return NOTHING


func waits() -> bool:
	return _state == WAITING


## Somebody asks for the music that waits.
func press() -> int:
	return _back(WANTED)


func _back(to: int) -> int:
	var was := _state
	var long := _long
	_turn(to)
	if was == FADING:
		return RISE
	if was == WAITING:
		return ANEW if long > STALE else GO_ON
	return NOTHING


func _turn(to: int) -> void:
	_state = to
	_long = 0.0

class_name Tour
extends RefCounted
## The way through the visuals of a playlist: along its line, or mixed. Mixed, each comes once a
## round, and which one is next depends on how the music is about to sound.
## Visuals are meant by their places in Visuals.ids.

const CALM := "ruhig"  # what a module says about itself, see module.json
const DRIVING := "treibend"
const APART := 5  # mixed, none of the last ones comes again
const ROW := 2  # so many driving ones follow each other at most

var mixed := false
var mood := func(_i: int) -> String: return ""
var gone := func(_i: int) -> bool: return false  # it has run out
var on := -1  # the one that is shown
var _line: Array[int] = []
var _at := 0  # where on the line it is, or was
var _left: Array[int] = []  # still to come in this round
var _seen: Array[int] = []  # the newest at the end


func lay(line: Array[int], mix: bool) -> void:
	_line = line.duplicate()
	mixed = mix
	_at = line.find(on) if on in line else _at
	_left = line.duplicate()
	_left.erase(on)


func arrive(i: int) -> void:
	if i == on:
		return
	if i not in _line and on in _line:
		_at += 1  # a detour: afterwards it goes on with the next station
	on = i
	_at = _line.find(i) if i in _line else _at
	_left.erase(i)
	_seen.append(i)
	if _seen.size() > 50:
		_seen.pop_front()


## A visual is gone for good, and the places behind it move up. lay() comes after this.
func drop(i: int) -> void:
	on = -1 if on == i else on - int(on > i)
	for list: Array[int] in [_line, _left, _seen]:
		while i in list:
			list.erase(i)
		for k in list.size():
			list[k] -= int(list[k] > i)


## The one a playlist begins with.
func first() -> int:
	if mixed:
		return _choose("")
	var there := _line.filter(func(i: int) -> bool: return not gone.call(i))
	return _line[0] if there.is_empty() else there[0]


## The next one, or the one before.
func step(by: int, sound := "") -> int:
	if mixed:
		return _choose(sound) if by > 0 or _seen.size() < 2 else _back()
	var at := _line.find(on)
	if at < 0:
		at = _at - (1 if by > 0 else 0)
	for more in _line.size():
		var i := _line[posmod(at + by * (more + 1), _line.size())]
		if not gone.call(i):
			return i
	return _line[0]


func _back() -> int:
	_seen.pop_back()
	return _seen.pop_back()


func _choose(sound: String) -> int:
	var all := _line.filter(func(i: int) -> bool: return not gone.call(i))
	if all.size() < 2:
		return _line[0] if all.is_empty() else all[0]
	var last := _seen.slice(-mini(APART, all.size() - 1))
	var fresh := all.filter(func(i: int) -> bool: return i not in last)
	var drives := func(i: int) -> bool: return mood.call(i) == DRIVING
	if _seen.size() >= ROW and _seen.slice(-ROW).all(drives) and not fresh.all(drives):
		fresh = fresh.filter(func(i: int) -> bool: return not drives.call(i))
	var due := fresh.filter(func(i: int) -> bool: return i in _left)
	if due.is_empty():  # another round
		_left = _line.duplicate()
		due = fresh
	var fitting := due.filter(func(i: int) -> bool: return mood.call(i) == sound)
	return (due if fitting.is_empty() else fitting).pick_random()

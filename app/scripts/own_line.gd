class_name OwnLine
extends RefCounted
## In which order the listener's own files follow one another: the way the list shows them, or
## mixed. Mixed, each is heard once before any comes again, and the way back is the way one came.

enum { OFF, LIST, ONE }  # after the last one comes nothing, or the first; or always the same again

var again := LIST
var mixed := false
var _line: Array[String] = []
var _mix: Array[String] = []  # what has been heard lies before the one that is playing


## All of them, in the order of the list. Mixed, new ones join those that are still to come after `now`.
func lay(list: Array[String], now: String) -> void:
	_line = list.duplicate()
	if not mixed:
		return
	var there := {}
	for path in _line:
		there[path] = true
	_mix = _mix.filter(func(p: String) -> bool: return there.erase(p))
	var heard := _mix.find(now) + 1
	for path: String in there:
		_mix.insert(randi_range(heard, _mix.size()), path)


func is_laid(list: Array[String]) -> bool:
	return _line == list


func without(path: String) -> Array[String]:
	return _line.filter(func(p: String) -> bool: return p != path)


func mix(on: bool, now: String) -> void:
	mixed = on
	if on:
		_shuffle(now)


func _shuffle(first: String) -> void:
	_mix = without(first)
	_mix.shuffle()
	if first in _line:
		_mix.push_front(first)


## Somebody picked this one while `now` was playing: it is the next, and what was to come still comes.
func choose(path: String, now: String) -> void:
	if not mixed or path == now:
		return
	if now in _mix:
		_mix.erase(path)
		_mix.insert(_mix.find(now) + 1, path)
	else:
		_shuffle(path)


## The one that comes after `from`, or before it, and that `fits`. "" if there is none, also at the
## end of a list that comes to its end `by_itself`.
func step(from: String, by: int, fits: Callable, by_itself := false) -> String:
	if by_itself and again == ONE and fits.call(from):
		return from
	var line := _mix if mixed else _line
	var at := line.find(from)
	for n in line.size():
		at += by
		if at >= line.size():
			if by_itself and again == OFF:
				return ""
			at = 0
			if mixed and line.size() > 1:
				_shuffle(from)  # which counts as the first of the new round
				line = _mix
				at = 1
		elif at < 0:
			if mixed:
				return from
			at = line.size() - 1
		if fits.call(line[at]):
			return line[at]
	return ""

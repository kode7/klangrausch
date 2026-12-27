class_name OwnLine
extends RefCounted
## In which order the listener's own files follow one another: the way the list shows them.

var _line: Array[String] = []


## All of them, in the order of the list.
func lay(list: Array[String]) -> void:
	_line = list.duplicate()


func is_laid(list: Array[String]) -> bool:
	return _line == list


func without(path: String) -> Array[String]:
	return _line.filter(func(p: String) -> bool: return p != path)


## The one that comes after `from`, or before it, and that `fits`. "" if there is none.
func step(from: String, by: int, fits: Callable) -> String:
	var at := _line.find(from)
	for n in _line.size():
		at = posmod(at + by, _line.size()) if at >= 0 else 0
		if fits.call(_line[at]):
			return _line[at]
	return ""

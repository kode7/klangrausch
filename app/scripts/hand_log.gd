class_name HandLog
extends RefCounted
## Writes down bare hands four times a second, to choose the thresholds in gestures.gd from
## real numbers. Only with KR_STATS.

var _clock := 0.0
var _nearest := 9.0
var _fastest := 0.0


func note(g: Gestures, seen: Array[Dictionary], sources: Array[String], delta: float) -> void:
	if g.bare[0] and g.bare[1]:
		_nearest = minf(_nearest, g._apart)
	_fastest = maxf(_fastest, g._rush)
	_clock += delta
	if _clock < 0.25:
		return
	_clock = 0.0
	for i in 2:
		if seen[i].is_empty():
			continue
		var cm := func(from: Vector3) -> String:
			return " ".join((seen[i].tips as Array).map(func(t: Vector3) -> String: return "%.1f" % (t.distance_to(from) * 100.0)))
		print("HAND %s %s bloß=%s Form=%s Daumen: %s  Handfläche: %s  Größe %.1f  zum Kopf %.2f" % ["LR"[i], sources[i], g.bare[i], g.shape[i],
			cm.call(seen[i].thumb), cm.call(seen[i].palm), (seen[i].wrist as Vector3).distance_to(seen[i].knuckles[1]) * 100.0, g.facing[i]])
	if _nearest < 9.0:
		print("HAND beide: Abstand %.1f cm, Annäherung %.2f m/s" % [_nearest * 100.0, _fastest])
	_nearest = 9.0
	_fastest = 0.0

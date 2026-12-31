class_name Thrift
extends RefCounted
## A visual that is too slow is drawn with fewer pixels until it runs smoothly: on a laptop that may have
## to draw two pictures, or in a headset with more pixels than the graphics card manages. Each visual
## keeps what suited it.

const STEPS: Array[float] = [1.0, 0.85, 0.72, 0.6, 0.5]
const PATIENCE := 60.0  # seconds until more is tried again, twice as long after each time in vain

var _at := {}  # step of each visual
var _slow := 0
var _rest := 0.0
var _wait := PATIENCE


func scale(id: String) -> float:
	return STEPS[_at.get(id, 0)]


## What was measured in the last `seconds`. A slow picture alone says nothing: it may have waited
## for something else than the graphics card. `budget`: the milliseconds there are for one.
## True if the visual is to be drawn differently now.
func weigh(id: String, gpu_ms: float, frame_ms: float, seconds: float, budget: float) -> bool:
	var at: int = _at.get(id, 0)
	_rest += seconds
	_slow = _slow + 1 if frame_ms > budget * 1.1 and gpu_ms > budget * 0.8 else 0
	if _slow >= 3 and at < STEPS.size() - 1:
		_wait = minf(_wait * 2.0, 960.0) if _rest < 10.0 else _wait  # it had just been given more
		at += 1
	elif _slow == 0 and at > 0 and gpu_ms < budget * 0.5 and _rest > _wait:
		at -= 1
	else:
		return false
	_at[id] = at
	_slow = 0
	_rest = 0.0
	return true

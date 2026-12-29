class_name Steady
extends RefCounted
## Calms the beam of a bare hand. Hands tremble, and the whole hand gives way while two fingers
## close: so the beam lags a little when it moves slowly, and a pinch counts for the spot that was
## pointed at before the fingers began to close. Only who then really moves on pulls it along.

const LOOK_BACK := 0.30  # seconds in which fingers close at the slowest
const FIRM := deg_to_rad(2.2)  # so far a pinching hand may turn without meaning it
const NEAR := 0.015  # and so many metres may it drift

var from := Vector3.ZERO
var dir := Vector3.FORWARD
var tip := Vector3.ZERO
var _known := false
var _raw := Vector3.FORWARD
var _drift := Vector3.ZERO  # how fast it turns; with its direction, so that trembling adds up to nothing
var _past: Array[Dictionary] = []  # the last moments, newest first
var _held := {}  # what was pointed at, {} while the fingers are apart
var _at := {}  # where the hand really was at that moment


func forget() -> void:
	_known = false
	_past.clear()
	_held = {}


## `gap` is how far thumb and index finger are apart, in lengths of the hand.
func follow(to_from: Vector3, to_dir: Vector3, to_tip: Vector3, gap: float, pressed: bool, delta: float) -> void:
	if not _known:
		_known = true
		from = to_from
		dir = to_dir
		tip = to_tip
		_raw = to_dir
		_drift = Vector3.ZERO
	# Slow is held still, fast is followed at once.
	_drift = _drift.lerp((to_dir - _raw) / maxf(delta, 0.004), 1.0 - exp(-delta * 12.0))
	_raw = to_dir
	var k := 1.0 - exp(-delta * TAU * (1.1 + 7.0 * _drift.length()))
	if pressed and _held.is_empty():
		_held = _before(gap)
		_at = {"from": to_from, "dir": to_dir, "tip": to_tip}
	elif not pressed and not _held.is_empty():
		_held = {}
	if _held.is_empty():
		from = from.lerp(to_from, k)
		dir = dir.slerp(to_dir, k).normalized()
		tip = to_tip
		_past.push_front({"from": from, "dir": dir, "tip": tip, "gap": gap, "ago": 0.0})
	else:
		from = _held.from + _beyond(to_from - _at.from, NEAR)
		tip = _held.tip + _beyond(to_tip - _at.tip, NEAR)
		var turn := Quaternion(_at.dir, to_dir)
		var angle := turn.get_angle()
		dir = _held.dir
		if angle > FIRM:
			dir = (Quaternion(turn.get_axis().normalized(), angle - FIRM) * dir).normalized()
	for moment in _past:
		moment.ago += delta
	while not _past.is_empty() and _past[-1].ago > LOOK_BACK:
		_past.pop_back()


## The moment before the fingers began to close: back as long as they were farther apart.
func _before(gap: float) -> Dictionary:
	var best := {"from": from, "dir": dir, "tip": tip}
	var wide := gap
	for moment in _past:
		if moment.gap < wide - 0.02:
			break
		if moment.gap > wide + 0.01:
			best = moment
		wide = maxf(wide, moment.gap)
	return best.duplicate()


static func _beyond(way: Vector3, slack: float) -> Vector3:
	return way.normalized() * maxf(way.length() - slack, 0.0)

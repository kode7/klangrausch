class_name Body
extends RefCounted
## What the body is doing, for the links of a module (see Visual.link). main.gd feeds it once a
## frame; everything else is worked out only when somebody reads it.
## Directions are those of the room, like the visuals themselves: x right, y up, -z ahead.
## Metres, seconds, radians.

const HAND := {
	"x": "rechts vom Kopf", "y": "über dem Kopf", "z": "hinter dem Kopf, davor ist negativ",
	"at": "alle drei zusammen", "points": "Richtung, in die sie zeigt",
	"roll": "Drehung im Handgelenk: 0 Daumen oben, rechtsherum positiv",
	"pitch": "zeigt nach oben (+) oder unten (-)", "yaw": "zeigt nach rechts (+) oder links (-)",
	"spin": "wie schnell und um welche Achse sie sich dreht", "speed": "wie schnell sie sich bewegt",
	"trigger": "Trigger oder die Geste dafür, 0 bis 1", "grip": "Griff oder die Geste dafür, 0 bis 1",
	"curl": "Finger: 0 ausgestreckt, 1 zur Faust geschlossen; am Controller der Griff",
	"fan": "Finger: 0 nebeneinander, 1 weit gespreizt; am Controller 0.5",
	"raised": "0 im Schoß, 1 erhoben"}
const HANDS := {
	"apart": "Abstand der Hände", "ahead": "wie weit ihre Mitte vom Kopf entfernt ist",
	"tilt": "rechte Hand höher (+) oder tiefer (-) als die linke",
	"turn": "rechte Hand weiter vorn (+) oder hinten (-) als die linke",
	"angle": "Winkel zwischen ihren Richtungen: 0 gleich, 3.14 entgegengesetzt",
	"middle": "Mitte zwischen ihnen, vom Kopf aus", "line": "von der linken zur rechten",
	"spin": "wie schnell und um welche Achse sich diese Linie dreht", "raised": "1, wenn beide erhoben sind"}
const HEAD := {
	"x": "nach rechts gelehnt", "y": "gestreckt (+) oder geduckt (-)", "z": "zurückgelehnt (+) oder vorgebeugt (-)",
	"lean": "alle drei zusammen", "place": "Ort im Visual, von dessen Mitte aus", "looks": "Blickrichtung",
	"roll": "zur Schulter geneigt, rechts positiv", "pitch": "Blick nach oben (+) oder unten (-)",
	"yaw": "Blick nach rechts (+) oder links (-)", "spin": "wie schnell und um welche Achse er sich dreht", "speed": "wie schnell er sich bewegt"}
const BOTH := {"trigger": "der stärker gedrückte Trigger", "grip": "der stärker gedrückte Griff",
	"groove": "wie sehr Kopf und Hände im Takt mitgehen, 0 bis 1"}

const VECTORS: Array[String] = ["at", "points", "spin", "middle", "line", "lean", "place", "looks"]  # the others are numbers
const LEASH := 0.5  # whoever leans farther has taken a step
const SETTLE := 20.0  # seconds until a new posture is the normal one
const LINGER := 1.5  # seconds one is still busy after the last movement
const STEPS := 6
const STRIDE := 0.22  # metres
const DIP := 0.018  # so far the head sinks at least when somebody bobs on the spot
const FADES := 2.5  # seconds after which a step is forgotten

static var groove := 0.0  # moves along with the music: 0 stands still, 1 dances
static var ground := -1.65  # the real floor, seen from the middle of the visual: whoever stands on something stands on this
static var steps := _none()  # the last ones, for `uniform vec4 steps[6]`: x and z seen from the middle, seconds ago, strength or 0
static var forced := {}  # name -> number; for tests

static var _head := {}
static var _hands: Array[Dictionary] = [{}, {}]
static var _line := {"way": Vector3.ZERO, "spin": Vector3.ZERO}
static var _centre := Vector3.ZERO
static var _home := Vector3.INF
static var _angles := {}  # name -> [frame, angle]
static var _frame := 0
static var _idle := 99.0  # seconds since the listener last did something
static var _steps: Array[Vector4] = []  # the same, but in the room
static var _foot := Vector3(INF, 0, 0)  # where the head was at the last step, or how high since then
static var _low := 0.0
static var _right := false


## Every name there is, with its meaning.
static func names() -> Dictionary:
	var out := {}
	for part: Array in [["left", HAND], ["right", HAND], ["hands", HANDS], ["head", HEAD]]:
		for key: String in part[1]:
			out[part[0] + "." + key] = part[1][key]
	out.merge(BOTH)
	return out


## `head` and each hand: {at, basis} and for hands also trigger and grip,
## for bare ones curl and fan. {} for what is not
## there or must not have an effect right now.
static func feed(head: Dictionary, hands: Array[Dictionary], centre: Vector3, delta: float) -> void:
	_frame += 1
	_centre = centre
	if not head.is_empty():
		var leap: Vector3 = head.at - _head.at if not _head.is_empty() else Vector3.INF
		if not leap.is_finite():
			_home = head.at
		elif leap.length() > 0.3:
			_home += leap  # not a movement: the headset was centred anew
		_home = _home.lerp(head.at, 1.0 - exp(-delta / SETTLE))
		_home = (head.at as Vector3) + (_home - (head.at as Vector3)).limit_length(LEASH)
	_head = _moved(head, _head, delta)
	_walk(delta)
	for i in 2:
		_hands[i] = _moved(hands[i], _hands[i], delta)
	var way: Vector3 = _hands[1].at - _hands[0].at if on("hands.line") else Vector3.ZERO
	var turning := Vector3.ZERO
	if way.length() > 0.1 and (_line.way as Vector3).length() > 0.1:
		turning = _rate(Quaternion((_line.way as Vector3).normalized(), way.normalized()), delta)
	_line = {"way": way, "spin": turning}
	_idle += delta
	if not _head.is_empty() and _head.pace > 0.35:
		_idle = 0.0
	for i in 2:
		var h := _hands[i]
		if not h.is_empty() and (h.trigger > 0.5 or h.grip > 0.5 or h.pace > 0.5 or _of_hand(i, "raised", "") > 0.5):
			_idle = 0.0


## Nobody tracks the feet, but the head tells: it wanders on by a stride, or it sinks and comes up
## again, which is a step on the spot. Left and right take turns.
static func _walk(delta: float) -> void:
	var under := -_centre.y
	ground = lerpf(ground, under if under < -0.7 and under > -2.3 else -1.65, 1.0 - exp(-delta / 0.4))
	for i in _steps.size():
		_steps[i].z += delta
	while not _steps.is_empty() and _steps[-1].z > FADES:
		_steps.pop_back()
	if not _head.is_empty():
		var at: Vector3 = _head.at
		if not _foot.is_finite() or at.distance_to(_foot) > 1.0:  # put on just now, or centred anew
			_foot = at
			_low = at.y
		var bobbed := at.y - _low > DIP * 0.6 and _foot.y - _low > DIP
		_foot.y -= 0.03 * delta  # the highest since the last step, sinking slowly
		if at.y > _foot.y:
			_foot.y = at.y
			_low = at.y
		_low = minf(_low, at.y)
		if bobbed or Vector2(at.x - _foot.x, at.z - _foot.z).length() > STRIDE:
			var hard := clampf((_foot.y - _low) / 0.05, 0.5, 1.0) if bobbed else 0.8
			_right = not _right
			var side := (_head.basis as Basis).x * (0.12 if _right else -0.12)
			_steps.push_front(Vector4(at.x + side.x, at.z + side.z, 0.0, hard))
			_steps.resize(mini(_steps.size(), STEPS))
			_foot = at
			_low = at.y
	steps = _none()
	for i in _steps.size():
		steps[i] = _steps[i] - Vector4(_centre.x, _centre.z, 0, 0)


static func _none() -> PackedVector4Array:
	var out := PackedVector4Array()
	out.resize(STEPS)
	return out


## Is the listener in the middle of something: grabs, presses, holds a hand up, moves about? Then
## nobody should take the visual away. Whoever dances is always busy, so do not wait forever.
static func busy() -> bool:
	return _idle < LINGER


static func _moved(now: Dictionary, before: Dictionary, delta: float) -> Dictionary:
	if now.is_empty() or not (now.at as Vector3).is_finite() or not (now.basis as Basis).is_finite():
		return {}
	now.speed = 0.0
	now.pace = 0.0  # the same over a longer time, so that a twitch is none
	now.spin = Vector3.ZERO
	if not before.is_empty() and delta > 0.0:
		var pace := minf((now.at as Vector3).distance_to(before.at) / delta, 8.0)
		now.speed = lerpf(before.speed, pace, 1.0 - exp(-delta * 25.0))
		now.pace = lerpf(before.pace, pace, 1.0 - exp(-delta * 4.0))
		now.spin = _rate((now.basis as Basis).get_rotation_quaternion() * (before.basis as Basis).get_rotation_quaternion().inverse(), delta)
	return now


static func _rate(turn: Quaternion, delta: float) -> Vector3:
	turn = turn.normalized()
	if turn.w < 0.0:
		turn = -turn
	var angle := turn.get_angle()
	return (turn.get_axis() * angle / maxf(delta, 0.004)).limit_length(20.0) if angle > 0.0002 else Vector3.ZERO


## Can this be read right now? Not with the menu open, or a hand out of sight.
static func on(name: String) -> bool:
	if forced.has(name):
		return true
	match name.get_slice(".", 0):
		"groove": return not _head.is_empty()
		"left": return not _hands[0].is_empty()
		"right": return not _hands[1].is_empty()
		"hands": return not _hands[0].is_empty() and not _hands[1].is_empty()
		"head": return not _head.is_empty()
	return not _hands[0].is_empty() or not _hands[1].is_empty()


## Nothing, that is 0, for what is not on().
static func read(name: String) -> Variant:
	if forced.has(name):
		return forced[name]
	var key := name.get_slice(".", 1)
	if not on(name):
		return Vector3.ZERO if key in VECTORS else 0.0
	match name.get_slice(".", 0):
		"left": return _of_hand(0, key, name)
		"right": return _of_hand(1, key, name)
		"head": return _of_head(key, name)
		"hands": return _of_both(key)
		"groove": return groove
	return maxf(_hands[0].get(name, 0.0), _hands[1].get(name, 0.0))


static func _of_hand(i: int, key: String, name: String) -> Variant:
	var h := _hands[i]
	var at: Vector3 = h.at - _head.at if not _head.is_empty() else h.at - _home
	match key:
		"x": return at.x
		"y": return at.y
		"z": return at.z
		"at": return at
		"raised": return smoothstep(-0.55, -0.42, at.y)
		"curl": return h.get("curl", h.grip)
		"fan": return h.get("fan", 0.5)
		"speed", "spin", "trigger", "grip": return h[key]
	return _facing(h.basis, key, name)


static func _of_head(key: String, name: String) -> Variant:
	var lean: Vector3 = _head.at - _home
	match key:
		"x": return lean.x
		"y": return lean.y
		"z": return lean.z
		"lean": return lean
		"place": return _head.at - _centre
		"speed", "spin": return _head[key]
		"looks": return -(_head.basis as Basis).z.normalized()
	return _facing(_head.basis, key, name)


static func _of_both(key: String) -> Variant:
	var line: Vector3 = _hands[1].at - _hands[0].at
	match key:
		"apart": return line.length()
		"line": return line
		"spin": return _line.spin
		"tilt": return atan2(line.y, Vector2(line.x, line.z).length())
		"turn": return atan2(-line.z, Vector2(line.x, line.y).length())
		"angle": return (_hands[0].basis as Basis).z.angle_to((_hands[1].basis as Basis).z)
		"raised": return minf(_of_hand(0, "raised", ""), _of_hand(1, "raised", ""))
	var middle: Vector3 = (_of_hand(0, "at", "") + _of_hand(1, "at", "")) * 0.5
	return middle.length() if key == "ahead" else middle


static func _facing(basis: Basis, key: String, name: String) -> Variant:
	var ahead := -basis.z.normalized()
	if key == "points":
		return ahead
	if key == "pitch":
		return asin(clampf(ahead.y, -1.0, 1.0))
	# Pointing straight up or down there is neither left nor right: then the last angle stays.
	# And it runs on past half a turn, so that nothing jumps from one end to the other.
	var flat := Vector2(ahead.x, -ahead.z) if key == "yaw" else Vector2(-basis.x.normalized().y, basis.y.normalized().y)
	var last: Array = _angles.get(name, [-9, 0.0])
	var known: bool = _frame - int(last[0]) <= 1
	var angle: float = last[1] if known else 0.0
	if flat.length() > 0.25:
		var now := atan2(flat.x, flat.y)
		angle = angle + wrapf(now - angle, -PI, PI) if known else now
	_angles[name] = [_frame, angle]
	return angle

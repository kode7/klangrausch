class_name Puppet
extends RefCounted
## Stands in for the listener in tests without a headset, as the environment tells:
## KR_BODY=1 a whole body that never stops moving and hammers on trigger and grip, both hands in turn, and every
## other two seconds both at once. KR_BODY=2 it dances in time instead, with nothing pressed.
## KR_HAND=0..1 one swiping hand, KR_SPREAD=a,b,c two hands: how far apart, how far ahead, how tilted.
## KR_THROW blows up a ball, takes it and throws it. KR_GRAB=x,y,z,n a hand that turns: radians per second.

const ALL: Array[String] = ["KR_BODY", "KR_HAND", "KR_SPREAD", "KR_THROW", "KR_GRAB"]
const REACH := 4.5  # metres of a hand's beam

var body: Array[Dictionary] = [{}, {}]  # of the whole body, empty without one
var head := {}
var _camera: Node3D
var _visuals: Visuals
var _seconds := 0.0
var _from := Vector3.ZERO
var _whole := OS.get_environment("KR_BODY")
var _throws := OS.has_environment("KR_THROW")
var _swipes := OS.get_environment("KR_HAND")
var _spread := OS.get_environment("KR_SPREAD").split_floats(",", false)
var _turns := OS.get_environment("KR_GRAB").split_floats(",", false)


static func wanted() -> bool:
	return ALL.any(OS.has_environment)


func _init(camera: Node3D, visuals: Visuals) -> void:
	_camera = camera
	_visuals = visuals
	if _throws:
		visuals.plopped.connect(func(hand: int) -> void: print("WURF verschmolzen, Hand ", hand))


## Moves the whole body, if there is one.
func move(delta: float) -> void:
	if _whole == "":
		return
	if _seconds == 0.0:
		_from = _camera.position
	_seconds += delta
	var t := _seconds
	if _whole == "2":
		var x := Audio.clock.position * PI
		_camera.position = _from + Vector3(0.05 * sin(x), 0.025 * cos(x * 2.0), 0)
		head = {"at": _camera.global_position, "basis": Basis(Vector3.RIGHT, 0.08 * cos(x * 2.0))}
		for i in 2:
			var swing := sin(x + i * PI * 0.5)
			body[i] = {"at": _from + Vector3(0.6 * i - 0.3 + 0.12 * swing, -0.2 + 0.18 * swing, -0.45),
				"basis": Basis.from_euler(Vector3(0.4 * swing, 0.3 * swing, 0)), "trigger": 0.0, "grip": 0.0}
		return
	_camera.position = _from + Vector3(0.30 * sin(t * 1.3), 0.16 * sin(t * 1.7), 0.15 * sin(t * 1.1))
	head = {"at": _camera.global_position, "basis": Basis.from_euler(Vector3(0.3 * sin(t * 1.2), 0.5 * sin(t * 0.8), 0.25 * sin(t * 1.5)))}
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		body[i] = {"at": (head.at as Vector3) + Vector3(side * (0.32 + 0.24 * sin(t * 1.9)), -0.15 + 0.18 * sin(t * 1.4 + i * 2.0), -0.45 + 0.12 * sin(t * 1.6 + i)),
			"basis": Basis.from_euler(Vector3(0.6 * sin(t * 1.5 + i), 0.6 * sin(t * 1.1 + i), 1.3 * sin(t * 2.6 + i * 1.7))),
			"trigger": float(fposmod(t * 4.0 + i * 0.5, 1.0) < 0.5), "grip": float(fposmod(t * 3.3 + i * (0.5 if fposmod(t, 4.0) < 2.0 else 0.0), 1.0) < 0.5)}


## Where the beam of that hand goes from and to, and how far its trigger is pulled. Empty without such a hand.
func hand(i: int) -> Dictionary:
	var at := _camera.global_position
	if not body[i].is_empty():
		return {"from": body[i].at, "to": body[i].at - (body[i].basis as Basis).z * REACH, "grab": body[i].trigger}
	if _throws and i == 1:
		return _throw(at)
	if _spread.size() == 3:
		var from := at + Vector3(0, -0.2, -_spread[1]) + Vector3(_spread[0] * (i - 0.5), _spread[2] * (i - 0.5), 0)
		return {"from": from, "to": from + Vector3(0, 0, -REACH), "grab": 0.0}
	if _swipes != "" and i == 1:
		var a := sin(Time.get_ticks_msec() * 0.0035) * 0.8
		var from := at + Vector3(0.2, -0.3, -0.3)
		return {"from": from, "to": from + Vector3(sin(a), 0.05, -cos(a)) * REACH, "grab": float(_swipes)}
	return {}


func _throw(at: Vector3) -> Dictionary:
	var t := fposmod(Time.get_ticks_msec() * 0.001, 6.0)
	var swing := smoothstep(3.0, 3.35, t)
	var grip := t > 1.8 and t < 3.25
	if grip and not _visuals.grips[1]:
		print("WURF gefangen=", _visuals.catch(1))
	_visuals.grips[1] = grip
	var from := at + Vector3(0.25, -0.15, -0.35 - 0.5 * swing)
	return {"from": from, "to": from + Vector3(-0.1, 0.05 + 0.25 * sin(swing * PI), -1).normalized() * REACH, "grab": 1.0 if t < 2.0 else 0.0}


## True if it turns the visual, instead of the grips.
func turn(delta: float) -> bool:
	if _turns.size() < 3:
		return false
	_visuals.hold(Vector3(_turns[0], _turns[1], _turns[2]) * delta, _turns[3] * delta if _turns.size() > 3 else 0.0)
	return true

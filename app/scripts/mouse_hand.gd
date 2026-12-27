class_name MouseHand
extends Node
## In the window the mouse is the right hand: it is where the pointer is, the left button is the
## grip, the right one the trigger, the wheel pulls closer. With Shift the left hand joins in,
## mirrored at the middle. It moves the same nodes as the controllers do, so nobody who reads
## them, main.gd or a module, has to know the difference. And the head leans a little to where
## the mouse is, which gives a flat screen depth.

signal pulled(nearer: float)  # by the wheel, in metres
signal clicked  # pressed and let go on the spot
signal double_clicked
signal did(what: String)  # one of the words in Desk.HINTS

const FAR := 0.9  # metres to the hand
const FAR_BOTH := 0.55
const NOTCH := 0.12  # metres to one step of the wheel
const LEAN := Vector2(0.12, 0.08)  # metres. More, or faster, and the threads of Fadenspiel flash
const STILL := 3.0  # seconds without moving until the hand is taken down
const SLIP := 8.0  # pixels: a press that moves farther is no click

var camera: Camera3D
var hands: Array[XRController3D]
var height := 1.6
var grip := false
var trigger := false
var both := false
var _look := false
var _here := false  # over the visual, not over the bar or the leaf
var _at := Vector2.ZERO
var _from := Vector2.ZERO  # where it was pressed
var _pressed := 0  # when, in milliseconds
var _rest := 0.0
var _owed := 0.0  # what is left of the turns of the wheel
var _turn := Vector2.ZERO
var _drawn := 0.0  # metres the hand has been pulled back, by the wheel while it holds something


func _ready() -> void:
	process_priority = -1  # before main.gd reads the hands


## Whether this hand is up.
func live(hand: int) -> bool:
	return (_here or busy()) and (hand == 1 or both)


## Does it do something, or only point?
func busy() -> bool:
	return grip or trigger or both or _look


## What the bar and the leaf did not want.
func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		_here = true
		_rest = 0.0
		both = both or e.shift_pressed
	elif e is InputEventPanGesture:
		_roll(-e.delta.y)
	elif e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_LEFT: _press(e)
			MOUSE_BUTTON_RIGHT:  # what a Mac makes of the left one with Ctrl
				_look = _look or e.ctrl_pressed
				trigger = not e.ctrl_pressed
			MOUSE_BUTTON_MIDDLE: _look = true
			MOUSE_BUTTON_WHEEL_UP: _roll(1.0)
			MOUSE_BUTTON_WHEEL_DOWN: _roll(-1.0)
		if trigger:
			did.emit("light")


func _press(e: InputEventMouseButton) -> void:
	_from = e.position
	_pressed = Time.get_ticks_msec()
	if e.double_click:
		double_clicked.emit()
	elif e.ctrl_pressed:
		_look = true
	elif e.alt_pressed:  # a trackpad may have no right button
		trigger = true
	else:
		grip = true


## Whatever is held is let go wherever that happens, and followed over the bar too.
func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		if _look:
			_turn += e.relative * -0.0025
			_turn.y = clampf(_turn.y, -1.3, 1.3)
		if grip and e.position.distance_to(_from) > SLIP * 8.0:
			did.emit("grab")
		_here = _here and busy()  # until it turns out that nobody else wanted it
		_at = e.position
		both = both and e.shift_pressed
	elif e is InputEventKey and e.keycode == KEY_SHIFT:
		both = both and e.pressed
	elif e is InputEventMouseButton and not e.pressed:
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				if grip and e.position.distance_to(_from) < SLIP and Time.get_ticks_msec() - _pressed < 400:
					clicked.emit()
				grip = false
				trigger = trigger and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
				_look = false
			MOUSE_BUTTON_RIGHT:
				trigger = false
				_look = false
			MOUSE_BUTTON_MIDDLE: _look = false


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		grip = false
		trigger = false
		both = false
		_look = false
	elif what == NOTIFICATION_WM_MOUSE_EXIT:
		_here = false


func _roll(notches: float) -> void:
	_owed = clampf(_owed + notches * NOTCH, -0.5, 0.5)
	did.emit("near")


func look_ahead() -> void:
	_turn = Vector2.ZERO


func _process(delta: float) -> void:
	_rest += delta
	if _rest > STILL and not busy():
		_here = false
	if absf(_owed) > 0.001:
		var part := _owed * (1.0 - exp(-delta * 8.0))
		_owed -= part
		if grip:
			_drawn = clampf(_drawn + part, -0.6, 0.6)
		pulled.emit(part)
	if not grip:
		_drawn = lerpf(_drawn, 0.0, 1.0 - exp(-delta * 5.0))
	var room := get_viewport().get_visible_rect().size
	var side := ((_at / room - Vector2.ONE * 0.5) * 2.0).clampf(-1.0, 1.0) if _here or busy() else Vector2.ZERO
	camera.position = camera.position.lerp(Vector3(side.x * LEAN.x, height - side.y * LEAN.y, 0), 1.0 - exp(-delta))
	camera.rotation = Vector3(_turn.y, _turn.x, 0)
	for i in 2:
		hands[i].global_transform = _pose(i, room)


func _pose(hand: int, room: Vector2) -> Transform3D:
	var p := _at if hand == 1 else room - _at
	var ahead := _through(p, room)
	var up := camera.global_basis.y
	if both:  # going around the middle turns the wrists against each other
		up = up.rotated(ahead, (_at - room * 0.5).angle() * (-1.0 if hand == 1 else 1.0))
	return Transform3D(Basis.looking_at(ahead, up), camera.global_position + ahead * ((FAR_BOTH if both else FAR) - _drawn))


## Where a place in the picture lies. The camera cannot tell while others draw it, see side_by_side.gd.
func _through(p: Vector2, room: Vector2) -> Vector3:
	var out := (p / room - Vector2.ONE * 0.5) * 2.0 * tan(deg_to_rad(camera.fov) * 0.5)
	return (camera.global_basis * Vector3(out.x * room.x / room.y, -out.y, -1.0)).normalized()

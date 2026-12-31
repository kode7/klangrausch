class_name Grips
extends RefCounted
## What closed grips and fists mean for the visual. A short squeeze of one is the wish for the next visual, a
## longer one or one that moves takes hold. Both together open the menu, see main.gd.

signal felt(hand: int, strength: float, seconds: float)

const HOLDS := 0.3  # seconds from which on it takes hold
const PAUSE := 1.2  # whoever has just turned something wants to take hold again, not to move on

var closed: Array[bool] = [false, false]
var held := -1  # the hand that holds on to the visual
var hand := 0  # the one that was closed last
var rest := 9.0  # seconds since one last held something
var _wait := -1.0  # time since a single squeeze, or -1
var _from := Transform3D()
var _last := Transform3D()
var _steered := 0


## Lost, not let go: that means nothing.
func lose(i: int) -> void:
	if closed[i]:
		_wait = -1.0


## `pull`: how far each is closed, `at`: where they are, `head`: where the listener is. With `at_once` it takes hold
## without a wait. True for a short squeeze.
func follow(visuals: Visuals, pull: Array[float], at: Array[Transform3D], head: Vector3, at_once: bool, delta: float) -> bool:
	var moved := 2.0 if at_once else 0.0
	if _wait >= 0.0 and not at_once:
		moved = maxf(at[hand].origin.distance_to(_from.origin) / 0.08,
			at[hand].basis.get_rotation_quaternion().angle_to(_from.basis.get_rotation_quaternion()) / 0.3)
	var before := held
	var was := closed.duplicate()
	var tapped := squeezed(delta, pull, moved) and rest > PAUSE
	if _wait == 0.0:
		_from = at[hand]
	for i in 2:
		if closed[i] and not was[i] and visuals.catch(i):
			felt.emit(i, 0.5, 0.04)
			if _wait == 0.0:
				held = i
				_wait = 1.0
	visuals.grips = closed
	rest = 0.0 if held >= 0 else rest + delta
	if held >= 0:
		if before != held:
			_last = at[hand]
			_steered = 0
			felt.emit(held, 0.25, 0.02)
		if not visuals.holding(held):
			_drag(visuals, _last, at[hand], head)
		_last = at[hand]
	return tapped


## True when a short squeeze of one of them ends.
func squeezed(delta: float, pull: Array[float], moved := 0.0) -> bool:
	var fresh := -1
	var down := 0
	for i in 2:
		var was: bool = closed[i]
		closed[i] = pull[i] > (0.35 if was else 0.7)
		down += int(closed[i])
		if closed[i] and not was:
			fresh = i
	if down == 1 and fresh < 0:
		if _wait >= 0.0:
			_wait += delta
			if _wait > HOLDS or moved > 1.0:
				held = hand
		return false
	var tapped := down == 0 and _wait >= 0.0 and held < 0
	held = -1
	_wait = -1.0
	if down == 1:
		_wait = 0.0
		hand = fresh
	return tapped


## The visual follows the turning of the wrist, and the sweep of the arm around the listener.
func _drag(visuals: Visuals, from: Transform3D, to: Transform3D, head: Vector3) -> void:
	var turn := (to.basis.orthonormalized() * from.basis.orthonormalized().inverse()).get_rotation_quaternion()
	var by := turn.get_axis() * turn.get_angle() if turn.get_angle() > 0.0002 else Vector3.ZERO
	if visuals.pinned():
		# The hand's beam pushes the near side of the thing, as one turns a globe; rolling the
		# wrist rolls it.
		var middle := visuals.middle()
		var far := from.origin.distance_to(middle)
		var push := to.origin - to.basis.z.normalized() * far - from.origin + from.basis.z.normalized() * far
		var beam := -to.basis.z.normalized()
		visuals.hold((head - middle).normalized().cross(push) + beam * by.dot(beam), 0.0)
		return
	var chest := head + Vector3.DOWN * 0.2
	var a := from.origin - chest
	var b := to.origin - chest
	if a.length() > 0.1 and b.length() > 0.1 and a.angle_to(b) > 0.0002:
		by += a.cross(b).normalized() * a.angle_to(b)
	visuals.hold(by, a.length() - b.length())
	# On the light cycle the hand points out the way instead, once per squeeze and side.
	var side := -to.basis.z.normalized().x
	var want := int(signf(side)) if absf(side) > 0.4 else 0
	if want != 0 and want != _steered and visuals.steer(want):
		_steered = want
		felt.emit(held, 0.6, 0.05)

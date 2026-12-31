class_name Link
extends RefCounted
## One thread from the body to a visual: what it reads, what becomes of that, and what it moves.
## Made by Visual.link(); the calls can be strung together and work in the order they stand.
##     link("hands.apart").span(0.2, 1.4).curve(2.0).smooth(0.3).to("size")
## The end always glides, so nothing in the picture jumps with a hand. Whatever is not
## there right now (a hand out of sight, the menu open) leaves the target alone, see back().

const LEAST := 0.04  # seconds; no link is stiffer than this
const DIM := 0.35  # how much of its range a brightness may change in a second: below three flashes

var names: PackedStringArray = []
var target: Variant  # a name, or a function that takes the value
var stirred := 0.0  # how far it has moved its target so far; for tests

var _of: Object  # the visual
var _formula := Callable()
var _steps: Array[Array] = []  # [what, numbers ..., memory]
var _gates: Array = []
var _ease := 0.12
var _spring := Vector2.ZERO  # hertz, damping
var _dim := false
var _range := 1.0
var _back := false
var _uniforms: Array[ShaderMaterial] = []
var _own := false  # the target is a variable of the visual
var _ready := false
var _dead := false
var _value: Variant
var _home: Variant
var _speed: Variant
var _in := 0.0  # it takes hold gently


func _init(of: Object, sources: PackedStringArray, formula: Callable) -> void:
	_of = of
	names = sources
	_formula = formula
	var known := Body.names()
	for name in names:
		if not known.has(name):
			_give_up("Die Quelle \"%s\" gibt es nicht" % name)
	if names.size() != 1 and not formula.is_valid():
		_give_up("Mehrere Quellen brauchen eine Formel")


# --- What becomes of the value

## From one range to another, and never beyond it.
func span(from: float, to_: float, low := 0.0, high := 1.0) -> Link:
	_steps.append(["span", from, to_, low, high])
	_range = absf(high - low)
	return self


## Over 1: careful at first, then faster. Below 1 the other way round. Meant for 0 to 1 or -1 to 1.
func curve(power: float) -> Link:
	_steps.append(["curve", power])
	return self


## Small movements around zero count for nothing.
func dead(width: float) -> Link:
	_steps.append(["dead", width])
	return self


## 1 from `on` upwards, until it falls below `off`; otherwise 0.
func snap(on: float, off: float) -> Link:
	_steps.append(["snap", on, off, false])
	return self


## Adds up: the value becomes a speed, and the target runs on with it.
func sum(per_second := 1.0) -> Link:
	_steps.append(["sum", per_second, null])
	return self


## A formula of one's own: gets the value, returns a number, a vector or a colour.
func then(formula: Callable) -> Link:
	_steps.append(["then", formula])
	return self


# --- How it moves there

func smooth(seconds: float) -> Link:
	_ease = maxf(seconds, LEAST)
	return self


## Swings over and comes to rest: `damping` 1 not at all, 0.3 for a long while.
func spring(hertz: float, damping := 0.5) -> Link:
	_spring = Vector2(clampf(hertz, 0.05, 5.0), clampf(damping, 0.1, 2.0))
	return self


## For everything that makes the picture lighter or darker: too slow to flash.
func light() -> Link:
	_dim = true
	_ease = maxf(_ease, 0.4)
	return self


# --- When

## Only as far as this is above 0: a source, or a function that returns 0 to 1.
func only(gate: Variant) -> Link:
	if gate is String and not Body.names().has(gate):
		_give_up("Die Quelle \"%s\" gibt es nicht" % gate)
	else:
		_gates.append(gate)
	return self


## Not while a grip turns the whole visual.
func unless_held() -> Link:
	_gates.append("")
	return self


## Returns to where it began when it has nothing to go by. Otherwise it stays as it is.
func back() -> Link:
	_back = true
	return self


## A variable of the module, a uniform of its shaders, or a function that takes the value.
func to(what: Variant) -> Link:
	target = what
	return self


# --- Once a frame

func follow(delta: float) -> void:
	if _dead or (not _ready and not _find()):
		return
	delta = clampf(delta, 0.0, 0.05)
	if _own:
		_value = _of.get(target)
		if _value is int:  # "var size := 0" is meant to glide as well
			_value = float(_value)
	var weight := _weight()
	_in = lerpf(_in, 1.0, 1.0 - exp(-delta * 8.0)) if weight > 0.0 else 0.0
	var goal: Variant = null
	if weight > 0.0:
		goal = _work(delta * weight)
		if _dead:
			return
	if goal == null:
		weight = 0.0
	if weight > 0.0 and _value == null:
		_home = goal * 0.0
		_value = _home
	if weight == 0.0 and (not _back or _value == null):
		_speed = null
		return
	if weight > 0.0 and typeof(goal) != typeof(_value):
		_give_up("Das Ziel \"%s\" ist %s, die Verknüpfung liefert %s" % [target, type_string(typeof(_value)), type_string(typeof(goal))])
		return
	var pace := weight * _in
	if _back:
		goal = _home if weight == 0.0 else lerp(_home, goal, weight)
		pace = _in if weight > 0.0 else 1.0
	var next: Variant = _glide(goal, delta * pace)
	if _dim:
		var step: Variant = next - _value
		var size := _size(step)
		var most := DIM * _range * delta
		if size > most:
			next = _value + step * (most / size)
	if not is_finite(_size(next)):
		_speed = null
		return
	_value = next
	stirred = maxf(stirred, _size(_value - _home))
	if target is Callable:
		target.call(_value)
	elif _own:
		_of.set(target, _value)
	else:
		for m in _uniforms:
			m.set_shader_parameter(target, _value)


## Does it follow hands that are raised right now?
func led() -> bool:
	return "hands.raised" in _gates and Body.on("hands.raised") and Body.read("hands.raised") > 0.6


func _weight() -> float:
	for name in names:
		if not Body.on(name):
			return 0.0
	var w := 1.0
	for gate: Variant in _gates:
		if gate is Callable:
			w *= clampf(float(gate.call()), 0.0, 1.0)
		elif gate == "":
			w *= 0.0 if _of.host and (_of.host.grips[0] or _of.host.grips[1]) else 1.0
		else:
			w *= clampf(Body.read(gate), 0.0, 1.0) if Body.on(gate) else 0.0
	return w if is_finite(w) else 0.0


func _work(delta: float) -> Variant:
	var x: Variant
	if _formula.is_valid():
		x = _formula.callv(Array(names).map(Body.read))
	else:
		x = Body.read(names[0])
	for s in _steps:
		if s[0] == "then":
			x = s[1].call(x)
		x = _plain(x)
		if x == null:
			return null
		match s[0]:
			"sum":
				if s[2] == null:  # goes on from where the target stands
					s[2] = _value if s == _steps.back() and typeof(_value) == typeof(x) else x * 0.0
				s[2] += x * s[1] * delta
				x = s[2]
			"dead":
				var size := _size(x)
				x = x * (maxf(size - s[1], 0.0) / size) if size > 0.0 else x
			"span", "curve", "snap":
				if not x is float:
					_give_up("%s() braucht eine Zahl" % s[0])
					return null
				if s[0] == "span":
					x = lerpf(s[3], s[4], clampf(inverse_lerp(s[1], s[2], x), 0.0, 1.0))
				elif s[0] == "curve":
					x = signf(x) * pow(absf(x), s[1])
				else:
					s[3] = x > (s[2] if s[3] else s[1])
					x = float(s[3])
	x = _plain(x)
	return x if x != null and is_finite(_size(x)) else null


func _plain(x: Variant) -> Variant:
	if x is int or x is bool:
		return float(x)
	if x is float or x is Vector2 or x is Vector3 or x is Color:
		return x
	_give_up("Eine Formel muss eine Zahl, einen Vektor oder eine Farbe liefern")
	return null


func _glide(goal: Variant, delta: float) -> Variant:
	if _spring == Vector2.ZERO:
		return lerp(_value, goal, 1.0 - exp(-delta / _ease))
	if _speed == null:
		_speed = goal * 0.0
	var w := TAU * _spring.x
	var parts := maxi(ceili(delta * w / 0.4), 1)
	var at: Variant = _value
	for n in parts:
		_speed += ((goal - at) * w * w - _speed * 2.0 * _spring.y * w) * (delta / parts)
		at += _speed * (delta / parts)
	return at


static func _size(x: Variant) -> float:
	if x is Color:
		return Vector4(x.r, x.g, x.b, x.a).length()
	return absf(x) if x is float else x.length()


## Looks for the target once everything is built. Where it stands now is its home.
func _find() -> bool:
	_ready = true
	if target is Callable:
		return true
	if target == null:
		_give_up("Das Ziel fehlt: to(...) nicht vergessen")
		return false
	for p: Dictionary in _of.get_property_list():
		if p.name == target and p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			_own = true
			_home = _plain((_of.get_meta("began", {}) as Dictionary).get(target, _of.get(target)))
			return not _dead
	for m: ShaderMaterial in _of.mats:
		for u: Dictionary in m.shader.get_shader_uniform_list():
			if u.name == target:
				_uniforms.append(m)
				_home = m.get_shader_parameter(target)
				if _home == null:
					_home = RenderingServer.shader_get_parameter_default(m.shader.get_rid(), target)
	_value = _home
	if _uniforms.is_empty():
		_give_up("Das Ziel \"%s\" ist weder eine Variable noch ein Shader-Wert" % target)
	return not _dead


func _give_up(why: String) -> void:
	if not _dead:
		push_warning("Modul %s: Verknüpfung %s: %s." % [_of.title if "title" in _of else "?", " + ".join(names), why])
	_dead = true


func _to_string() -> String:
	return "%s -> %s" % [" + ".join(names), target if target is String else "Funktion"]

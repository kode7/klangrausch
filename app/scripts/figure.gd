class_name Figure
extends MultiMeshInstance3D
## The listener's own body: dark limbs with glowing edges, as much of it as is wished. Hands come
## from the headset joint by joint. Everything else is worked out from the head and the wrists:
## elbows and knees bend where limbs of a usual length have to, the hips hang below the head, and
## the feet stay where they stand until the body has moved on, then one after the other follows.

enum { NOTHING, HANDS, ARMS, TRUNK, WHOLE }
const NAMES: Array[String] = ["Nicht zu sehen", "Nur die Hände", "Arme und Hände", "Oberkörper", "Ganz, mit Beinen"]
const LIMBS := 80
const WRIST := XRHandTracker.HAND_JOINT_WRIST
const KNUCKLE := XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL
const FINGERS: Array[int] = [XRHandTracker.HAND_JOINT_THUMB_METACARPAL, XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL,
	XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL, XRHandTracker.HAND_JOINT_RING_FINGER_PHALANX_PROXIMAL,
	XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL]
const STEP := 0.30  # seconds a foot is on its way
const FAR := 0.17  # metres it may lag behind
const LOST := 0.35  # seconds until an arm that nobody sees any more hangs down

var level := WHOLE
var tall := 1.74  # metres, learnt from how high the head is
var _used := 0
var _yaw := 0.0
var _placed := false
var _seen: Array[float] = [0.0, 0.0]  # 1 while the hand is tracked
var _wrists: Array[Transform3D] = [Transform3D(), Transform3D()]
var _joints: Array[PackedVector3Array] = [_open_hand(0), _open_hand(1)]  # seen from the wrist
var _feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _toes: Array[float] = [0.0, 0.0]  # where they point
var _from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _turned: Array[float] = [0.0, 0.0]
var _knees: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _going: Array[float] = [1.0, 1.0]  # 0 to 1 while a foot is in the air
var _last := 0  # the foot that went last
var _trod := 99.0  # seconds since the last step on the spot
var _run := 0.0
var _shine := 0.5
var _lit: Array[float] = [0.0, 0.0]


func _init() -> void:
	var limb := CapsuleMesh.new()
	limb.radius = 1.0
	limb.height = 4.0
	limb.radial_segments = 24
	limb.rings = 5
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = limb
	multimesh.instance_count = LIMBS
	multimesh.visible_instance_count = 0
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/figure.gdshader")
	material_override = m
	custom_aabb = AABB(Vector3.ONE * -50.0, Vector3.ONE * 100.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true


## `hands`: for each the 26 joints in the room, or none. `presses`: how much each does.
func follow(eye: Transform3D, hands: Array[PackedVector3Array], presses: Array[float], floor_at: float, standing: bool, delta: float) -> void:
	_used = 0
	visible = level > NOTHING and eye.is_finite()
	if not visible:
		return
	delta = minf(delta, 0.05)
	_learn(eye.origin.y - floor_at, standing, delta)
	var scale_by := tall / 1.74
	_run += delta * (0.15 + 0.5 * Audio.energy)
	_shine = lerpf(_shine, clampf(Audio.energy * 1.2, 0.25, 1.0), 1.0 - exp(-delta / 0.8))
	for i in 2:
		_lit[i] = lerpf(_lit[i], presses[i], 1.0 - exp(-delta / 0.12))
		_seen[i] = move_toward(_seen[i], 0.0 if hands[i].is_empty() else 1.0, delta / LOST)
		if not hands[i].is_empty():
			_take(i, hands[i])
	# Upright, below the head and a little behind the eyes.
	var skull := eye.origin + eye.basis * Vector3(0, -0.02, 0.09) * scale_by
	var goal := _heading(eye, skull)
	if not _placed:
		_yaw = goal
	var off := angle_difference(_yaw, goal)
	_yaw += (off - clampf(off, -0.45, 0.45)) * (1.0 - exp(-delta / 0.12)) + off * (1.0 - exp(-delta / 1.2))
	var ahead := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	var hip := Vector3(skull.x, 0, skull.z)
	var bent := clampf(1.0 - (eye.origin.y - floor_at) / (tall * 0.935), 0.0, 0.6)  # knees, or a chair
	_stand(hip - ahead * 0.02 + ahead * bent * 0.75, right, floor_at, delta)
	var between := (_feet[0] + _feet[1]) * 0.5 - ahead * bent * 0.75
	hip = hip.lerp(Vector3(between.x, 0, between.z), 0.35)
	hip.y = maxf(eye.origin.y - 0.415 * tall, floor_at + 0.24)
	var neck := skull + Vector3(0, -0.20 * scale_by, 0)
	var up := (neck - hip).normalized()
	var back := ahead * -0.035 * scale_by  # one looks past the chest at the feet
	var chest := hip.lerp(neck, 0.62) + back
	if level >= TRUNK:
		_put(hip + up * 0.03, hip.lerp(neck, 0.42) + back, 0.092 * scale_by, 0.078 * scale_by, right, 1.55)
		_put(hip.lerp(neck, 0.50) + back, chest + up * 0.05, 0.080 * scale_by, 0.090 * scale_by, right, 1.80)
		_put(neck - up * 0.04, neck + up * 0.05, 0.052 * scale_by, 0.046 * scale_by, right, 1.0)
	for i in 2:
		var side := right * (-1.0 if i == 0 else 1.0)
		var shoulder := neck - up * 0.055 * scale_by + side * 0.175 * scale_by
		_arm(i, shoulder, side, ahead, scale_by)
		if level >= TRUNK:
			_put(neck - up * 0.035, shoulder, 0.052 * scale_by, 0.058 * scale_by, ahead, 0.85)
		if level >= WHOLE:
			_leg(i, hip + side * 0.088 * scale_by, side, ahead, scale_by)
	multimesh.visible_instance_count = _used
	var m := material_override as ShaderMaterial
	for p: Array in [["color", Look.now.lit], ["color2", Look.now.lit2], ["heart", chest], ["shine", _shine], ["run", fposmod(_run, TAU / 5.0 * 64.0)]]:
		m.set_shader_parameter(p[0], p[1])
	_placed = true


## Seated nobody can tell how tall somebody is.
func _learn(high: float, standing: bool, delta: float) -> void:
	var would := high / 0.935
	if standing and would > 1.35 and would < 2.15:
		if would > tall:
			tall = lerpf(tall, would, 1.0 - exp(-delta / 0.8))
		elif would > tall * 0.93:
			tall = lerpf(tall, would, 1.0 - exp(-delta / 30.0))


## Where the chest faces: mostly where the head does, and a little towards the hands. Looking
## straight down the top of the head tells the way.
func _heading(eye: Transform3D, skull: Vector3) -> float:
	var looks := -eye.basis.z
	var way := looks - eye.basis.y * looks.y
	way.y = 0.0
	way = way.normalized() if way.length() > 0.05 else Vector3(-sin(_yaw), 0, -cos(_yaw))
	if _seen[0] > 0.9 and _seen[1] > 0.9:
		var hands := (_wrists[0].origin + _wrists[1].origin) * 0.5 - skull
		hands.y = 0.0
		if hands.length() > 0.15 and hands.dot(way) > 0.0:
			way = (way + hands.normalized() * 0.6).normalized()
	return atan2(-way.x, -way.z)


## A hand as it is seen, remembered from its wrist so that it can hang down when it is lost.
func _take(i: int, joints: PackedVector3Array) -> void:
	var ahead := joints[KNUCKLE] - joints[WRIST]
	var across := joints[XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL] - joints[XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL]
	if ahead.cross(across).length() < 0.0001:
		return
	_wrists[i] = Transform3D(Basis.looking_at(ahead, across), joints[WRIST])
	var back := _wrists[i].affine_inverse()
	for n in joints.size():
		_joints[i][n] = back * joints[n]


func _arm(i: int, shoulder: Vector3, side: Vector3, ahead: Vector3, by: float) -> void:
	var on := smoothstep(0.0, 1.0, _seen[i])
	if level < ARMS and on < 0.01:
		return
	# At rest it hangs, the palm towards the thigh and the thumb ahead.
	var hangs := Transform3D(Basis.looking_at(Vector3.DOWN + ahead * 0.15, ahead), shoulder + Vector3.DOWN * 0.50 * by + side * 0.07 + ahead * 0.05)
	var wrist := hangs.interpolate_with(_wrists[i], on)
	if level >= ARMS:
		var reach := wrist.origin - shoulder
		shoulder += reach.normalized() * clampf(reach.length() - 0.50 * by, 0.0, 0.09)  # it goes along
		var elbow := _bend(shoulder, wrist.origin, 0.285 * by, 0.255 * by, Vector3.DOWN + side * 0.55 - ahead * 0.35)
		_put(shoulder, elbow, 0.050 * by, 0.038 * by, side, 1.0)
		_put(elbow, wrist.origin, 0.038 * by, 0.025 * by, wrist.basis.y, 1.12)
	var at := _joints[i]
	var glows := _lit[i]
	var flat := wrist.basis.y  # from the little finger to the thumb
	_put(wrist * at[WRIST], wrist * at[KNUCKLE], 0.014, 0.0145, flat, 2.5, glows * 0.4)
	for f in FINGERS.size():
		var thick: float = [0.0125, 0.0100, 0.0102, 0.0096, 0.0084][f]
		if f == 0:
			_put(wrist * at[WRIST], wrist * at[FINGERS[0]], 0.012, 0.014, flat, 1.0, glows * 0.4)
		for n in 3:
			_put(wrist * at[FINGERS[f] + n], wrist * at[FINGERS[f] + n + 1], thick * (1.0 - 0.10 * n), thick * (0.90 - 0.10 * n), flat, 1.0, glows)


## Each foot stays until the body has moved on or turned, and never both are in the air.
func _stand(middle: Vector3, right: Vector3, floor_at: float, delta: float) -> void:
	var fresh := Body.steps[0].z < _trod and Body.steps[0].w > 0.0
	_trod = Body.steps[0].z if Body.steps[0].w > 0.0 else 99.0
	var worst := -1
	var by := 0.0
	for i in 2:
		var home := middle + right * (-0.105 if i == 0 else 0.105)
		home.y = floor_at
		var points := _yaw + (0.16 if i == 0 else -0.16)
		if not _placed or _feet[i].distance_to(home) > 1.2:
			_feet[i] = home
			_toes[i] = points
			_going[i] = 1.0
		if _going[i] < 1.0:
			_going[i] = minf(_going[i] + delta / STEP, 1.0)
			var t := smoothstep(0.0, 1.0, _going[i])
			_feet[i] = _from[i].lerp(home, t)  # above the floor on its way
			_feet[i].y = floor_at + 0.075 * sin(PI * _going[i])
			_toes[i] = lerp_angle(_turned[i], points, t)
			continue
		_feet[i].y = floor_at
		var need := Vector2(_feet[i].x - home.x, _feet[i].z - home.z).length() / FAR + absf(angle_difference(_toes[i], points)) / 0.6
		if fresh:
			need += 1.0 if i == _last else 1.5
		if need > by:
			by = need
			worst = i
	if worst >= 0 and by > 1.0 and _going[0] >= 1.0 and _going[1] >= 1.0:
		_from[worst] = _feet[worst]
		_last = worst
		_turned[worst] = _toes[worst]
		_going[worst] = 0.0


func _leg(i: int, hip: Vector3, side: Vector3, ahead: Vector3, by: float) -> void:
	var points := Vector3(-sin(_toes[i]), 0, -cos(_toes[i]))
	var lifted := sin(PI * _going[i]) if _going[i] < 1.0 else 0.0
	var ankle := _feet[i] + Vector3(0, (0.075 + 0.02 * lifted) * by, 0)
	var knee := _bend(hip, ankle, 0.245 * tall, 0.246 * tall, ahead + points + side * 0.15)
	_knees[i] = knee
	_put(hip, knee, 0.078 * by, 0.052 * by, side, 1.0)
	_put(knee, ankle, 0.052 * by, 0.034 * by, side, 1.0)
	var heel := _feet[i] - points * 0.045 * by + Vector3(0, 0.032 + 0.05 * lifted, 0)
	_put(heel, _feet[i] + points * 0.165 * by + Vector3(0, 0.026, 0), 0.032 * by, 0.026 * by, points.cross(Vector3.UP), 1.35)


## The joint between two limbs of the lengths `a` and `b`, bent towards `out`.
static func _bend(from: Vector3, to: Vector3, a: float, b: float, out: Vector3) -> Vector3:
	var way := to - from
	var d := maxf(way.length(), 0.01)
	way /= d
	var x := clampf((a * a - b * b + d * d) / (2.0 * d), -a, a)
	if d >= a + b:
		return from + way * d * a / (a + b)
	var bow := out - way * out.dot(way)
	return from + way * x + (bow.normalized() if bow.length() > 0.001 else Vector3.ZERO) * sqrt(maxf(a * a - x * x, 0.0))


## A limb from one point to another. `broad`: how much wider it is towards `side`.
func _put(from: Vector3, to: Vector3, thick: float, thin: float, side: Vector3, broad := 1.0, glows := 0.0) -> void:
	if _used >= LIMBS or not from.is_finite() or not to.is_finite():
		return
	var way := to - from
	var long := way.length()
	way = way / long if long > 0.0001 else Vector3.UP
	var x := side - way * side.dot(way)
	x = x.normalized() if x.length() > 0.001 else (Vector3.RIGHT if absf(way.x) < 0.9 else Vector3.FORWARD).cross(way).normalized()
	multimesh.set_instance_transform(_used, Transform3D(Basis(x * broad, way, x.cross(way)), from))
	multimesh.set_instance_custom_data(_used, Color(thick, thin, long, glows))
	_used += 1


## A hand around a controller, whose joints nobody tells.
static func gripped(i: int, controller: Transform3D) -> PackedVector3Array:
	var out := _open_hand(i, 0.75)
	var wrist := controller * Transform3D(Basis(), Vector3(0, -0.01, 0.085))
	for n in out.size():
		out[n] = wrist * out[n]
	return out


## A relaxed hand, seen from its wrist: -z along the fingers, y towards the thumb.
static func _open_hand(i: int, curl := 0.25) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(XRHandTracker.HAND_JOINT_MAX)
	var palm := -1.0 if i == 0 else 1.0  # which way it closes, along x
	out[XRHandTracker.HAND_JOINT_PALM] = Vector3(0, 0, -0.05)
	var thumb: Array[Vector3] = [Vector3(0.012 * palm, 0.026, -0.030), Vector3(0.022 * palm, 0.044, -0.062), Vector3(0.028 * palm, 0.050, -0.092), Vector3(0.032 * palm, 0.050, -0.115)]
	for n in 4:
		out[XRHandTracker.HAND_JOINT_THUMB_METACARPAL + n] = thumb[n]
	for f in 4:
		var y: float = [0.030, 0.008, -0.013, -0.032][f]
		var long: float = [0.90, 1.0, 0.93, 0.74][f]
		var first := XRHandTracker.HAND_JOINT_INDEX_FINGER_METACARPAL + f * 5
		var at := Vector3(0, y, -0.088 + absf(f - 1.0) * 0.004)
		out[first] = Vector3(0, y * 0.6, -0.025)
		out[first + 1] = at
		var bend := curl
		for n in 3:
			at += Vector3(sin(bend) * palm, 0, -cos(bend)) * [0.043, 0.027, 0.021][n] * long
			out[first + 2 + n] = at
			bend += 0.03 + curl
	return out

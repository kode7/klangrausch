class_name Hand
extends MeshInstance3D
## One hand of the listener, with skin over the joints the headset sees. Only where the joints are
## counts, not how they are turned: every bone points from one to the next, its length and the
## breadth of the hand are those of whoever wears the headset. The mesh is a right hand; the left one is
## worked out in a mirror.

const SKIN := preload("res://meshes/hand.res")
const WRIST := XRHandTracker.HAND_JOINT_WRIST
const KNUCKLE := XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL
const INDEX := XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL
const LITTLE := XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL
const CHAINS: Array[Vector2i] = [Vector2i(XRHandTracker.HAND_JOINT_THUMB_METACARPAL, 3), Vector2i(XRHandTracker.HAND_JOINT_INDEX_FINGER_METACARPAL, 4),
	Vector2i(XRHandTracker.HAND_JOINT_MIDDLE_FINGER_METACARPAL, 4), Vector2i(XRHandTracker.HAND_JOINT_RING_FINGER_METACARPAL, 4),
	Vector2i(XRHandTracker.HAND_JOINT_PINKY_FINGER_METACARPAL, 4)]  # first joint, how many bones

static var _back: Array[Transform3D] = []  # from the hand at rest into each bone
static var _long: Array[float] = []

var _mirror := Transform3D()
var _rows := PackedVector4Array()
var _broad := 1.0


func _init(i: int) -> void:
	mesh = SKIN
	if i == 0:
		_mirror = Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
	_rows.resize(60)
	_outfit(self)
	if _back.is_empty():
		var joints: PackedVector3Array = SKIN.get_meta("joints")
		for bone in _bones(joints):
			_back.append(bone.affine_inverse())
		_long = _lengths(joints)


## The 26 joints in the room.
func wear(joints: PackedVector3Array) -> void:
	transform = _mirror
	if _mirror.basis.x.x < 0.0:
		joints = joints.duplicate()
		for n in joints.size():
			joints[n].x = -joints[n].x
	var bones := _bones(joints)
	var long := _lengths(joints)
	_broad = clampf(long[0] / _long[0], 0.75, 1.30)
	for n in bones.size():
		var stretch := clampf(long[n] / _long[n], 0.6, 1.5)
		var t := bones[n] * Transform3D(Basis.from_scale(Vector3(_broad, _broad, stretch)), Vector3.ZERO) * _back[n]
		for row in 3:
			_rows[n * 3 + row] = Vector4(t.basis.x[row], t.basis.y[row], t.basis.z[row], t.origin[row])
	(material_override as ShaderMaterial).set_shader_parameter("bones", _rows)


## From shoulder to wrist, with muscles. `turned` tells how the wrist is: y towards the thumb.
class Arm:
	extends MeshInstance3D
	const SKIN := preload("res://meshes/arm.res")
	var _mirror := Transform3D()
	var _rows := PackedVector4Array()

	func _init(i: int) -> void:
		mesh = SKIN
		if i == 0:
			_mirror = Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
		_rows.resize(60)
		Hand._outfit(self)
		(material_override as ShaderMaterial).set_shader_parameter("arm", true)

	func wear(shoulder: Vector3, elbow: Vector3, wrist: Vector3, turned: Basis, inwards: Vector3, by: float) -> void:
		transform = _mirror
		shoulder = _mirror * shoulder
		elbow = _mirror * elbow
		wrist = _mirror * wrist
		inwards = _mirror * inwards
		var thumb := _mirror * turned.y
		var rest: PackedVector3Array = SKIN.get_meta("joints")
		var upper := (elbow - shoulder).normalized()
		var fore := (wrist - elbow).normalized()
		# The biceps is on the side it bends to; stretched out there is none, then `inwards` tells.
		var front := fore - upper * fore.dot(upper) + (inwards - upper * inwards.dot(upper)) * 0.15
		var at_top := Basis.looking_at(upper, front)
		var at_elbow := Basis(Hand._arc(upper, fore)) * at_top
		var at_wrist := Basis.looking_at(fore, thumb)
		var halfway := Basis(at_elbow.get_rotation_quaternion().slerp(at_wrist.get_rotation_quaternion(), 0.5))
		var long := [shoulder.distance_to(elbow) / -rest[1].z, elbow.distance_to(wrist) / (rest[1].z - rest[2].z)]
		for n in 4:
			var basis: Basis = [at_top, at_elbow, halfway, at_wrist][n]
			var start := Transform3D(Basis(), -rest[mini(n, 1)])
			var t := Transform3D(basis, shoulder if n == 0 else elbow) * Transform3D(Basis.from_scale(Vector3(by, by, long[mini(n, 1)])), Vector3.ZERO) * start
			for row in 3:
				_rows[n * 3 + row] = Vector4(t.basis.x[row], t.basis.y[row], t.basis.z[row], t.origin[row])
		(material_override as ShaderMaterial).set_shader_parameter("bones", _rows)

	func dress(looks: Array) -> void:
		for p: Array in looks:
			(material_override as ShaderMaterial).set_shader_parameter(p[0], p[1])


static func _outfit(skin: MeshInstance3D) -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/hand.gdshader")
	skin.material_override = m
	skin.custom_aabb = AABB(Vector3.ONE * -50.0, Vector3.ONE * 100.0)
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skin.top_level = true


func dress(looks: Array) -> void:
	for p: Array in looks:
		(material_override as ShaderMaterial).set_shader_parameter(p[0], p[1])


## The wrist, then thumb to little finger. From joint to joint a bone only turns as far as it is bent.
static func _bones(at: PackedVector3Array) -> Array[Transform3D]:
	var ahead := at[KNUCKLE] - at[WRIST]
	var across := at[INDEX] - at[LITTLE]
	if ahead.cross(across).length() < 0.0001:
		ahead = Vector3.FORWARD
		across = Vector3.UP
	var whole := Basis.looking_at(ahead, across)
	var out: Array[Transform3D] = [Transform3D(whole, at[WRIST])]
	for chain in CHAINS:
		var turned := whole
		for n in chain.y:
			var from := at[chain.x + n]
			var way := at[chain.x + n + 1] - from
			if way.length() > 0.0005:
				turned = Basis(_arc(-turned.z, way.normalized())) * turned
			out.append(Transform3D(turned.orthonormalized(), from))
	return out


static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	return Quaternion(from.normalized(), to) if from.normalized().dot(to) > -0.999 else Quaternion(Vector3.UP, PI)


static func _lengths(at: PackedVector3Array) -> Array[float]:
	var out: Array[float] = [maxf(at[WRIST].distance_to(at[KNUCKLE]), 0.01)]
	for chain in CHAINS:
		for n in chain.y:
			out.append(maxf(at[chain.x + n].distance_to(at[chain.x + n + 1]), 0.001))
	return out

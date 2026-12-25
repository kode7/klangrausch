class_name HandLog
extends Node
## Writes down what the cameras see of the bare hands, four times a second: the ground on
## which thresholds for gestures are chosen. Runs only with KR_STATS, see main.gd.

const TIPS: Array[int] = [XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP, XRHandTracker.HAND_JOINT_MIDDLE_FINGER_TIP,
	XRHandTracker.HAND_JOINT_RING_FINGER_TIP, XRHandTracker.HAND_JOINT_PINKY_FINGER_TIP]

var head: Node3D
var _clock := 0.0
var _palms: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _fastest := 0.0  # how quickly the palms came together since the last line
var _nearest := 9.0


func _process(delta: float) -> void:
	var lines: Array[String] = []
	var apart := _palms[0].distance_to(_palms[1])
	var seen := 0
	for i in 2:
		var t := XRServer.get_tracker(["/user/hand_tracker/left", "/user/hand_tracker/right"][i]) as XRHandTracker
		if t == null or not t.has_tracking_data:
			continue
		seen += 1
		var at := func(joint: int) -> Vector3: return t.get_hand_joint_transform(joint).origin
		var wrist: Vector3 = at.call(XRHandTracker.HAND_JOINT_WRIST)
		var palm: Vector3 = at.call(XRHandTracker.HAND_JOINT_PALM)
		_palms[i] = palm
		# Out of the palm: across the hand from the little finger to the index, times along it.
		var across: Vector3 = at.call(XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL) - at.call(XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL)
		var out := across.cross(palm - wrist).normalized() * (1.0 if i == 0 else -1.0)
		var thumb: Vector3 = at.call(XRHandTracker.HAND_JOINT_THUMB_TIP)
		lines.append("%s Quelle %d, Daumen zu Fingern %s cm, Finger zur Handfläche %s cm, Handfläche zum Kopf %.2f" % ["LR"[i], t.hand_tracking_source,
			" ".join(TIPS.map(func(j: int) -> String: return "%.1f" % (thumb.distance_to(at.call(j)) * 100.0))),
			" ".join(TIPS.map(func(j: int) -> String: return "%.1f" % (palm.distance_to(at.call(j)) * 100.0))),
			out.dot((head.position - palm).normalized())])
	if seen == 2:
		var now := _palms[0].distance_to(_palms[1])
		_nearest = minf(_nearest, now)
		_fastest = maxf(_fastest, (apart - now) / maxf(delta, 0.004))
	_clock += delta
	if _clock < 0.25:
		return
	_clock = 0.0
	for line in lines:
		print("HAND ", line)
	if seen == 2:
		print("HAND beide: Abstand %.1f cm, Annäherung %.2f m/s" % [_nearest * 100.0, _fastest])
	_nearest = 9.0
	_fastest = 0.0

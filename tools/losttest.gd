extends SceneTree
## Hands and controllers that come and go, and what the grip may do; see tools/losttest.sh. The scripts
## are loaded late: when this one is read the autoloads are not there yet.

const APP := """extends "res://scripts/main.gd"
func _at_desk() -> bool: return false
"""
const HEADSET := """extends XRInterfaceExtension
var state := 5
func is_user_presence_supported() -> bool: return true
func is_user_present() -> bool: return true
func get_session_state() -> int: return state
"""
const D := 1.0 / 90.0

var app: Node3D
var bad := 0
var _controllers: Array[XRControllerTracker] = []
var _joints: Array[XRHandTracker] = []


func _init() -> void:
	_run.call_deferred()


func expect(what: String, good: bool) -> void:
	print("VERLUSTTEST %s: %s" % ["ok" if good else "FEHLER", what])
	bad += int(not good)


func script(code: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = code
	s.reload()
	return s


func _run() -> void:
	app = script(APP).new()
	app._frozen = true
	root.add_child(app)
	app.jukebox.picks = 1
	await create_timer(1.0).timeout
	app.set_process(false)
	app.xr = script(HEADSET).new()
	for i in 2:
		_controllers.append(XRControllerTracker.new())
		_controllers[i].name = ["left_hand", "right_hand"][i]
		XRServer.add_tracker(_controllers[i])
		_joints.append(XRHandTracker.new())
		_joints[i].name = ["/user/hand_tracker/left", "/user/hand_tracker/right"][i]
		XRServer.add_tracker(_joints[i])
	await _controller()
	await _menu()
	await _grip()
	await _bare()
	_rooms()
	print("VERLUSTTEST fertig, %d Fehler" % bad)
	quit(bad)


func see(i: int, at: Transform3D) -> void:
	_controllers[i].set_pose("aim", app.origin.global_transform.affine_inverse() * at, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	await process_frame


func lose(i: int) -> void:
	_controllers[i].invalidate_pose("aim")
	await process_frame


func sense(seconds: float) -> void:
	for n in int(seconds / D):
		app._sense(D)


func _controller() -> void:
	sense(1.0)
	expect("Vor dem ersten Bild ist keine Hand da", not app._live(0) and not app._live(1))
	await see(0, Transform3D(Basis.IDENTITY, Vector3(-0.2, 1.5, -0.4)))
	sense(0.05)
	expect("Ein Controller ist da, sobald er gesehen wird", app._live(0) and not app._live(1) and not app._held_things()[0].is_empty())
	await lose(0)
	sense(0.15)
	expect("Einen Augenblick verdeckt zählt nicht", app._live(0))
	sense(0.3)
	expect("Verloren ist er weg, mit Licht und Skelett", not app._live(0) and app._held_things()[0].is_empty() and app._skeletons[0].is_empty())


func _menu() -> void:
	app.camera.global_basis = Basis.IDENTITY
	app.ui_open = false
	app._toggle_menu()
	await create_timer(0.5).timeout
	var from: Vector3 = app.camera.global_position + Vector3(-0.2, -0.1, 0)
	await see(0, Transform3D(Basis.looking_at(app.menu.dock.global_position - from), from))
	sense(0.05)
	app._pointers()
	expect("Der Strahl liegt auf dem Menü", app.pointer.meets())
	await lose(0)
	sense(0.5)
	for n in 60 * 90:
		app._pointers()
		app._auto_hide(D)
	expect("Ein verlorener Controller hält das Menü nicht offen", not app.ui_open)
	app._toggle_menu()
	app.camera.global_basis = Basis(Vector3.UP, 1.2)
	var there: Vector3 = app.menu.dock.global_position
	for n in 60 * 90:
		app._auto_hide(D)
	expect("Von selbst geht es zu, auch hinter dem Rücken, statt vor die Augen zu springen",
		not app.ui_open and app.menu.dock.global_position.distance_to(there) < 0.05)
	app.camera.global_basis = Basis.IDENTITY


func squeeze(i: int, hold: float) -> void:
	for down: float in [1.0, 0.0]:
		_controllers[i].set_input("grip", down)
		await process_frame
		for n in int((hold if down > 0.0 else 0.1) / D):
			app._sense(D)
			app._grips(D)


func _grip() -> void:
	var visuals: Node3D = app.visuals
	visuals.show_visual(visuals.ids.find("trance"))  # one that takes nothing in its hands
	while visuals._next >= 0 or visuals.blending():
		await process_frame
	await see(0, Transform3D(Basis.IDENTITY, Vector3(-0.2, 1.5, -0.4)))
	app.grips.rest = 9.0
	var was: int = visuals._next if visuals._next >= 0 else visuals.index
	await squeeze(0, 0.1)
	var next: int = visuals._next if visuals._next >= 0 else visuals.index
	expect("Kurz gedrückt: das nächste Visual", next != was)
	app.grips.rest = 9.0
	app.ui_open = true
	await squeeze(0, 0.1)
	expect("Bei offenem Menü nicht", (visuals._next if visuals._next >= 0 else visuals.index) == next)
	app.ui_open = false
	app.grips.rest = 9.0
	_controllers[0].set_input("grip", 1.0)
	await process_frame
	for n in 9:
		app._sense(D)
		app._grips(D)
	await lose(0)
	for n in 90:
		app._sense(D)
		app._grips(D)
	_controllers[0].set_input("grip", 0.0)
	expect("Mitten im Druck verloren: auch nicht", (visuals._next if visuals._next >= 0 else visuals.index) == next and app.grips.held < 0)


func _bare() -> void:
	for i in 2:
		_controllers[i].profile = "/interaction_profiles/ext/hand_interaction_ext"
		_joints[i].hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_UNOBSTRUCTED
		_joints[i].has_tracking_data = true
		for j in XRHandTracker.HAND_JOINT_MAX:
			_joints[i].set_hand_joint_transform(j, Transform3D(Basis.IDENTITY, Vector3(-0.2 + 0.4 * i, 1.5, -0.4) + Vector3(0.004 * (j % 5), 0.0, -0.004 * j)))
		await see(i, Transform3D(Basis.IDENTITY, Vector3(-0.2 + 0.4 * i, 1.5, -0.4)))
	sense(0.5)
	expect("Bloße Hände sind da", app.gestures.bare == [true, true] and app._live(0) and app._live(1))
	app.xr.state = 4
	sense(1.0)
	expect("Im Menü von SteamVR gehören sie nicht uns", app.gestures.bare == [false, false] or not app.gestures.on("trigger", 0))
	app.xr.state = 5
	sense(0.5)
	expect("Danach wieder", app.gestures.bare == [true, true])
	for i in 2:
		_joints[i].has_tracking_data = false
		_joints[i].hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_UNKNOWN
		await lose(i)
	sense(5.0)
	expect("Außer Sicht bleibt nichts von ihnen", not app._live(0) and not app._live(1) and app._held_things() == ([{}, {}] as Array[Dictionary]) and app._skeletons[0].is_empty())


## Whoever stands in a visual is never turned by the grip.
func _rooms() -> void:
	var visuals: Node3D = app.visuals
	visuals.worn = true
	var turning: Array[String] = []
	for id: String in visuals.ids:
		var one: Node3D = visuals._build(visuals.ids.find(id))
		if one == null:
			continue
		var kept: Variant = visuals._now
		visuals._now = one
		visuals.grips = [true, false] as Array[bool]
		if visuals.holding(0):  # then the grip never gets as far as turning anything
			visuals._now = kept
			one.free()
			continue
		if id == "fraktal":  # among the mirrors
			one._shut = 1.0
			one._there = true
			one._since = 0.0
			one.step(D)
		for n in 90:
			visuals.hold(Vector3.UP * D, 0.0)
			visuals._step_hands(one, D)
		var by: float = one.grab.get_rotation_quaternion().get_angle()
		if id == "fraktal":
			by = maxf(by, one._room.get_rotation_quaternion().get_angle() - 0.06)  # it drifts by itself
		if by > 0.02 and one.pinned == null:
			turning.append("%s um %.0f°" % [id, rad_to_deg(by)])
		visuals._now = kept
		one.free()
	expect("Der Griff dreht keinen Raum, in dem man steht%s" % ("" if turning.is_empty() else ": " + ", ".join(turning)), turning.is_empty())

extends SceneTree
## The mouse on display glasses, where it belongs to the app alone and only its steps are told: do
## they reach every place of the picture and everything on it? See scripts/side_by_side.gd.

var twin: Node
var bad := 0


func _init() -> void:
	_run.call_deferred()


func expect(what: String, good: bool) -> void:
	print("BRILLENTEST %s: %s" % ["ok" if good else "FEHLER", what])
	bad += int(not good)


## As the system tells it: held, it always lies in the middle of the window.
func move(by: Vector2, at := Vector2(root.size) * 0.5) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	e.relative = by
	Input.parse_input_event(e)
	await process_frame
	await process_frame


func press(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = Vector2(root.size) * 0.5
	e.global_position = e.position
	Input.parse_input_event(e)
	await process_frame
	await process_frame


func _run() -> void:
	root.size = Vector2i(3840, 1080)
	var camera := Camera3D.new()
	root.add_child(camera)
	twin = load("res://scripts/side_by_side.gd").new(camera)
	root.add_child(twin)
	twin.fit(1.35)
	await process_frame
	expect("Jedes Auge bekommt %s" % twin.picture(), twin.picture() == Vector2i(1920, 1080))
	var flat: TextureRect = twin._halves[1].get_child(1)
	expect("Pult und Schrift liegen Punkt auf Punkt: %s aus %s, versetzt um %s" % [flat.size, twin.stage.size, flat.position.x],
		flat.size == Vector2(twin.stage.size) and flat.position.x == roundf(flat.position.x))
	await move(Vector2.ZERO, Vector2(1000, 500))
	var before: Vector2 = twin._at
	twin.holds = true
	await move(Vector2.ZERO)
	expect("Beim Festhalten springt der Zeiger nicht: %s, vorher %s" % [twin._at, before], twin._at.is_equal_approx(before))
	await move(Vector2(-5000, -5000))
	expect("Er kommt in die Ecke links oben und bleibt dort: %s" % twin._at, twin._at == Vector2.ZERO)
	await move(Vector2(5000, 5000))
	expect("und in die rechts unten: %s" % twin._at, twin._at == Vector2(twin.stage.size) - Vector2.ONE)
	# A key somewhere in the picture.
	var key := Button.new()
	key.position = Vector2(700, 420)
	key.size = Vector2(120, 40)
	twin.stage.add_child(key)
	var hits := [0]
	key.pressed.connect(func() -> void: hits[0] += 1)
	await process_frame
	var there := (key.get_global_rect().get_center() / Vector2(twin.stage.size_2d_override) * Vector2(twin.stage.size)).round()
	await move(there - twin._at)
	expect("Die Taste merkt, dass er darüber ist", key.is_hovered())
	await press(true)
	await press(false)
	expect("und lässt sich drücken: %d" % hits[0], hits[0] == 1 and twin._at.is_equal_approx(there))
	# To look around one pulls farther than the picture is wide.
	var ear := Ear.new()
	twin.stage.add_child(ear)
	await move(Vector2(5000, 0))
	await move(Vector2(300, 0))
	expect("Am Rand geht das Umsehen weiter: %.0f" % ear.last, ear.last > 100.0 and twin._at.x == twin.stage.size.x - 1)
	twin.holds = false
	before = twin._at
	await move(Vector2(3, 0))
	expect("Beim Loslassen springt er auch nicht", twin._at.is_equal_approx(before))
	root.propagate_notification(Node.NOTIFICATION_WM_MOUSE_EXIT)
	await move(Vector2.ZERO, Vector2(960, 270))
	expect("Kommt die Maus von außen, liegt er dort, wo sie ist: %s" % twin._at, twin._at.is_equal_approx(Vector2(twin.stage.size) * 0.25))
	print("BRILLENTEST fertig, %d Fehler" % bad)
	quit(bad)


class Ear:
	extends Node
	var last := 0.0

	func _input(e: InputEvent) -> void:
		if e is InputEventMouseMotion:
			last = e.relative.x

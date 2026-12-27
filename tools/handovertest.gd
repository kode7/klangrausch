extends SceneTree
## The real beginning, start.gd, and then the way into the headset; see tools/handovertest.sh.


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var start: Node = load("res://scripts/start.gd").new()
	root.add_child(start)
	var app: Node = start.get_child(-1)
	root.get_node("Audio").muted = true
	await create_timer(3.0).timeout
	app.visuals.show_visual(app.visuals.ids.find("quallen"))
	app.menu.headset_pressed.emit()

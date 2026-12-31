extends Node
## Starts the app, or with arguments after `--` the same app with its tests.


func _ready() -> void:
	if Updater.said_hello() or Updater.waited() or OnWindows.restarted():
		get_tree().quit()
		return
	if not OS.get_cmdline_user_args().is_empty():
		add_child(load("res://scripts/tests.gd").new())
		return
	var guard := OnlyOne.new()
	add_child(guard)
	if OS.get_name() != "Android" and guard.taken():
		guard.excuse()
	else:
		add_child(Main.new())

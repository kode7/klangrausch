extends Node
## Starts the app, or with arguments after `--` the same app with its tests.


func _ready() -> void:
	add_child(Main.new() if OS.get_cmdline_user_args().is_empty() else load("res://scripts/tests.gd").new())

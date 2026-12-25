extends SceneTree
## Prints the licences a finished build has to carry: Godot --headless --path app --script ../tools/licences.gd


func _init() -> void:
	print("Klangrausch enthält die folgende Software anderer.\n\n=== Godot Engine ===\n\n", Engine.get_license_text())
	for part in Engine.get_copyright_info():
		print("--- ", part.name)
		for piece: Dictionary in part.parts:
			for line: String in piece.copyright:
				print("    (c) ", line)
			print("    Lizenz: ", piece.license)
	var texts := Engine.get_license_info()
	for id: String in texts:
		print("\n=== ", id, " ===\n\n", texts[id])
	quit()

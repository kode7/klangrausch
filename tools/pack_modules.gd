extends SceneTree
## Packs every folder in app/modules into build/modules and writes the catalog; see tools/modules.sh.
## KR_FROM names another folder with modules, for tests.


func _init() -> void:
	await process_frame
	# Not by class name: that would compile it before the autoloads exist.
	var modules: GDScript = load("res://scripts/modules.gd")
	var packer: GDScript = load("res://scripts/module_pack.gd")
	var out := ProjectSettings.globalize_path("res://").path_join("../build/modules/").simplify_path()
	if OS.has_environment("KR_TO"):
		out = OS.get_environment("KR_TO")
	var from := OS.get_environment("KR_FROM") if OS.has_environment("KR_FROM") else "res://modules"
	DirAccess.make_dir_recursive_absolute(out)
	var catalog: Array[Dictionary] = []
	var bad := 0
	for id in DirAccess.get_directories_at(from):
		var folder := from.path_join(id)
		var told: Dictionary = load("res://scripts/workshop.gd").manifest(FileAccess.get_file_as_string(folder + "/module.json"))
		var m: Dictionary = told.info
		var picture := Image.load_from_file(ProjectSettings.globalize_path(folder + "/preview.png")) if FileAccess.file_exists(folder + "/preview.png") else null
		# What only this app cannot show is packed all the same, for another one.
		var trouble: String = told.trouble if m.is_empty() or modules.wrong(m) != "" else ""
		if trouble == "" and m.id != id.get_slice("@", 0):
			trouble = "Der Ordner heißt %s, id in module.json ist %s" % [id, m.id]
		if trouble == "" and (picture == null or not FileAccess.file_exists(folder + "/main.gd")):
			trouble = "main.gd oder preview.png fehlt"
		if trouble == "":
			trouble = load("res://scripts/licence.gd").trouble(m)
		for said: String in packer.complaints(folder) if trouble == "" else PackedStringArray():
			trouble += ("" if trouble == "" else "; ") + said
		if trouble != "":
			printerr("MODUL %s: falsch, wird nicht gepackt: %s" % [id, trouble])
			bad += 1
			continue
		var name := "%s-%s" % [m.id, m.version]
		var pack := out.path_join(name + ".pck")
		trouble = packer.pack(folder, "res://modules/%s/%s" % [m.id, m.version], pack, func(file: String) -> Resource: return load(file))
		if trouble != "":
			printerr("MODUL %s: falsch, wird nicht gepackt: %s" % [id, trouble])
			bad += 1
			continue
		picture.save_png(out.path_join(name + ".png"))
		m.sha256 = FileAccess.get_sha256(pack)
		m.picture = FileAccess.get_sha256(out.path_join(name + ".png"))
		m.size = FileAccess.get_file_as_bytes(pack).size()
		catalog.append(m)
		print("MODUL %s %s, %d KB" % [m.name, m.version, m.size / 1024])
	catalog.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.published > b.published or (a.published == b.published and (a.name < b.name or (a.name == b.name and modules.newer(a.version, b.version)))))
	var f := FileAccess.open(out.path_join("catalog.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(catalog, "\t"))
	f.close()
	quit(mini(bad, 1))

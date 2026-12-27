extends SceneTree
## Packs every folder in app/modules into build/modules and writes the catalog; see tools/modules.sh.
## In a package the files lie under res://modules/<id>/<version>/, so versions never meet.
## KR_FROM names another folder with modules, for tests.


func _init() -> void:
	await process_frame
	# Not by class name: that would compile it before the autoloads exist.
	var modules: GDScript = load("res://scripts/modules.gd")
	var out := ProjectSettings.globalize_path("res://").path_join("../build/modules/").simplify_path()
	if OS.has_environment("KR_TO"):
		out = OS.get_environment("KR_TO")
	var from := OS.get_environment("KR_FROM") if OS.has_environment("KR_FROM") else "res://modules"
	DirAccess.make_dir_recursive_absolute(out)
	var catalog: Array[Dictionary] = []
	var bad := 0
	for id in DirAccess.get_directories_at(from):
		var folder := from.path_join(id)
		var m: Dictionary = modules.read(FileAccess.get_file_as_string(folder + "/module.json"))
		var picture := Image.load_from_file(ProjectSettings.globalize_path(folder + "/preview.png")) if FileAccess.file_exists(folder + "/preview.png") else null
		if m.is_empty() or m.id != id.get_slice("@", 0) or picture == null or not FileAccess.file_exists(folder + "/main.gd"):
			printerr("MODUL %s: module.json, main.gd oder preview.png fehlt oder ist falsch" % id)
			bad += 1
			continue
		var trouble: String = load("res://scripts/licence.gd").trouble(m)
		if trouble != "":
			printerr("MODUL %s: falsch, wird nicht gepackt: %s" % [id, trouble])
			bad += 1
			continue
		var name := "%s-%s" % [m.id, m.version]
		var pack := out.path_join(name + ".pck")
		var p := PCKPacker.new()
		var made_files: Array[String] = []
		p.pck_start(pack)
		for file in DirAccess.get_files_at(folder):
			if file.get_extension() in ["gd", "gdshader", "gdshaderinc"]:
				p.add_file("res://modules/%s/%s/%s" % [m.id, m.version, file], ProjectSettings.globalize_path(folder.path_join(file)))
			elif file.get_extension() == "glsl":  # translated by the import, the app cannot do it itself
				var made := OS.get_cache_dir().path_join("%s-%s.res" % [name, file.get_basename()])
				ResourceSaver.save(load(folder.path_join(file)), made)
				p.add_file("res://modules/%s/%s/%s.res" % [m.id, m.version, file.get_basename()], made)
				made_files.append(made)
		p.flush()
		made_files.map(DirAccess.remove_absolute)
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

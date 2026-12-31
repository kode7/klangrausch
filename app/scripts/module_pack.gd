class_name ModulePack
## From the folder of a module to the package the app loads: tools/pack_modules.gd makes them for the
## catalog, workshop.gd for modules of one's own while the app runs. In a package the files lie in a
## folder of their own, so two versions never meet.

const CODE: Array[String] = ["gd", "gdshader", "gdshaderinc"]
const COMPUTE: Array[String] = ["glsl", "glslinc"]
const BESIDE: Array[String] = ["json", "png", "md", "txt"]  # belong to the folder, but not into the package

## What breaks elsewhere although it may run here: pattern, kinds of files, what to say, and does it break the app too?
const RULES: Array[Array] = [
	["^class_name", ["gd"], "class_name geht nicht: Zwei Fassungen eines Moduls hätten denselben Namen", true],
	["res://modules/", CODE + COMPUTE, "Dateien des Moduls relativ laden (preload(\"sim.gd\"), folder()): Im Paket liegen sie woanders", true],
	["exp\\(-pow\\(", ["gdshader", "gdshaderinc", "glsl", "glslinc"], "pow() mit negativer Zahl lässt auf AMD ganze Formen verschwinden: bump(x) nehmen", false],
]
## What a picture for music has no use for. Only a hint: code can hide what it does.
const REACHES := {
	"Dateien": "\\b(FileAccess|DirAccess|ResourceSaver|ConfigFile)\\b",
	"Netz": "\\b(HTTPRequest|HTTPClient|TCPServer|UDPServer|StreamPeer\\w*|PacketPeer\\w*|WebSocketPeer|ENet\\w*|WebRTC\\w*)\\b",
	"andere Programme": "\\bOS\\s*\\.\\s*(execute\\w*|create_process|create_instance|shell_\\w+|kill|set_environment|move_to_trash)",
	"nachgeladener Code": "\\b(ClassDB|GDExtension\\w*|load_resource_pack|source_code|set_script|Expression|JavaScriptBridge|get_singleton)\\b",
}


static func complaints(folder: String, only_breaking := false) -> PackedStringArray:
	var out: PackedStringArray = []
	for file in DirAccess.get_files_at(folder):
		for rule in RULES:
			if file.get_extension() not in rule[1] or (only_breaking and not rule[3]):
				continue
			var seek := RegEx.create_from_string(rule[0])
			var lines := FileAccess.get_file_as_string(folder.path_join(file)).split("\n")
			for n in lines.size():
				if lines[n].strip_edges().begins_with("#" if file.get_extension() == "gd" else "//"):
					continue
				if seek.search(lines[n]):
					out.append("%s, Zeile %d: %s" % [file, n + 1, rule[2]])
	return out


## Which of the REACHES appear in some code.
static func reaches(code: String) -> PackedStringArray:
	return PackedStringArray(REACHES.keys().filter(func(what: String) -> bool: return RegEx.create_from_string(REACHES[what]).search(code) != null))


## Packs what the app needs. `translated` makes an RDShaderFile of a compute shader, or a String that
## says why not. Returns what went wrong, "" if nothing did.
static func pack(folder: String, inside: String, to: String, translated: Callable) -> String:
	var p := PCKPacker.new()
	if p.pck_start(to) != OK:
		return "Das Paket lässt sich nicht schreiben: " + to
	var made: Array[String] = []
	var trouble := ""
	for file in DirAccess.get_files_at(folder):
		var from := folder.path_join(file)
		if file.get_extension() in CODE:
			p.add_file(inside.path_join(file), ProjectSettings.globalize_path(from))
		elif file.get_extension() == "glsl":  # the graphics card gets it already translated
			var shader: Variant = translated.call(from)
			if not shader is RDShaderFile:
				trouble = str(shader)
				break
			var name := file.get_basename() + ".res"
			made.append("%s.%s" % [to, name])
			ResourceSaver.save(shader, made[-1])
			p.add_file(inside.path_join(name), ProjectSettings.globalize_path(made[-1]))
	if p.flush() != OK and trouble == "":
		trouble = "Das Paket ließ sich nicht fertig schreiben"
	made.map(DirAccess.remove_absolute)
	return trouble


## What the import of the editor does with a compute shader, for the running app.
static func translate(path: String) -> Variant:
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		return "%s: Compute-Shader brauchen Vulkan oder Metal" % path.get_file()
	var from: Array[String] = []  # which line of which file each one is
	var lines := _unfold(path, from, 0)
	var source := RDShaderSource.new()
	source.source_compute = "\n".join(lines)
	var made := rd.shader_compile_spirv_from_source(source, false)
	if made.compile_error_compute != "":
		var said := RegEx.create_from_string("ERROR: \\d+:(\\d+): (.*)").search(made.compile_error_compute)
		return "%s: %s" % [from[clampi(int(said.get_string(1)) - 1, 0, from.size() - 1)], said.get_string(2)] if said else "%s: %s" % [path.get_file(), made.compile_error_compute.strip_edges()]
	var file := RDShaderFile.new()
	file.set_bytecode(made)
	return file


static func _unfold(path: String, from: Array[String], deep: int) -> PackedStringArray:
	var out: PackedStringArray = []
	var lines := FileAccess.get_file_as_string(path).split("\n")
	for n in lines.size():
		var line := lines[n].strip_edges()
		if line.begins_with("#["):  # #[compute], a word of the editor
			continue
		if line.begins_with("#include") and line.get_slice_count("\"") == 3 and deep < 8:
			var other := line.get_slice("\"", 1)
			out.append_array(_unfold(other if other.begins_with("res://") else path.get_base_dir().path_join(other), from, deep + 1))
			continue
		out.append(lines[n])
		from.append("%s, Zeile %d" % [path.get_file(), n + 1])
	return out

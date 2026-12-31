class_name Measure
extends Node
## What a frame costs with each visual: graphics card, engine and scripts. Started by tests.gd with
## `-- --measure`, see tools/perftest.sh. The scripts are run and timed by hand here instead of by the engine.

const SECONDS := 1.5

var app: Main
var _spent := {}  # name -> microseconds
var _frames := 0
var _timed: Array[Node] = []
var _last := 0
var _levels: Array[float] = []  # of the glow


func _init(of: Main) -> void:
	app = of
	for i in 7:
		_levels.append(app._air.get_glow_level(i))
	print("PERF Leuchtschein ", _levels)


func _ready() -> void:
	process_priority = -1000
	app._auto = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var visuals := app.visuals
	if OS.has_environment("EYES"):  # two of so many pixels, as in the headset
		var pair := XRServer.find_interface("Native mobile")
		pair.initialize()
		var size := OS.get_environment("EYES").split_floats("x")
		pair.set("oversample", size[1] / get_window().size.y)
		XRServer.primary_interface = pair
		get_viewport().use_xr = true
		app.quality.xr = pair
		app.quality.start_over()
	while not visuals.warmed_up() or visuals.index < 0 or visuals.blending():
		await get_tree().process_frame
	if OS.has_environment("EYES"):
		print("PERF je Auge ", XRServer.primary_interface.get_render_target_size())
	if OS.has_environment("SONG"):
		Audio.play_index(0)
	else:
		Audio.source = Audio.Source.SYNTH
	if OS.has_environment("MENU"):
		app.menu.choose(int(OS.get_environment("MENU")))
	else:
		app.ui_open = false
		app.menu.visible = false
	_last = Time.get_ticks_usec()
	get_tree().process_frame.connect(_tick)
	var rid := get_viewport().get_viewport_rid()
	if OS.has_environment("BLEND"):
		await _change_all()
		get_tree().quit()
		return
	print("PERF %-20s %7s %7s %7s %7s %7s %6s  %s" % ["", "bild", "gpu", "sim", "render", "skript", "aufr.", "davon je Skript in Mikrosekunden"])
	var only := OS.get_environment("ONLY").split(",", false)
	var ids: Array[String] = ["leer"]
	ids.append_array(visuals.ids)
	for id in ids:
		if not only.is_empty() and id not in only:
			continue
		visuals.visible = id != "leer"
		if visuals.visible:
			visuals.show_visual(visuals.ids.find(id))
			while visuals._next >= 0 or visuals.ids[visuals.index] != id:
				await get_tree().process_frame
			visuals._mix = 0.999
			while visuals.blending():
				await get_tree().process_frame
		for way: String in ["", OS.get_environment("KR_TRY")]:
			await get_tree().process_frame
			_try(way)
			if id != "leer" and way == "" or OS.has_environment("KR_TRY"):
				await get_tree().create_timer(0.7).timeout
			await _weigh(id + ("" if way == "" else " " + way), rid)
			if OS.has_environment("SHOT_DIR"):
				(await (app as Tests).eye_picture(0)).save_png("%s/%s%s.png" % [OS.get_environment("SHOT_DIR"), id, "-" + way if way != "" else ""])
			if not OS.has_environment("KR_TRY"):
				break
		_try("")
	get_tree().quit()


## From each visual to the next: how long the frame takes in which the new one is built, and the longest after it.
func _change_all() -> void:
	var visuals := app.visuals
	get_tree().process_frame.disconnect(_tick)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	var lost := 0
	var line := OS.get_environment("ONLY").split(",", false)
	for i: int in range(visuals.count() + 1) if line.is_empty() else Array(line).map(func(id: String) -> int: return visuals.ids.find(id)):
		visuals.show_visual(i)
		while visuals.shown() != visuals.index or visuals._next >= 0:
			await get_tree().process_frame
		var times: Array[float] = []
		var last := Time.get_ticks_usec()
		while visuals.blending():
			await get_tree().process_frame
			times.append((Time.get_ticks_usec() - last) / 1000.0)
			last = Time.get_ticks_usec()
		if times.is_empty():
			continue
		var late := func(from: Array[float]) -> int: return from.filter(func(ms: float) -> bool: return ms > 14.0).size()
		var a: int = late.call(times.slice(0, 4))
		var b: int = late.call(times.slice(4))
		lost += a + b
		print("WECHSEL %-20s gebaut in %5.2f ms, zu späte Bilder: %d am Anfang, %d von %d danach, das längste %5.1f ms (Bild %d)" % [visuals.ids[visuals.index],
			visuals.built_ms, a, b, times.size() - 4, times.max(), times.find(times.max())])
		await get_tree().create_timer(1.0).timeout
	print("WECHSEL insgesamt %d zu spät" % lost)


## One thing about the picture that is done differently, to see what it costs.
func _try(way: String) -> void:
	var view := get_viewport()
	var air := app._air
	air.glow_enabled = "glow0" not in way
	air.tonemap_mode = Environment.TONE_MAPPER_LINEAR if "tone0" in way else Environment.TONE_MAPPER_ACES
	if "rim" in way and app.quality.xr:  # percent of the view, 100 without
		app.quality.xr.set("vrs_min_radius", float(way.get_slice("rim", 1)))
	RenderingServer.environment_glow_set_use_bicubic_upscale("glowfast" not in way)
	for i in 7:
		air.set_glow_level(i, _levels[i] if "glowtwo" not in way else [0.0, 0.8, 0.4, 0.0, 0.0, 0.0, 0.0][i])
	if "msaa" in way:
		view.msaa_3d = {"0": Viewport.MSAA_DISABLED, "2": Viewport.MSAA_2X, "4": Viewport.MSAA_4X}[way.get_slice("msaa", 1)[0]]
	else:
		app.quality.start_over()


func _weigh(name: String, rid: RID) -> void:
	_spent.clear()
	_frames = 0
	var gpu := 0.0
	var cpu := 0.0
	var sim := 0.0
	var from := Time.get_ticks_usec()
	while Time.get_ticks_usec() - from < SECONDS * 1e6:
		await get_tree().process_frame
		RenderingServer.viewport_set_measure_render_time(rid, true)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
		sim += app.visuals.sim.gpu_ms if app.visuals.sim else 0.0
	var ms := (Time.get_ticks_usec() - from) / 1000.0 / _frames
	var sum := 0
	var names := _spent.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return _spent[a] > _spent[b])
	var parts := PackedStringArray()
	for n: String in names:
		sum += _spent[n]
		if _spent[n] / _frames >= 3:
			parts.append("%s %d" % [n, _spent[n] / _frames])
	print("PERF %-20s %7.2f %7.2f %7.2f %7.2f %7.2f %6d  %s" % [name, ms, gpu / _frames, sim / _frames, cpu / _frames, sum / 1000.0 / _frames,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), ", ".join(parts)])


## In place of the engine: everything that works every frame, one after the other.
func _tick() -> void:
	var now := Time.get_ticks_usec()
	var delta := (now - _last) * 1e-6
	_last = now
	for n: Node in get_tree().root.find_children("*", "", true, false):
		if n != self and n.is_processing() and n.get_script():
			_timed.append(n)
			n.set_process(false)
	_timed = _timed.filter(is_instance_valid)
	for n in _timed:
		if n.can_process():
			var t := Time.get_ticks_usec()
			n.call("_process", delta)
			var name := (n.get_script() as Script).resource_path.get_file().get_basename()
			name = "main" if n == app else "ui-Teile" if name == "" else name
			_spent[name] = _spent.get(name, 0) + Time.get_ticks_usec() - t
	_frames += 1

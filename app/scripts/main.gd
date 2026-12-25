extends Node3D
## Wires headset, controllers, menu and visuals together.
## Desktop: arrows switch visuals, M toggles the menu, space pauses.

const AUTO_SECONDS := 45.0
const HEIGHT := 1.6
const MENU_SECONDS := 6.0
const CONFIG := "user://klangrausch.cfg"

var origin := XROrigin3D.new()
var camera := XRCamera3D.new()
var hands: Array[XRController3D] = []
var rays: Array[MeshInstance3D] = []
var dots: Array[MeshInstance3D] = []
var visuals := Visuals.new()
var menu := Menu.new()
var radio := Radio.new()
var audius := Audius.new()
var ui_root := Node3D.new()
var ui_open := true
var xr: XRInterface

var _cfg := ConfigFile.new()
var _track_title := ""
var _frozen := false  # tests leave the settings alone
var _auto := true
var _auto_clock := 0.0
var _line: Array[int] = []  # the visuals that take turns, in their order
var _line_at := 0  # where in the order the current one is, or was
var _order: Array[int] = []  # the line as it is travelled: as it lies, or mixed
var playlists := Playlists.new()
var _picks := 0  # how often somebody chose music
var _heard := ""  # what plays, to notice the next track
var _next_track := false  # it has come, and no visual for it yet
var _stick_ready := true
var _quality := 1.0
var _slow := 0.0
var _gpu_ms := 0.0
var _frame_ms := 11.0
var _govern_clock := 0.0
var _last_look := -1.0
var _reach: Array[Dictionary] = []
var _joints: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]  # of bare hands, thumb up, like a held controller
var _robot := 0.0  # seconds it has been moving; for tests
var _robot_from := Vector3.ZERO
var _slow_checks := 0
var _placed := false
var gestures := Gestures.new()
var _hand_log: HandLog
var _glows := HandGlow.new()
var _standing := true  # 6 DOF: the visuals stay in the room
var _steady := 0.0  # seconds since the headset is on and the room is set
var _poke: Array[int] = [0, 0]  # see Panel3D.poke
var _genre := 0  # the one last looked at on Audius
var _menu_idle := 0.0
var _lead := 1
var _was_pressed: Array[bool] = [false, false]
var _hold := 0.0
var _hold_armed := false
var _grip: Array[bool] = [false, false]
var _grip_wait := -1.0  # time since a single squeeze, or -1
var _grip_hand := 0
var _held := -1  # the hand whose grip holds on to the visual
var _held_from := Transform3D()
var _held_last := Transform3D()
var _steered := 0
var _since_grab := 9.0  # seconds since a grip last held something
var _quit_asked := 0
var _mouse := Vector2(-1, -1)  # without a headset it points at the menu
var _mouse_down := false
var _mouse_press := 0  # frames a quick click still lasts
var _wheel := 0  # frames of scrolling left, negative downwards
var _intro: Intro  # while the opening runs
var _intro_held := true  # a button held since before does not skip it


func _ready() -> void:
	if OnWindows.restarted():
		set_process(false)
		get_tree().quit()
		return
	add_child(origin)
	origin.add_child(camera)
	camera.near = 0.05
	camera.far = 250.0
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color.BLACK
	if GpuSim.supported():
		env.environment.glow_enabled = true
		env.environment.glow_intensity = 0.55
		env.environment.glow_bloom = 0.04
		env.environment.glow_hdr_threshold = 0.85
		env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.environment.tonemap_white = 5.0
	add_child(env)
	add_child(visuals)
	if OS.has_environment("KR_THROW"):
		visuals.plopped.connect(func(hand: int) -> void: print("WURF verschmolzen, Hand ", hand))
	visuals.plopped.connect(func(hand: int) -> void: hands[hand].trigger_haptic_pulse("haptic", 0.0, 0.7, 0.08, 0.0))
	add_child(radio)
	add_child(audius)
	_cfg.load(CONFIG)
	Audio.offset = _cfg.get_value("takt", "versatz", 0.0)
	_auto = _cfg.get_value("visuals", "auto", true)
	playlists.read(_cfg, visuals.ids, visuals.names)
	_line = playlists.line(visuals.ids)
	_mix()
	_genre = clampi(Audius.SHELVES.map(func(s: Array) -> String: return s[0]).find(_cfg.get_value("musik", "genre", "")), 0, Audius.SHELVES.size() - 1)
	audius.changed.connect(_note_genre)
	gestures.read(_cfg)
	_glows.knows = _cfg.get_value("gesten", "gekonnt", false) == true
	add_child(_glows)
	_standing = _cfg.get_value("raum", "stehen", true) == true
	menu.standing = _standing
	menu.gestures = gestures
	visuals.level = _cfg.get_value("grafik", "staerke", 1)
	visuals.traced = _cfg.get_value("grafik", "raytracing", false)
	if OS.has_environment("KR_RAYS"):
		visuals.traced = OS.get_environment("KR_RAYS") == "1"
	if OS.has_environment("KR_LEVEL"):
		visuals.level = int(OS.get_environment("KR_LEVEL"))
	menu.level = visuals.level
	menu.traced = visuals.traced
	origin.add_child(ui_root)
	ui_root.add_child(menu)
	_make_hands()
	_wire_menu()
	Audio.track_changed.connect(func(t: String) -> void: _track_title = t)

	xr = XRServer.find_interface("OpenXR")
	if xr and xr.is_initialized():
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		if OS.get_name() == "Android":
			xr.session_begun.connect(func() -> void: xr.set("display_refresh_rate", 72.0))
		else:
			get_viewport().msaa_3d = Viewport.MSAA_4X
		xr.pose_recentered.connect(func() -> void:
			_steady = 0.0
			_place_ui())
		if OS.has_environment("KR_STATS"):
			_hand_log = HandLog.new()
		for event: String in ["session_stopping", "session_loss_pending", "instance_exiting"]:
			if xr.has_signal(event):
				xr.connect(event, _log_event.bind("SteamVR meldet " + event))
	else:
		xr = null
		camera.position.y = HEIGHT
		_place_ui()
	if OS.get_name() == "Android":
		get_tree().on_request_permissions_result.connect(
			func(_p: String, _g: bool) -> void: Audio.scan())
		OS.request_permission("android.permission.READ_MEDIA_AUDIO")
	Audio.scan()
	var shots := OS.get_cmdline_user_args()
	var opening := Intro.wanted() and shots.is_empty()
	if shots.is_empty() and Audius.available():
		_ask_music()  # so that the list is there when the opening ends
	if shots.is_empty():
		OnWindows.register()
		if not xr and OS.get_name() != "Android":
			_miss_headset()
	if not opening and not "--test-intro" in shots and not "--test-opening" in shots and not "--test-stereo" in shots:
		_first_visual()
	if "--test-hands" in shots:
		_test_hands.call_deferred()
	if "--test-quit" in shots:
		_test_quit.call_deferred()
	elif "--test-stereo" in shots:
		_test_stereo.call_deferred()
	elif "--test-blend" in shots:
		_test_blend.call_deferred()
	elif "--test-radio" in shots:
		_test_radio.call_deferred()
	elif "--test-mouse" in shots:
		_test_mouse.call_deferred()
	elif "--test-modules" in shots:
		_test_modules.call_deferred()
	elif "--test-audius" in shots:
		_test_audius.call_deferred()
	elif "--test-pointer" in shots:
		_test_pointer.call_deferred()
	elif "--test-clicks" in shots or "--test-lists" in shots or "--test-shelf" in shots:
		_test_clicks.call_deferred()
	elif "--test-ui" in shots:
		_test_ui.call_deferred()
	elif "--test-long" in shots:
		_test_long.call_deferred()
	elif "--test-menu" in shots:
		_test_menu.call_deferred()
	elif "--flash" in shots:
		_film_flashes.call_deferred()
	elif "--shots" in shots:
		_shoot.call_deferred()
	elif "--test-intro" in shots:
		_test_intro.call_deferred()
	elif "--test-opening" in shots:
		_test_opening.call_deferred()
	elif opening:
		Audio.opening_over.connect(_first_music, CONNECT_ONE_SHOT)
		_open()
	elif shots.is_empty():
		_first_music()
	else:
		Audio.play_index(0)


## In the window, for somebody who starts the app before the headset is connected.
func _miss_headset() -> void:
	var layer := CanvasLayer.new()
	var text := Label.new()
	text.text = "Keine Brille verbunden. Fenster schließen, Brille mit SteamVR verbinden, dann neu starten."
	text.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 24)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_font_size_override("font_size", 22)
	text.add_theme_color_override("font_outline_color", Color.BLACK)
	text.add_theme_constant_override("outline_size", 8)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(text)
	add_child(layer)
	get_tree().create_timer(20.0).timeout.connect(layer.queue_free)


func _first_visual() -> void:
	visuals.show_visual(maxi(visuals.ids.find("supernova"), 0))


## What the playlist wants to hear. Without a wish, or without a track, it is the genre chosen last.
func _ask_music() -> void:
	var p := playlists.now
	audius.clear_view()  # filters are for looking, not for this
	if p.music == Playlists.TRACKS and not p.tracks.is_empty():
		audius.browse_kept(p.tracks)
	else:
		var genre := Playlists.genre(p.music)
		audius.browse(genre if genre >= 0 else _genre)


## Plays what _ask_music asked for, once it is here. False if nothing came, true too if somebody
## was quicker and chose or looked for something else.
func _play_asked() -> bool:
	var p := playlists.now
	var picks := _picks
	var shelf := audius.shelf
	var until := Time.get_ticks_msec() + 8000
	while audius.note == "Lädt …" and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	if _picks != picks or audius.shelf != shelf or not is_same(p, playlists.now):
		return true
	if audius.list.is_empty():
		return false
	var mixed: bool = p.shuffle or shelf != Audius.KEPT
	radio.leave()
	audius.play(randi() % audius.list.size() if mixed else 0, mixed)
	_heard = audius.current.id  # this one belongs to the visual that is on
	return true


## Without the net or ffmpeg the built-in track.
func _first_music() -> void:
	if radio.current >= 0 or not audius.current.is_empty() or Audio.current >= 0:
		return  # somebody was quicker
	if not Audius.available() or not await _play_asked():
		Audio.play_index(0)


func _note_genre() -> void:
	if audius.shelf >= 0 and audius.shelf != _genre:
		_genre = audius.shelf
		_keep("musik", "genre", Audius.SHELVES[_genre][0])


## The opening, once everything is loaded and the headset is on somebody's head. SteamVR
## covers the first seconds with its own loading picture, so it has to be in front for a while.
func _open() -> void:
	ui_open = false
	menu.appear(false)
	menu.visible = false
	_intro = Intro.new(visuals.rich)
	_intro.visible = false
	_intro.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_intro)
	var patience := Time.get_ticks_msec() + 20000
	var since := Time.get_ticks_msec()
	while not visuals.warmed_up() or (xr and Time.get_ticks_msec() - since < 4000):
		if xr and not (_placed and _watched()) and (Time.get_ticks_msec() < patience or _taken_off()):
			since = Time.get_ticks_msec()
		await get_tree().process_frame
	_log_event("Intro beginnt")
	_intro.handover.connect(_first_visual)
	_intro.over.connect(func() -> void:
		_log_event("Intro zu Ende")
		_intro.queue_free()
		_intro = null
		_auto_clock = 0.0
		if not ui_open:
			_toggle_menu())
	_intro.global_transform = Transform3D(_intro_facing(), camera.global_position)
	_intro.visible = true
	_intro.process_mode = Node.PROCESS_MODE_INHERIT
	_intro.begin(true)


func _watched() -> bool:
	return xr.get_session_state() == OpenXRInterface.SESSION_STATE_FOCUSED and not _taken_off()


func _taken_off() -> bool:
	return xr.is_user_presence_supported() and not xr.is_user_present()


## Where the listener looks, also when lying down, but never tilted to the side.
func _intro_facing() -> Basis:
	var ahead := -camera.global_basis.z
	return Basis.looking_at(ahead, camera.global_basis.y if absf(ahead.y) > 0.95 else Vector3.UP)


## Until the name begins to rise it follows the head slowly; then it stays where it is.
func _during_intro(delta: float) -> void:
	var down := false
	for i in 2:
		var c := hands[i]
		if gestures.bare[i]:
			down = down or gestures.on("trigger", i)  # a fist or a clap may be mere fidgeting
		elif c.get_is_active():
			for b: String in ["trigger_click", "grip_click", "ax_button", "by_button", "primary_click"]:
				down = down or c.is_button_pressed(b)
	if down and not _intro_held and _intro.visible:
		_log_event("Intro übersprungen")
		_intro.skip()
	_intro_held = down
	_intro.global_position = _intro.global_position.lerp(camera.global_position, 1.0 - exp(-delta * 1.5))
	if _intro.t < 9.0:
		var q := _intro.global_basis.get_rotation_quaternion().slerp(_intro_facing().get_rotation_quaternion(), 1.0 - exp(-delta * 1.2))
		_intro.global_basis = Basis(q)


func _make_hands() -> void:
	for side: String in ["left_hand", "right_hand"]:
		var c := XRController3D.new()
		c.tracker = side
		c.pose = "aim"
		c.button_pressed.connect(_on_button.bind(hands.size()))
		origin.add_child(c)
		hands.append(c)
		var ray := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.003, 0.003, 1.0)
		ray.mesh = box
		ray.material_override = _beam()
		(ray.material_override as ShaderMaterial).set_shader_parameter("color", Look.now.lit2)
		c.add_child(ray)
		rays.append(ray)
		var dot := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.009
		s.height = 0.018
		dot.mesh = s
		dot.material_override = _overlay(Look.now.lit)
		add_child(dot)
		dots.append(dot)


## Bright at the hand and gone halfway, so the beam never lies across what it points at.
func _beam() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, shadows_disabled, fog_disabled;
uniform vec3 color : source_color = vec3(1.0);
varying float z;
void vertex() { z = VERTEX.z + 0.5; }
void fragment() { ALBEDO = color * 0.7 * smoothstep(0.25, 1.0, z); }"""
	m.render_priority = 110
	return m


func _overlay(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.no_depth_test = true
	m.render_priority = 110
	return m


func _wire_menu() -> void:
	menu.audius = audius
	menu.names = visuals.names
	menu.ids = visuals.ids
	menu.modules = visuals.modules
	visuals.modules.changed.connect(menu.refresh)
	visuals.modules.failed.connect(func(why: String) -> void: menu.trouble = why)
	menu.module_viewed.connect(_view)
	menu.picked.connect(_pick)
	menu.skipped.connect(_skip)
	menu.play_pressed.connect(_toggle_play)
	menu.hide_pressed.connect(_toggle_menu)
	menu.quit_pressed.connect(_ask_quit)
	menu.visual_picked.connect(_show_now)
	menu.line_laid.connect(_lay_line)
	menu.playlists = playlists
	menu.list_started.connect(_start_list)
	menu.list_set.connect(_set_list)
	menu.track_kept.connect(_keep_track)
	menu.list_added.connect(func() -> void:
		playlists.add(visuals.ids)
		_take_list())
	menu.list_removed.connect(func() -> void:
		playlists.remove()
		_take_list())
	menu.auto_set.connect(func(on: bool) -> void:
		_auto = on
		_auto_clock = 0.0
		_keep("visuals", "auto", on))
	# The headset's sound arrives later or earlier than its picture, and only the listener can tell.
	menu.level_set.connect(func(i: int) -> void:
		visuals.level = i
		menu.level = i
		_keep("grafik", "staerke", i))
	menu.traced_set.connect(func(on: bool) -> void:
		visuals.traced = on
		menu.traced = on
		_keep("grafik", "raytracing", on))
	menu.standing_set.connect(func(on: bool) -> void:
		_standing = on
		menu.standing = on
		_steady = 0.0
		_keep("raum", "stehen", on))
	menu.gesture_changed.connect(func(action: String) -> void:
		gestures.change(action)
		_keep("gesten", action, gestures.uses[action]))
	menu.offset_moved.connect(func(by: float) -> void:
		Audio.offset = clampf(snappedf(Audio.offset + by, 0.01), -0.3, 0.3)
		_keep("takt", "versatz", Audio.offset))
	menu.touched.connect(func() -> void:
		if xr:
			hands[_lead].trigger_haptic_pulse("haptic", 0.0, 0.25, 0.012, 0.0))


func _keep(section: String, key: String, value: Variant) -> void:
	_cfg.set_value(section, key, value)
	if not _frozen:
		_cfg.save(CONFIG)


func _lay_line(line: Array[int]) -> void:
	_line = line
	playlists.lay(line, visuals.ids)
	_mix()
	_keep_lists()


func _keep_lists() -> void:
	playlists.write(_cfg)
	if not _frozen:
		_cfg.save(CONFIG)


## The order for the next round. The one that is on comes first, so that nothing is seen twice in a row.
func _mix() -> void:
	_order = _line.duplicate()
	if playlists.now.shuffle:
		_order.shuffle()
		if visuals.shown() in _order:
			_order.erase(visuals.shown())
			_order.push_front(visuals.shown())


## The playlist is another one, but nothing on stage changes yet.
func _take_list() -> void:
	_line = playlists.line(visuals.ids)
	_mix()
	_keep_lists()
	_inform()


## Another playlist, or the same from the start: its first visual, and its music if it has any.
func _start_list(i: int) -> void:
	playlists.at = i
	_take_list()
	if playlists.now.shuffle:
		_order.shuffle()
	for goal in _order:
		if not Modules.expired(visuals.modules.info(visuals.ids[goal])):
			_show_now(goal)
			break
	_start_music()


func _start_music() -> void:
	var p := playlists.now
	if p.music != Playlists.FREE and not (p.music == Playlists.TRACKS and p.tracks.is_empty()) and Audius.available():
		_picks += 1  # whoever still waits for an earlier list gives up
		_ask_music()
		await _play_asked()


## One property of the playlist, from its page in the menu.
func _set_list(key: String, value: Variant) -> void:
	var same: bool = playlists.now[key] == value
	playlists.now[key] = value
	_keep_lists()
	if key == "shuffle":
		_mix()
	elif key == "music" and not same:
		_start_music()


## A track taken out stays in sight until the next look, so that it can be put back.
func _keep_track(id: String) -> void:
	playlists.toggle(id)
	_keep_lists()


func _show_now(i: int) -> void:
	_auto_clock = 0.0
	_next_track = false
	if i not in _order and visuals.shown() in _order:
		_line_at += 1  # a detour: afterwards it goes on with the next station
	visuals.show_visual(i)


## Shows a module from the catalog, and fetches it first if need be. A new one also joins the
## end of a line that grows, as it would at the next start.
func _view(m: Dictionary) -> void:
	if menu.fetching != "" or m.is_empty() or Modules.expired(m):
		return
	menu.trouble = ""
	if not visuals.modules.has(m):
		menu.fetching = m.id
		while not visuals.warmed_up():
			await get_tree().process_frame
		var fresh: bool = m.id not in visuals.ids
		if await visuals.modules.install(m):
			visuals.take_in(m.id)
			if fresh:
				_lay_line(playlists.line(visuals.ids))
				_inform()
				menu.refresh()
			await visuals.ready_up(m.id)
		menu.fetching = ""
	if visuals.modules.has(m):
		_show_now(visuals.ids.find(m.id))
		menu.fold_up()


## On to the next visual of the line, or back. Modules that ran out are left out.
func _travel(by: int) -> void:
	var at := _order.find(visuals.shown())
	if at < 0:
		at = _line_at - (1 if by > 0 else 0)
	if playlists.now.shuffle and at + by >= _order.size():
		_mix()  # another round, in another order
		at = _order.find(visuals.shown())
	var goal := _order[posmod(at + by, _order.size())]
	for more in _order.size():
		if not Modules.expired(visuals.modules.info(visuals.ids[goal])):
			break
		goal = _order[posmod(at + by * (more + 2), _order.size())]
	_auto_clock = 0.0
	_next_track = false
	if goal != visuals.shown():
		visuals.show_visual(goal)


## Whether it is time for the next visual. A story is told to its end, and only once.
func _time_is_up() -> bool:
	var ended: Variant = visuals.ended()
	if ended != null:
		return ended
	if playlists.now.by_track and _heard != "":  # a station without titles goes by the clock
		return _next_track
	return _auto_clock > AUTO_SECONDS


## Notices when another track begins.
func _listen_for_next() -> void:
	var what := ""
	if not audius.current.is_empty():
		what = audius.current.id
	elif radio.current >= 0:
		what = "%d %s" % [radio.current, radio.song] if radio.song != "" and radio.playing() else ""
	elif Audio.current >= 0:
		what = Audio.tracks[Audio.current]
	if what != _heard:
		_next_track = _heard != "" and what != ""
		_heard = what


## Tells the menu what it should show.
func _inform() -> void:
	menu.shown = visuals.shown()
	menu.line = _line
	_line_at = _order.find(menu.shown) if menu.shown in _order else _line_at
	menu.auto = _auto
	menu.radio = radio.current
	menu.track = Audio.current
	if not audius.current.is_empty():
		menu.playing = Audio.net.sounding()
		menu.over = audius.current.artist
		menu.title = audius.title()
	elif radio.current >= 0:
		menu.playing = radio.playing()
		menu.over = (Radio.STATIONS[radio.current][0] as String).get_slice(" · ", 0) + ("" if menu.playing else "  ·  Pause")
		menu.title = radio.song if radio.song != "" else "Livestream"
	else:
		menu.playing = Audio.sounding()
		menu.over = ""
		menu.title = _track_title if _track_title != "" else "Nichts ausgewählt"


func _pick(what: Dictionary) -> void:
	_picks += 1
	if what.has("audius"):
		radio.leave()
		audius.play(what.audius)
	elif what.has("radio"):
		audius.leave()
		radio.play(what.radio)
	elif what.has("track"):
		audius.leave()
		radio.leave()
		Audio.play_index(what.track)


func _skip(by: int) -> void:
	if not audius.current.is_empty():
		audius.step(by)
	elif radio.current >= 0:
		radio.play(radio.current + by)
	else:
		Audio.next(by)


func _toggle_play() -> void:
	if not audius.current.is_empty():
		audius.toggle()
	elif radio.current >= 0:
		if radio.playing():
			radio.stop()
		else:
			radio.play(radio.current)
	else:
		Audio.toggle()


func _toggle_menu() -> void:
	# Open, but somewhere behind one's back: bring it here instead of closing it.
	ui_open = not ui_open or not _menu_in_view()
	_menu_idle = 0.0
	_hold_armed = false
	menu.appear(ui_open)
	if ui_open:
		_place_ui()


func _menu_in_view() -> bool:
	return (-camera.global_basis.z).angle_to(menu.dock.global_position - camera.global_position) < deg_to_rad(45.0)


## Puts the menu where one looks, the dock at the lower edge of the view. This holds in any
## position, on the back or on the side too: what counts is the head, not the room. Only
## the slight tilt of a head held upright is evened out.
func _place_ui() -> void:
	var head := camera.global_basis.orthonormalized()
	var fwd := -head.z
	var up := head.y
	if absf(fwd.y) < 0.7:
		var level := (Vector3.UP - fwd * fwd.y).normalized()
		if level.angle_to(up) < deg_to_rad(25.0):
			up = level
	var room := Basis.looking_at(fwd, up)
	var facing := room * Basis(Vector3.RIGHT, deg_to_rad(-6.0))
	# For bare hands within reach, so that a finger can press; it looks as large as before.
	var far := 0.6 if gestures.bare[0] or gestures.bare[1] else 1.7
	ui_root.global_transform = Transform3D(facing.scaled(Vector3.ONE * far / 1.7), camera.global_position - facing.z * far)


## SteamVR also presses buttons for bare hands, the B key for the little finger. Here the
## gestures decide.
func _on_button(action: String, hand := 0) -> void:
	if gestures.bare[hand]:
		return
	if _intro:
		return  # there every button skips, see _during_intro
	match action:
		"by_button", "menu_button":
			_log_event("Menü umgeschaltet durch " + action)
			_toggle_menu()
		"ax_button": _toggle_play()


## The first press only arms the button; a double click does not count as two.
func _ask_quit() -> void:
	var now := Time.get_ticks_msec()
	var age := now - _quit_asked
	if _quit_asked > 0 and age < 5000:
		if age > 600:
			_quit("Knopf im Menü")
		return
	_quit_asked = now
	menu.quit_asked = true
	await get_tree().create_timer(5.0).timeout
	_quit_asked = 0
	menu.quit_asked = false


func _quit(why: String) -> void:
	_log_event("BEENDET durch: " + why)
	get_tree().quit()


func _log_event(text: String) -> void:
	print("%s %s" % [Time.get_time_string_from_system(), text])


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_log_event("Fenster soll schließen")
	elif what == NOTIFICATION_EXIT_TREE:
		_log_event("Programmende")


## Presses the quit button like a user would: once, twice too fast, then deliberately.
func _test_quit() -> void:
	menu.quit_pressed.emit()
	menu.quit_pressed.emit()
	await get_tree().create_timer(0.3).timeout
	print("QUITTEST nach Doppelklick: läuft, nachgefragt=", menu.quit_asked)
	await get_tree().create_timer(5.2).timeout
	print("QUITTEST nach 5 s: nachgefragt=", menu.quit_asked)
	menu.quit_pressed.emit()
	await get_tree().create_timer(1.0).timeout
	menu.quit_pressed.emit()
	await get_tree().create_timer(1.0).timeout
	print("QUITTEST FEHLER: läuft noch")
	get_tree().quit(1)


## SteamVR's compositor dies with an app that is killed mid-frame, so the launcher
## turns signals into this file and lets the session close properly.
func _check_quit() -> void:
	if Engine.get_process_frames() % 30 == 0 and OS.has_environment("KR_QUIT_FILE") \
			and FileAccess.file_exists(OS.get_environment("KR_QUIT_FILE")):
		_quit("Startskript (Signal oder Neustart)")


func _process(delta: float) -> void:
	_check_quit()
	if xr:
		_sense(delta)
	_glows.follow(gestures, ui_open, _intro != null, camera.global_transform, delta)
	if xr and camera.position.length() > 0.2 and not _placed:
		_placed = true
		_place_ui()
	if xr and _placed and camera.global_position.is_finite():
		if _taken_off() or (_steady == 0.0 and not _watched()):
			_steady = 0.0  # whoever puts it on next may stand somewhere else
		else:
			_steady += delta
		visuals.global_position = camera.global_position if visuals.position == Vector3.ZERO \
			else _centre(visuals.global_position, camera.global_position, visuals.roam() if _standing and _steady > 1.5 else 0.0, delta)
	elif not xr:
		visuals.position.y = HEIGHT
	if _intro:
		_during_intro(delta)
		_reach_in(delta)
		_govern(delta)
		return
	if gestures.fired("menu"):
		_log_event("Menü umgeschaltet durch Handgeste")
		if not _glows.knows:
			_glows.knows = true
			_keep("gesten", "gekonnt", true)
		_toggle_menu()
	if gestures.fired("next") and not ui_open and _held < 0:
		_log_event("Weiter durch Handgeste")
		_travel(1)
	_pointers()
	_auto_hide(delta)
	_sticks(delta)
	_grips(delta)
	_reach_in(delta)
	_govern(delta)
	_auto_clock += delta
	_listen_for_next()
	if _auto and _time_is_up() and Audio.beat > 0.9:
		_travel(1)
	_inform()


## Where the visuals have their middle. They never follow the turning of the head. Standing
## (6 DOF) they stay in the room, and one walks about in them; only who walks
## farther than `leash` pulls them along. Seated (3 DOF, no leash) they come with the head.
## Some visuals allow only half a metre, see Visual.roam.
static func _centre(at: Vector3, head: Vector3, leash: float, delta: float) -> Vector3:
	if leash <= 0.0:
		return at.lerp(head, 1.0 - exp(-delta * 8.0))
	var off := head - at
	return at + off.limit_length(maxf(off.length() - leash, 0.0)) * (1.0 - exp(-delta * 2.0))


## Feeds the gestures with what the cameras see.
func _sense(delta: float) -> void:
	var seen: Array[Dictionary] = [{}, {}]
	var sources: Array[String] = ["", ""]
	for i in 2:
		var t := XRServer.get_tracker(["/user/hand_tracker/left", "/user/hand_tracker/right"][i]) as XRHandTracker
		if t and t.has_tracking_data:
			var at := func(joint: int) -> Vector3: return origin.global_transform * t.get_hand_joint_transform(joint).origin
			seen[i] = {"wrist": at.call(XRHandTracker.HAND_JOINT_WRIST), "palm": at.call(XRHandTracker.HAND_JOINT_PALM),
				"thumb": at.call(XRHandTracker.HAND_JOINT_THUMB_TIP),
				"tips": [XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP, XRHandTracker.HAND_JOINT_MIDDLE_FINGER_TIP,
					XRHandTracker.HAND_JOINT_RING_FINGER_TIP, XRHandTracker.HAND_JOINT_PINKY_FINGER_TIP].map(at),
				"knuckles": [XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL, XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL,
					XRHandTracker.HAND_JOINT_RING_FINGER_PHALANX_PROXIMAL, XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL].map(at)}
		# SteamVR invents joints for a hand on a controller too. Where the source is not told,
		# the profile tells: bare hands come as a generic controller.
		var c := XRServer.get_tracker(["left_hand", "right_hand"][i]) as XRPositionalTracker
		var profile := c.profile if c else ""
		var source: int = t.hand_tracking_source if t else 0
		if not seen[i].is_empty():
			seen[i].pinch = hands[i].is_button_pressed("trigger_click")
		var free := source == XRHandTracker.HAND_TRACKING_SOURCE_UNOBSTRUCTED \
			or (source == XRHandTracker.HAND_TRACKING_SOURCE_UNKNOWN and ("generic" in profile or "hand_interaction" in profile))
		gestures.feed(i, seen[i] if free else {}, camera.global_position, delta)
		if free and not seen[i].is_empty():
			var ahead: Vector3 = seen[i].palm - seen[i].wrist
			var thumb: Vector3 = seen[i].knuckles[0] - seen[i].knuckles[3]
			if ahead.cross(thumb).length() > 0.0001:
				_joints[i] = Basis.looking_at(ahead, thumb)
		sources[i] = "%d %s" % [source, profile.get_file()]
	gestures.settle(delta)
	if _hand_log:
		_hand_log.note(gestures, seen, sources, delta)


func _trigger(i: int) -> bool:
	return gestures.on("trigger", i) if gestures.bare[i] else hands[i].is_button_pressed("trigger_click")


func _grip_pull(i: int) -> float:
	return float(gestures.on("grab", i)) if gestures.bare[i] else (1.0 if hands[i].is_button_pressed("grip_click") else hands[i].get_float("grip"))


func _pointers() -> void:
	var states: Array[Dictionary] = []
	for i in 2:
		var c := hands[i]
		states.append({"active": xr != null and ui_open and c.get_is_active(),
			"from": c.global_position, "dir": -c.global_basis.z.normalized(),
			"pressed": _trigger(i), "touch": false})
		var was := _poke[i]
		_poke[i] = 0
		if not states[i].active or not gestures.bare[i]:
			continue
		for target: Panel3D in menu.targets():
			var near := target.poke(gestures.tips[i], was)
			if near > 0:
				_poke[i] = near
				var out := target.global_basis.z.normalized()
				states[i] = {"active": true, "from": gestures.tips[i] + out * 0.1, "dir": -out, "pressed": near == 2, "touch": true}
				if _poke[1 - i] < 2:
					_lead = i
				break
	if xr == null and ui_open and _mouse.x >= 0.0:
		states[1] = {"active": true, "from": camera.project_ray_origin(_mouse), "dir": camera.project_ray_normal(_mouse),
			"pressed": _mouse_down or _mouse_press > 0, "touch": false}
		_mouse_press = maxi(_mouse_press - 1, 0)
		if _wheel != 0:
			menu.leaf.wheel(-24.0 * signi(_wheel))
			_wheel -= signi(_wheel)
	_point_with(states)


func _input(e: InputEvent) -> void:
	if xr:
		return
	if e is InputEventMouse:
		_mouse = e.position
	if e is InputEventMouseButton:
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				_mouse_down = e.pressed
				if e.pressed:
					_mouse_press = 3
			MOUSE_BUTTON_WHEEL_UP: _wheel = 5
			MOUSE_BUTTON_WHEEL_DOWN: _wheel = -5
	elif e is InputEventPanGesture and e.delta.y != 0.0:
		_wheel = -5 * int(signf(e.delta.y))


## Only one hand operates the panels: the one that pulled its trigger last. With two,
## the idle hand would release the other's click in every single frame.
func _point_with(states: Array[Dictionary]) -> void:
	for i in 2:
		var other: Dictionary = states[1 - i]
		if states[i].active and ((states[i].pressed and not _was_pressed[i]
				and not (_was_pressed[1 - i] and other.pressed)) or not other.active):
			_lead = i
	for i in 2:
		_was_pressed[i] = states[i].active and states[i].pressed
		var h := states[i]
		rays[i].visible = h.active and i == _lead and not h.get("touch", false) and (xr != null or _mouse.x < 0.0)
		dots[i].visible = false
		if not h.active or i != _lead:
			continue
		var hit := -1.0
		for target: Node3D in menu.targets():
			if hit > 0.0:
				target.leave()
				continue
			hit = target.point(h.from, h.dir, h.pressed)
		_draw_ray(i, h, hit)


func _draw_ray(i: int, h: Dictionary, hit: float) -> void:
	var length := hit if hit > 0.0 else 1.2
	rays[i].position.z = -length * 0.5
	rays[i].scale.z = length
	if hit > 0.0:
		dots[i].visible = true
		dots[i].global_position = (h.from as Vector3) + (h.dir as Vector3) * hit


## Pictures from the middle of a blend, and the longest frame on the way there.
func _test_blend() -> void:
	_auto = false
	Audio.source = Audio.Source.SYNTH
	ui_open = false
	menu.visible = false
	while visuals.index < 0 or not visuals.warmed_up():
		await get_tree().process_frame
	print("BLENDTEST bereit nach %.1f s" % (Time.get_ticks_msec() / 1000.0))
	var n := 0
	for pair: Array in [[10, 11], [11, 4], [4, 6], [6, 5], [5, 1], [1, 3], [3, 0], [0, 7], [7, 12]]:
		visuals.show_visual(pair[0])
		await get_tree().create_timer(3.6).timeout
		visuals.show_visual(pair[1])
		while visuals._mix >= 1.0 or visuals._mix < 0.5:
			await get_tree().process_frame
		var worst := visuals.worst_ms
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/blend%d.png" % [OS.get_environment("SHOT_DIR"), n])
		print("BLENDTEST %s + %s, laengstes Bild bis zur Mitte %.1f ms" % [visuals.names[pair[0]], visuals.names[pair[1]], worst])
		n += 1
		while visuals.blending():
			await get_tree().process_frame
	get_tree().quit()


## Plays real stations: sound, song title, pause, a broken connection, and leaving.
func _test_radio() -> void:
	_auto = false
	_frozen = true
	var net := Audio.net
	var expect := func(what: String, good: bool) -> void:
		print("RADIOTEST %s: %s" % ["ok" if good else "FEHLER", what])
	var pause := func(seconds: float) -> void: await get_tree().create_timer(seconds).timeout
	var sounds := func() -> float:  # seconds until something is heard
		var t := Time.get_ticks_msec()
		while (net.position() <= 0.0 or Audio.bass + Audio.mid < 0.02) and Time.get_ticks_msec() - t < 15000:
			await get_tree().process_frame
		return (Time.get_ticks_msec() - t) / 1000.0
	var stations: Array = range(Radio.STATIONS.size())
	if OS.has_environment("ONLY"):
		stations = Array(OS.get_environment("ONLY").split(",")).map(func(s: String) -> int: return int(s))
	for i: int in stations:
		_pick({"radio": i})
		var first: float = await sounds.call()
		var skips: int = net._out.get_skips()
		await pause.call(4.0)
		_inform()
		expect.call("%s: Ton nach %.1f s, Lücken %d, energy=%.2f" % [radio.title(), first, net._out.get_skips() - skips, Audio.energy],
			first < 12.0 and menu.playing and menu.over != "" and net._out.get_skips() == skips)
	_toggle_play()
	await pause.call(0.5)
	_inform()
	var silent: bool = not net.is_open() and not menu.playing and radio.current == stations[-1]
	_toggle_play()
	await sounds.call()
	expect.call("Pause trennt, Play verbindet wieder", silent and net.sounding() and radio.playing())
	OS.execute("kill", ["-9", str(net._pipe.pid)])
	var t0 := Time.get_ticks_msec()
	while net._tries == 0 and Time.get_ticks_msec() - t0 < 6000:
		await get_tree().process_frame
	await sounds.call()
	await pause.call(1.0)
	expect.call("Verbindung gekappt: läuft nach %.1f s wieder" % ((Time.get_ticks_msec() - t0) / 1000.0), net.sounding() and Audio.bass + Audio.mid > 0.02)
	_pick({"track": 0})
	await pause.call(0.5)
	_inform()
	expect.call("Eingebautes Stück gewählt, Sender zu: %s" % menu.title, not net.is_open() and radio.current < 0 and Audio.player.playing)
	get_tree().quit()


## Fetches modules from a local server, good and bad ones; see tools/moduletest.sh.
func _test_modules() -> void:
	_auto = false
	_frozen = true
	ui_open = false
	menu.visible = false
	Audio.source = Audio.Source.SYNTH
	var shelf := visuals.modules
	var expect := func(what: String, good: bool) -> void:
		print("MODULTEST %s: %s" % ["ok" if good else "FEHLER", what])
	var mine := Visual.new()
	mine.link("right.grip").to("pull")
	mine.link("trigger").to("roam")
	expect.call("Belegt sind nur der rechte Griff und beide Trigger", mine.claims("grip", 1) and not mine.claims("grip", 0) and mine.claims("trigger", 0) and mine.claims("trigger", 1))
	mine.free()
	expect.call("Module für Schnittstelle 1 bis %d laufen, spätere nicht" % Modules.API, [1, Modules.API, Modules.API + 1].map(func(api: int) -> bool:
		var m := shelf.info("tunnel").duplicate()
		m.api = float(api)
		return Modules.fits(m)) == [true, true, false])
	var said: Array[String] = []
	shelf.failed.connect(func(why: String) -> void: said.append(why))
	var look := func() -> Array:  # which version is seen, and the longest frame on the way
		visuals.show_visual(0)
		while visuals.shown() != 0 or visuals.blending() or visuals.index != 0:
			await get_tree().process_frame
		await get_tree().create_timer(1.0).timeout
		visuals.show_visual(6)
		var worst := 0.0
		var last := Time.get_ticks_usec()
		while visuals.index != 6 or visuals.blending():
			await get_tree().process_frame
			worst = maxf(worst, (Time.get_ticks_usec() - last) / 1000.0)
			last = Time.get_ticks_usec()
		var from := (visuals._now.get_script() as Script).resource_path
		return [from, worst]
	var own := FileAccess.get_md5("res://shaders/common.gdshaderinc")
	while not visuals.warmed_up() or visuals.index < 0:
		await get_tree().process_frame
	if shelf.info("kaleidoskop").version.begins_with("9."):  # second start: what was fetched is still here
		var there: Array = await look.call()
		expect.call("Nach dem Neustart noch da: %s, längstes Bild %.0f ms" % there, "9.1.0" in there[0])
		get_tree().quit()
		return
	var seen: Array = await look.call()
	expect.call("Mitgeliefert: %s, längstes Bild %.0f ms" % seen, seen[0].begins_with("res://modules/kaleidoskop/main."))
	await shelf.browse()
	var versions := shelf.catalog.map(func(m: Dictionary) -> String: return m.version)
	expect.call("Katalog: %s (falsche Schnittstelle und falsches Godot fehlen)" % [versions], versions.size() == 5 and "9.4.0" not in versions and "9.5.0" not in versions)
	# The same server under a name that counts as far away: now only the signature opens it.
	var near := shelf.shop
	shelf.shop = near.replace("127.0.0.1", "localhost")
	var probe_key := FileAccess.get_file_as_string(OS.get_environment("KR_PROBE_KEY"))
	shelf.catalog.clear()
	await shelf.browse()
	expect.call("Fremder Schlüssel: %s" % [said], shelf.catalog.is_empty() and said.size() == 1 and "Unterschrift" in said[0])
	shelf.keys = [probe_key]
	await shelf.browse()
	expect.call("Richtiger Schlüssel: %d Module" % shelf.catalog.size(), shelf.catalog.size() == 5 and said.size() == 1)
	var file: PackedByteArray = await shelf._ask("catalog.signed")
	var forged := file.duplicate()
	forged[-40] ^= 1
	var plain: PackedByteArray = await shelf._ask("catalog.json")
	var nothing := func(data: PackedByteArray) -> bool: return Modules.unsealed(data, [probe_key] as Array[String]).is_empty()
	expect.call("Ein Bit verändert, abgeschnitten, ohne Unterschrift, leer: alles abgelehnt", Modules.unsealed(file, shelf.keys) == plain
		and nothing.call(forged) and nothing.call(file.slice(0, -1)) and nothing.call(plain) and nothing.call("\n".to_utf8_buffer() + plain) and nothing.call(PackedByteArray()))
	expect.call("Der Schlüssel der App ist lesbar", CryptoKey.new().load_from_string(Modules.KEY, true) == OK)
	var swapped: Dictionary = shelf.catalog[0].duplicate()
	expect.call("Vertauschtes Bild abgelehnt", (await shelf._ask("%s-%s.png" % [swapped.id, swapped.version], swapped.sha256)).is_empty()
		and not (await shelf._ask("%s-%s.png" % [swapped.id, swapped.version], swapped.picture)).is_empty())
	said.clear()
	shelf.shop = near
	var by := func(version: String) -> Dictionary:
		return shelf.catalog.filter(func(m: Dictionary) -> bool: return m.id == "kaleidoskop" and m.version == version)[0]
	expect.call("Ablaufdatum: 9.0.1 abgelaufen, 9.1.0 nicht", Modules.expired(by.call("9.0.1")) and not Modules.expired(by.call("9.1.0")))
	var t := Time.get_ticks_msec()
	var got: bool = await shelf.install(by.call("9.1.0"))
	expect.call("9.1.0 geholt in %d ms" % (Time.get_ticks_msec() - t), got and shelf.info("kaleidoskop").version == "9.1.0")
	var slow := [0.0]
	var watch := func() -> void:
		var d := get_process_delta_time() * 1000.0
		if d > 25.0:
			print("MODULTEST Vorwärmen: Bild mit %.0f ms, %s" % [d, "gebaut" if visuals._warming else "Shader lädt oder wartet"])
		slow[0] = maxf(slow[0], d)
	get_tree().process_frame.connect(watch)
	await visuals.ready_up("kaleidoskop")
	get_tree().process_frame.disconnect(watch)
	expect.call("Vorgewärmt, längstes Bild dabei %.0f ms" % slow[0], slow[0] < 250.0)  # once, right after fetching
	seen = await look.call()
	expect.call("Neue Fassung zu sehen: %s, längstes Bild %.0f ms" % seen, "9.1.0" in seen[0])
	if OS.has_environment("SHOT_DIR"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/modul.png")
	seen = await look.call()
	expect.call("Zweites Mal: längstes Bild %.0f ms" % seen[1], "9.1.0" in seen[0])
	got = await shelf.install(by.call("9.3.0"))
	expect.call("Verändertes Paket abgelehnt: %s" % [said], not got and said.size() == 1 and shelf.info("kaleidoskop").version == "9.1.0")
	got = await shelf.install(by.call("9.2.0"))
	seen = await look.call()
	expect.call("Kaputtes Modul geholt, die Fassung davor springt ein: %s" % seen[0], got and shelf.info("kaleidoskop").version == "9.2.0" and "9.1.0" in seen[0])
	var evil: Dictionary = by.call("9.1.0").duplicate()
	evil.id = "../../weg"
	expect.call("Id mit Pfad abgelehnt", not Modules.sound(evil))
	expect.call("Dateien der App unverändert", FileAccess.get_md5("res://shaders/common.gdshaderinc") == own)
	# Through the menu: a module nobody had yet.
	var count := visuals.count()
	var probe: Dictionary = shelf.catalog.filter(func(m: Dictionary) -> bool: return m.id == "probe")[0]
	shelf.load_pictures([probe] as Array[Dictionary])
	_inform()
	menu.choose(1)
	await get_tree().create_timer(0.6).timeout
	await _view(probe)
	expect.call("Neues Modul %s: an Platz %d, am Ende der Linie, Bild da" % [visuals.names[-1], visuals.count()], visuals.count() == count + 1
		and _line[-1] == count and visuals.shown() == count and shelf.picture_of(probe) != null)
	while visuals.index != count or visuals.blending():
		await get_tree().process_frame
	expect.call("Zu sehen: %s" % visuals._now.folder(), "probe/1.0.0" in visuals._now.folder())
	_travel(1)
	expect.call("Danach geht es am Anfang der Linie weiter", visuals.shown() == _line[0])
	shelf._here["probe"][0].expires = "2020-01-01"
	_travel(-1)
	expect.call("Abgelaufenes wird übersprungen", visuals.shown() != count)
	shelf.shop = "http://127.0.0.1:1/"
	await shelf.browse()
	expect.call("Ohne Server: %s, Katalog bleibt" % said[-1], said.size() == 2 and shelf.catalog.size() == 5)
	DirAccess.remove_absolute(shelf.info("kaleidoskop").at + "/module.json")
	get_tree().quit()


## Opens Audius and chooses a track with the mouse, as on a computer without a headset.
func _test_mouse() -> void:
	_auto = false
	_frozen = true
	var move := func(panel: Panel3D, k: Control) -> void:
		var at := k.get_global_rect().get_center()
		var e := InputEventMouseMotion.new()
		e.position = camera.unproject_position(panel.global_transform
			* (Vector3(at.x - panel._px.x * 0.5, panel._px.y - at.y, 0) * Panel3D.METRES))
		Input.parse_input_event(e)
		await get_tree().create_timer(0.2).timeout
	var press := func(which: MouseButton) -> void:  # down and up at once, like a tap on a trackpad
		for down: bool in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = which
			e.pressed = down
			e.position = _mouse
			Input.parse_input_event(e)
		await get_tree().create_timer(1.0).timeout
	var keys := func(panel: Panel3D) -> Array[Node]:
		return panel._content.find_children("*", "BaseButton", true, false).filter(func(k: Node) -> bool:
			return (k as Control).is_visible_in_tree() and (k as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE)
	await get_tree().create_timer(1.0).timeout
	await move.call(menu.dock, keys.call(menu.dock)[3])
	await press.call(MOUSE_BUTTON_LEFT)
	print("MAUSTEST %s: Musik geöffnet" % ["ok" if menu.section == 0 else "FEHLER"])
	if not Audius.available():  # as on the headset alone
		await move.call(menu.leaf, keys.call(menu.leaf)[0])
		await press.call(MOUSE_BUTTON_LEFT)
		await move.call(menu.leaf, keys.call(menu.leaf)[1])
		await press.call(MOUSE_BUTTON_LEFT)
		print("MAUSTEST %s: ohne ffmpeg nur eigene Musik, %d Titel, spielt %d" % ["ok" if menu._folds.size() == 1 and Audio.current == 0 else "FEHLER",
			Audio.tracks.size(), Audio.current])
		get_tree().quit()
		return
	await move.call(menu.leaf, keys.call(menu.leaf)[1])
	await press.call(MOUSE_BUTTON_LEFT)
	print("MAUSTEST %s: Audius geöffnet, %d Titel" % ["ok" if audius.list.size() > 0 else "FEHLER", audius.list.size()])
	var table := menu._sheet.find_children("*", "Control", true, false).filter(func(k: Node) -> bool: return k is TrackTable)[0] as TrackTable
	await move.call(menu.leaf, table._lines[2].get_child(0))
	var roll := table.roll
	await press.call(MOUSE_BUTTON_WHEEL_DOWN)
	print("MAUSTEST %s: gescrollt um %d" % ["ok" if roll.scroll_vertical > 0 else "FEHLER", roll.scroll_vertical])
	roll.scroll_vertical = 0
	await press.call(MOUSE_BUTTON_LEFT)
	print("MAUSTEST %s: Titel gewählt: %s" % ["ok" if audius.current.get("id", "") == audius.list[2].id else "FEHLER", audius.title()])
	get_tree().quit()


## Plays real tracks from Audius: lists, sound, pause, a broken connection, the end of a track.
func _test_audius() -> void:
	_auto = false
	_frozen = true
	var net := Audio.net
	var expect := func(what: String, good: bool) -> void:
		print("AUDIUSTEST %s: %s" % ["ok" if good else "FEHLER", what])
	var pause := func(seconds: float) -> void: await get_tree().create_timer(seconds).timeout
	var fetched := func() -> float:  # waits for the list and returns the worst frame meanwhile
		var worst := 0.0
		var until := Time.get_ticks_msec() + 15000
		while audius.note == "Lädt …" and Time.get_ticks_msec() < until:
			var t := Time.get_ticks_usec()
			await get_tree().process_frame
			worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)
		return worst
	var sounds := func() -> float:  # seconds until something is heard
		var t := Time.get_ticks_msec()
		while (not net.is_open() or net.position() <= 0.0 or Audio.bass + Audio.mid < 0.02) and Time.get_ticks_msec() - t < 12000:
			await get_tree().process_frame
		return (Time.get_ticks_msec() - t) / 1000.0
	audius.wake()
	var hitch: float = await fetched.call()
	expect.call("Charts: %d Titel, längstes Bild %.1f ms" % [audius.list.size(), hitch], audius.list.size() > 30)
	for t: Dictionary in audius.list.slice(0, 6):
		print("    %s  ·  %s  (%s)" % [t.artist, t.title, Audius.clock(t.seconds)])
	audius.sort_by("comments")
	var t1 := Time.get_ticks_msec()
	while (audius.loading or audius.more) and Time.get_ticks_msec() - t1 < 30000:
		await get_tree().process_frame
	expect.call("Nach Kommentaren sortiert, dafür alles geladen: %d Titel in %.1f s, oben %d Kommentare, unten %d" % [audius.list.size(),
		(Time.get_ticks_msec() - t1) / 1000.0, audius.list[0].comments, audius.list[-1].comments], audius.list.size() > 200 and audius.list[0].comments > audius.list[-1].comments)
	audius.clear_view()
	audius.words = "progressive house "
	audius.search()
	await fetched.call()
	expect.call("Suche: %d Titel, z. B. %s" % [audius.list.size(), audius.list[0].title if audius.list else "-"], audius.list.size() > 10)
	audius.words = "xqzvwkjhq zzqx"
	audius.search()
	await fetched.call()
	print("    Unsinn gesucht: %d Titel, \"%s\"" % [audius.list.size(), audius.note])
	audius.browse(3)
	await fetched.call()
	audius.browse(0)
	expect.call("Charts sofort wieder da (gemerkt)", audius.list.size() > 30 and audius.note == "")
	_pick({"audius": 0})
	_inform()
	var first: float = await sounds.call()
	expect.call("Ton nach %.1f s: %s · %s" % [first, menu.over, menu.title], first < 8.0)
	var from := net.position()
	var beats := Audio.beat_count
	var skips: int = net._out.get_skips()
	await pause.call(10.0)
	_inform()
	expect.call("10 s gespielt: Stelle %+.2f s, Lücken %d, %d Schläge, Takt %.0f/min (%.2f)" % [net.position() - from,
		net._out.get_skips() - skips, Audio.beat_count - beats, 60.0 / Audio.clock.period, Audio.clock.confidence],
		absf(net.position() - from - 10.0) < 0.8 and menu.playing and net._out.get_skips() == skips and Audio.beat_count > beats + 5)
	_toggle_play()
	await pause.call(0.3)
	from = net.position()
	await pause.call(3.0)
	_inform()
	var still := absf(net.position() - from) < 0.05 and not menu.playing
	_toggle_play()
	await pause.call(2.0)
	expect.call("Pause hält die Stelle, danach %+.1f s" % (net.position() - from), still and absf(net.position() - from - 2.0) < 0.4)
	# A server that delivers nothing for eight seconds, and then a connection that breaks.
	from = net.position()
	skips = net._out.get_skips()
	var kept := net._seconds(net._stored)
	OS.execute("kill", ["-STOP", str(net._pipe.pid)])
	await pause.call(8.0)
	OS.execute("kill", ["-CONT", str(net._pipe.pid)])
	expect.call("8 s Aussetzer: Vorrat %.0f s, gespielt %+.1f s, Lücken %d" % [kept, net.position() - from, net._out.get_skips() - skips],
		kept > 25.0 and absf(net.position() - from - 8.0) < 0.8 and net._out.get_skips() == skips)
	from = net.position()
	OS.execute("kill", ["-9", str(net._pipe.pid)])
	await pause.call(5.0)
	expect.call("Verbindung gekappt: gespielt %+.1f s, Lücken %d, neu verbunden %s" % [net.position() - from, net._out.get_skips() - skips, not net._pipe.is_empty()],
		absf(net.position() - from - 5.0) < 0.8 and net._out.get_skips() == skips and not net._pipe.is_empty())
	audius.list = audius.list.filter(func(t: Dictionary) -> bool: return t.seconds > 90.0 and t.seconds < 200.0)
	audius.play(0)
	net.open(Audius.API + str(audius.current.id) + "/stream?" + Audius.APP, audius.current.seconds, audius.current.seconds - 3.0)
	var before: String = audius.current.id
	var t0 := Time.get_ticks_msec()
	while audius.current.id == before and Time.get_ticks_msec() - t0 < 30000:  # ffmpeg first reads all that comes before
		await get_tree().process_frame
	expect.call("Titel zu Ende nach %.1f s, nächster läuft: %s" % [(Time.get_ticks_msec() - t0) / 1000.0, audius.title()],
		audius.current.id != before and audius._at == 1)
	await sounds.call()
	_skip(-1)
	expect.call("Zurück zum ersten", audius._at == 0 and audius.current.id == before)
	audius._queue = [{"id": "gibtsnicht", "title": "Kaputt", "artist": "", "seconds": 100.0}]
	audius.step(0)
	t0 = Time.get_ticks_msec()
	while audius._misses < 3 and Time.get_ticks_msec() - t0 < 40000:
		await get_tree().process_frame
	_inform()
	expect.call("Kaputter Titel: nach %.0f s aufgegeben, \"%s\"" % [(Time.get_ticks_msec() - t0) / 1000.0, menu.title],
		not net.is_open() and not menu.playing and audius._misses == 3)
	audius.leave()
	Audio.current = -1
	Audio.player.stop()
	audius.browse(2)
	_first_music()
	t0 = Time.get_ticks_msec()
	while audius.current.is_empty() and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	expect.call("Erste Musik kommt aus dem gemerkten Genre: %s" % audius.title(), _genre == 2 and audius.current in audius.list)
	# A playlist with tracks of its own.
	var wanted: Array[String] = [audius.list[7].id, audius.list[3].id]
	var titles: Array = [audius.list[7].title, audius.list[3].title]
	audius.browse(0)
	playlists.add(visuals.ids)
	playlists.now.tracks = wanted
	playlists.now.music = Playlists.TRACKS
	_start_list(playlists.at)
	t0 = Time.get_ticks_msec()
	while audius.current.get("id") != wanted[0] and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	await sounds.call()
	expect.call("Playlist mit festen Titeln: %s, danach %s" % [audius.title(), audius._queue[-1].title],
		audius._queue.map(func(t: Dictionary) -> String: return t.title) == titles and audius._at == 0 and net.position() > 0.0)
	_set_list("music", "Techno")
	t0 = Time.get_ticks_msec()
	while audius.current.id == wanted[0] and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	await sounds.call()
	expect.call("Auf Techno umgestellt, läuft sofort: %s" % audius.title(), audius.shelf == 1 and audius._queue.size() > 30 and net.position() > 0.0)
	_pick({"audius": 2})
	await sounds.call()
	var pid: int = net._pipe.pid
	_pick({"track": 0})
	await pause.call(0.5)
	_inform()
	expect.call("Eigene Musik gewählt, ffmpeg beendet: %s" % menu.title, not net.is_open() and audius.current.is_empty()
		and Audio.player.playing and OS.execute("kill", ["-0", str(pid)]) != 0)
	get_tree().quit()


## One click must arrive as one click, whatever the other hand is pointing at.
func _test_pointer() -> void:
	set_process(false)
	_frozen = true
	_place_ui()
	menu.choose(2)
	await get_tree().create_timer(1.2).timeout
	var eye := camera.global_position
	var ray := func(at: Vector3, pressed: bool) -> Dictionary:
		return {"active": true, "from": eye, "dir": (at - eye).normalized(), "pressed": pressed}
	var log: Array[String] = []
	var spot := func(panel: Panel3D, n: int, name: String) -> Vector3:
		var k := panel._content.find_children("*", "BaseButton", true, false).filter(func(b: Node) -> bool: return (b as Control).is_visible_in_tree())[n] as BaseButton
		k.button_down.connect(func() -> void: log.append(name + " druck"))
		k.pressed.connect(func() -> void: log.append(name + " klick"))
		var at := k.get_global_rect().get_center()
		return panel.global_transform * (Vector3(at.x - panel._px.x * 0.5, panel._px.y - at.y, 0) * Panel3D.METRES)
	var play: Vector3 = spot.call(menu.dock, 1, "Play")
	var key: Vector3 = spot.call(menu.leaf, 2, "Stärke")  # folds nothing open, so it stays where it is
	var away := eye + Vector3(-3, -2, -1)
	for case: Array in [["Leiste, andere Hand weg", play, away, "Play"], ["Leiste, andere Hand auf dem Blatt", play, key, "Play"],
			["Leiste, andere Hand auch drauf", play, play, "Play"], ["Blatt, andere Hand auf der Leiste", key, play, "Stärke"]]:
		for right: bool in [true, false]:
			log.clear()
			for frame in 30:
				var use: Dictionary = ray.call(case[1], frame >= 8 and frame < 20)
				var idle: Dictionary = ray.call(case[2], false)
				var pair: Array[Dictionary] = [idle, use]
				if not right:
					pair = [use, idle]
				_point_with(pair)
				await get_tree().process_frame
			print("ZEIGERTEST %s: %s, Klick mit %s -> %s" % ["ok" if log == ([case[3] + " druck", case[3] + " klick"] as Array[String]) else "FEHLER",
				case[0], "rechts" if right else "links", log])
	# Changing hands: the second trigger takes over once the first is released.
	log.clear()
	for frame in 60:
		var pair: Array[Dictionary] = [ray.call(key, frame >= 5 and frame < 15), ray.call(play, frame >= 25 and frame < 35)]
		_point_with(pair)
		await get_tree().process_frame
	print("ZEIGERTEST %s: Handwechsel -> %s" % ["ok" if log == (["Stärke druck", "Stärke klick", "Play druck", "Play klick"] as Array[String]) else "FEHLER", log])
	get_tree().quit()


## The menu leaves by itself once nobody points at it. It never returns by itself.
func _auto_hide(delta: float) -> void:
	if xr == null:
		return
	if ui_open:
		var used := dots[0].visible or dots[1].visible
		_menu_idle = 0.0 if used else _menu_idle + delta
		if _menu_idle > MENU_SECONDS:
			_toggle_menu()
		return
	var down := 0
	for c in hands:
		if visuals.holding(hands.find(c)) or gestures.bare[hands.find(c)]:
			continue  # a ball in each hand is no gesture, and two fists only hold
		if c.get_is_active() and (c.is_button_pressed("grip_click") or c.get_float("grip") > 0.7):
			down += 1
	_menu_gesture(delta, down)


## Both grips held for a second open the menu. A single one changes the visual.
func _menu_gesture(delta: float, down: int) -> void:
	if down == 0:
		_hold_armed = true  # a squeeze that began with the menu open does not count
	_hold = _hold + delta if down == 2 and _hold_armed else 0.0
	if _hold >= 1.0:
		_hold = 0.0
		_log_event("Menü geöffnet durch Geste (beide Griffe)")
		_toggle_menu()


func _test_menu() -> void:
	set_process(false)
	var walk := func(leash: float, head: Vector3) -> Vector3:
		var at := Vector3(0, 1.6, 0)
		for n in 450:
			at = _centre(at, head, leash, 1.0 / 90.0)
		return at
	var near := Vector3(1.2, 1.3, -0.8)
	print("MENUTEST %s: Stehen: Bild bleibt im Raum, Sitzen: es kommt mit" % ["ok" if walk.call(2.0, near) == Vector3(0, 1.6, 0)
		and (walk.call(0.0, near) as Vector3).distance_to(near) < 0.01 else "FEHLER"])
	var far := (walk.call(2.0, Vector3(5, 1.6, 0)) as Vector3).distance_to(Vector3(5, 1.6, 0))
	print("MENUTEST %s: weit weggegangen: Mitte %.2f m entfernt" % ["ok" if absf(far - 2.0) < 0.05 else "FEHLER", far])
	var play := func(down: int, seconds: float) -> void:
		for i in int(seconds * 90.0):
			if not ui_open:
				_menu_gesture(1.0 / 90.0, down)
	ui_open = true
	_place_ui()
	_toggle_menu()
	for step: Array in [["Geste schon beim Schließen gehalten", 2, 3.0, false], ["losgelassen", 0, 0.5, false],
			["ein Griff 5 s", 1, 5.0, false], ["beide nur 0,6 s", 2, 0.6, false],
			["losgelassen", 0, 0.2, false], ["beide 1,2 s", 2, 1.2, true]]:
		play.call(step[1], step[2])
		print("MENUTEST %s: %s, %s" % ["ok" if ui_open == step[3] else "FEHLER",
			step[0], "offen" if ui_open else "zu"])
	for step: Array in [["ein kurzer Druck", [[1.0, 0.0, 6], [0.0, 0.0, 40]], 1], ["lange gehalten (greift)", [[0.0, 1.0, 300], [0.0, 0.0, 40]], 0],
			["zweimal", [[0.0, 1.0, 20], [0.0, 0.0, 20], [0.0, 1.0, 20], [0.0, 0.0, 20]], 2],
			["beide, leicht versetzt", [[1.0, 0.0, 9], [1.0, 1.0, 120], [0.0, 1.0, 9], [0.0, 0.0, 40]], 0],
			["nur angetippt", [[0.5, 0.0, 60], [0.0, 0.0, 20]], 0], ["zitternd um die Schwelle", [[0.75, 0.0, 7], [0.6, 0.0, 7], [0.75, 0.0, 7], [0.0, 0.0, 20]], 1]]:
		var n := 0
		for part: Array in step[1]:
			for i in int(part[2]):
				var pull: Array[float] = [part[0], part[1]]
				n += int(_squeezed(1.0 / 90.0, pull))
		print("MENUTEST %s: Griff %s -> %d mal weiter" % ["ok" if n == step[2] and _held == -1 else "FEHLER", step[0], n])
	for step: Array in [["ruhig, 0,2 s", 0.2, 0.0, -1], ["ruhig, 0,5 s", 0.5, 0.0, 1], ["bewegt, 0,1 s", 0.1, 1.5, 1]]:
		for i in int(step[1] * 90.0):
			_squeezed(1.0 / 90.0, [0.0, 1.0] as Array[float], step[2])
		print("MENUTEST %s: Griff %s -> %s" % ["ok" if _held == step[3] else "FEHLER", step[0], "greift" if _held >= 0 else "greift nicht"])
		_squeezed(1.0 / 90.0, [0.0, 0.0] as Array[float])
	# Pitch, yaw and roll of the head in degrees, and how far the menu may be tilted in the view.
	for pose: Array in [["geradeaus", 0, 0, 0, 1], ["nach hinten", 0, 180, 0, 1], ["Kopf leicht schief", 5, 30, 12, 13],
			["schräg nach unten", -40, -70, 0, 1], ["halb liegend", 50, 20, 8, 1], ["auf dem Rücken", 89, 0, 0, 1],
			["auf dem Rücken, gedreht", 85, 130, 40, 1], ["auf der Seite", 0, 45, 90, 1], ["auf der anderen Seite", 10, -120, -80, 1],
			["Bauchlage", -88, 10, 0, 1]]:
		if ui_open:
			camera.global_basis = ui_root.global_basis
			_toggle_menu()
		camera.global_basis = Basis.from_euler(Vector3(pose[1], pose[2], pose[3]) * PI / 180.0)
		_toggle_menu()
		await get_tree().create_timer(0.4).timeout
		var seen := camera.global_transform.affine_inverse() * menu.dock.global_position
		var below := rad_to_deg(atan2(-seen.y, -seen.z))
		var aside := rad_to_deg(atan2(absf(seen.x), -seen.z))
		var tilt := rad_to_deg(absf((camera.global_basis.inverse() * ui_root.global_basis).get_euler().z))
		var hit := menu.dock.point(camera.global_position, menu.dock.global_transform * Vector3(0, 0.07, 0) - camera.global_position, false)
		var good: bool = ui_open and below > 20.0 and below < 32.0 and aside < 6.0 and tilt <= pose[4] and hit > 0.0
		print("MENUTEST %s: Blick %s -> Leiste %.0f Grad unter der Blickmitte, %.0f seitlich, %.0f gekippt" % ["ok" if good else "FEHLER", pose[0], below, aside, tilt])
	camera.global_basis = Basis.IDENTITY
	_place_ui()
	camera.global_basis = Basis(Vector3.UP, PI * 0.6)
	_toggle_menu()
	print("MENUTEST %s: offen, aber außer Sicht -> kommt her" % ["ok" if ui_open and _menu_in_view() else "FEHLER"])
	_toggle_menu()
	print("MENUTEST %s: offen und in Sicht -> geht zu" % ["ok" if not ui_open else "FEHLER"])
	get_tree().quit()


## Each controller or hand becomes a beam that pushes particles; see hands.glslinc.
func _reach_in(delta: float) -> void:
	if _reach.is_empty():
		for i in 2:
			_reach.append({"from": Vector3.ZERO, "to": Vector3.ZERO, "v_from": Vector3.ZERO,
				"v_to": Vector3.ZERO, "on": 0.0, "grab": 0.0})
		GpuSim.hands = _reach
	var body: Array[Dictionary] = [{}, {}]
	for i in 2:
		var h := _reach[i]
		var live := xr != null and hands[i].get_is_active() and not ui_open
		var from := hands[i].global_position
		var to := from - hands[i].global_basis.z.normalized() * 4.5
		var grab := 1.0 if _trigger(i) else (0.0 if gestures.bare[i] else hands[i].get_float("trigger"))
		if xr == null and i == 1 and OS.has_environment("KR_HAND"):  # a swiping robot arm for tests
			var a := sin(Time.get_ticks_msec() * 0.0035) * 0.8
			live = true
			from = camera.global_position + Vector3(0.2, -0.3, -0.3)
			to = from + Vector3(sin(a), 0.05, -cos(a)) * 4.5
			grab = float(OS.get_environment("KR_HAND"))
		if xr == null and OS.has_environment("KR_SPREAD"):  # two robot hands: how far apart, how far ahead, how tilted
			var v := OS.get_environment("KR_SPREAD").split_floats(",")
			live = true
			from = camera.global_position + Vector3(0, -0.2, -v[1]) + Vector3(v[0] * (i - 0.5), v[2] * (i - 0.5), 0)
			to = from + Vector3(0, 0, -4.5)
			grab = 0.0
		if xr == null and i == 1 and OS.has_environment("KR_THROW"):  # blows up a ball, takes it and throws it
			var t := fposmod(Time.get_ticks_msec() * 0.001, 6.0)
			var swing := smoothstep(3.0, 3.35, t)
			live = true
			from = camera.global_position + Vector3(0.25, -0.15, -0.35 - 0.5 * swing)
			to = from + Vector3(-0.1, 0.05 + 0.25 * sin(swing * PI), -1).normalized() * 4.5
			grab = 1.0 if t < 2.0 else 0.0
			var grip := t > 1.8 and t < 3.25
			if grip and not visuals.grips[1]:
				print("WURF gefangen=", visuals.catch(1))
			visuals.grips[1] = grip
		if live and not gestures.ceded(i):
			body[i] = {"at": from, "basis": _joints[i] if gestures.bare[i] else hands[i].global_basis.orthonormalized(),
				"trigger": grab, "grip": _grip_pull(i)}
		if visuals.claims("trigger", i):
			grab = 0.0  # the visual has its own use for it
		if live and h.on > 0.0 and delta > 0.0:
			var k := 1.0 - exp(-delta * 30.0)
			h.v_from = (h.v_from as Vector3).lerp((from - (h.from as Vector3)) / delta, k)
			h.v_to = (h.v_to as Vector3).lerp((to - (h.to as Vector3)) / delta, k)
		else:
			h.v_from = Vector3.ZERO
			h.v_to = Vector3.ZERO
		h.from = from
		h.to = to
		h.on = (2.0 if _held == i and visuals.feels_grip() else 1.0) if live else 0.0
		h.grab = grab if live else 0.0
		visuals.shine(i, to - visuals.global_position, h.grab, delta)
	var head := {"at": camera.global_position, "basis": camera.global_basis.orthonormalized()}
	if xr == null and OS.has_environment("KR_BODY"):
		_play_robot(body, head, delta)
	Body.feed({} if ui_open or (xr != null and _taken_off()) else head, body, visuals.global_position, delta)


## A made-up body for tests that never stops moving and hammers on trigger and grip.
func _play_robot(body: Array[Dictionary], head: Dictionary, delta: float) -> void:
	if _robot == 0.0:
		_robot_from = camera.position
	_robot += delta
	var t := _robot
	camera.position = _robot_from + Vector3(0.30 * sin(t * 1.3), 0.16 * sin(t * 1.7), 0.15 * sin(t * 1.1))
	head.at = camera.global_position
	head.basis = Basis.from_euler(Vector3(0.3 * sin(t * 1.2), 0.5 * sin(t * 0.8), 0.25 * sin(t * 1.5)))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		body[i] = {"at": (head.at as Vector3) + Vector3(side * (0.32 + 0.24 * sin(t * 1.9)), -0.15 + 0.18 * sin(t * 1.4 + i * 2.0), -0.45 + 0.12 * sin(t * 1.6 + i)),
			"basis": Basis.from_euler(Vector3(0.6 * sin(t * 1.5 + i), 0.6 * sin(t * 1.1 + i), 1.3 * sin(t * 2.6 + i * 1.7))),
			"trigger": float(fposmod(t * 4.0 + i * 0.5, 1.0) < 0.5), "grip": float(fposmod(t * 3.3 + i * 0.5, 1.0) < 0.5)}


func _grips(delta: float) -> void:
	if xr == null and OS.has_environment("KR_GRAB"):  # a turning robot hand for tests: radians per second
		var v := OS.get_environment("KR_GRAB").split_floats(",")
		visuals.hold(Vector3(v[0], v[1], v[2]) * delta, v[3] * delta if v.size() > 3 else 0.0)
		return
	var pull: Array[float] = [0.0, 0.0]
	for i in 2:
		if xr and hands[i].get_is_active():
			pull[i] = _grip_pull(i)
	var now := hands[_grip_hand].global_transform
	var moved := 0.0
	if _grip_wait >= 0.0:
		moved = maxf(now.origin.distance_to(_held_from.origin) / 0.08,
			now.basis.get_rotation_quaternion().angle_to(_held_from.basis.get_rotation_quaternion()) / 0.3)
	var before := _held
	var was := _grip.duplicate()
	# Someone who has just turned something wants to take hold again, not to move on.
	if _squeezed(delta, pull, moved) and _since_grab > 1.2 and not gestures.bare[_grip_hand]:
		_log_event("Weiter durch kurzen Griffdruck")
		_travel(1)
		hands[_grip_hand].trigger_haptic_pulse("haptic", 0.0, 0.5, 0.03, 0.0)
	now = hands[_grip_hand].global_transform
	if _grip_wait == 0.0:
		_held_from = now
	for i in 2:
		if _grip[i] and not was[i] and visuals.catch(i):
			hands[i].trigger_haptic_pulse("haptic", 0.0, 0.5, 0.04, 0.0)
			if _grip_wait == 0.0:
				_held = i
				_grip_wait = 1.0
	visuals.grips = _grip
	_since_grab = 0.0 if _held >= 0 else _since_grab + delta
	if _held >= 0:
		if before != _held:
			_held_last = now
			_steered = 0
			hands[_held].trigger_haptic_pulse("haptic", 0.0, 0.25, 0.02, 0.0)
		if not visuals.holding(_held):
			_drag(_held_last, now)
		_held_last = now


## The visual follows the turning of the wrist, and the sweep of the arm around the listener.
func _drag(from: Transform3D, to: Transform3D) -> void:
	var turn := (to.basis.orthonormalized() * from.basis.orthonormalized().inverse()).get_rotation_quaternion()
	if visuals.pinned():
		# The hand's beam pushes the near side of the thing, as one turns a globe; rolling the
		# wrist rolls it.
		var middle := visuals.middle()
		var far := from.origin.distance_to(middle)
		var push := to.origin - to.basis.z.normalized() * far - from.origin + from.basis.z.normalized() * far
		var beam := -to.basis.z.normalized()
		var roll := (turn.get_axis() * turn.get_angle()).dot(beam) if turn.get_angle() > 0.0002 else 0.0
		visuals.hold((camera.global_position - middle).normalized().cross(push) + beam * roll, 0.0)
		return
	var chest := camera.global_position + Vector3.DOWN * 0.2
	var a := from.origin - chest
	var b := to.origin - chest
	var by := turn.get_axis() * turn.get_angle() if turn.get_angle() > 0.0002 else Vector3.ZERO
	if a.length() > 0.1 and b.length() > 0.1 and a.angle_to(b) > 0.0002:
		by += a.cross(b).normalized() * a.angle_to(b)
	visuals.hold(by, a.length() - b.length())
	# On the light cycle the hand points out the way instead, once per squeeze and side.
	var side := -to.basis.z.normalized().x
	var want := int(signf(side)) if absf(side) > 0.4 else 0
	if want != 0 and want != _steered and visuals.steer(want):
		_steered = want
		hands[_held].trigger_haptic_pulse("haptic", 0.0, 0.6, 0.05, 0.0)


## A short squeeze of one grip means: next visual; true when it ends. A longer one, or one
## that moves, takes hold of the visual (_held). Both together open the menu.
func _squeezed(delta: float, pull: Array[float], moved := 0.0) -> bool:
	var fresh := -1
	var down := 0
	for i in 2:
		var was: bool = _grip[i]
		_grip[i] = pull[i] > (0.35 if was else 0.7)
		down += int(_grip[i])
		if _grip[i] and not was:
			fresh = i
	if down == 1 and fresh < 0:
		if _grip_wait >= 0.0:
			_grip_wait += delta
			if _grip_wait > 0.3 or moved > 1.0:
				_held = _grip_hand
		return false
	var tapped := down == 0 and _grip_wait >= 0.0 and _held < 0
	_held = -1
	_grip_wait = -1.0
	if down == 1:
		_grip_wait = 0.0
		_grip_hand = fresh
	return tapped


## To the sides: another visual. Up and down: rolls the list in the menu, whichever hand does it
## and wherever it points.
func _sticks(delta: float) -> void:
	var x := 0.0
	var y := 0.0
	for i in 2:
		var v := Vector2.ZERO if gestures.bare[i] else hands[i].get_vector2("primary")
		x = v.x if absf(v.x) > absf(x) else x
		y = v.y if absf(v.y) > absf(y) else y
	if ui_open and absf(y) > 0.2 and absf(y) > absf(x):
		menu.leaf.wheel(-y * absf(y) * 1400.0 * delta)
	if absf(x) < 0.4:
		_stick_ready = true
	elif absf(x) > 0.8 and _stick_ready:
		_stick_ready = false
		_travel(signi(int(signf(x))))


## Trades raymarch steps for frame rate when the headset cannot keep up.
func _govern(delta: float) -> void:
	if GpuSim.supported():
		_govern_desktop(delta)
		return
	if xr == null:
		return
	_slow = lerpf(_slow, 1.0 if delta > 1.0 / 62.0 else 0.0, 0.03)
	var goal := -0.25 if _slow > 0.15 else (0.03 if _slow < 0.02 else 0.0)
	_quality = clampf(_quality + goal * delta, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set("a_quality", _quality)


## Fills the GPU: adds a million particles at a time while the frame budget allows.
func _govern_desktop(delta: float) -> void:
	RenderingServer.global_shader_parameter_set("a_quality", [1.6, 2.0, 2.4][visuals.level])
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var sim := visuals.sim
	var draw := RenderingServer.viewport_get_measured_render_time_gpu(vp)
	_gpu_ms = lerpf(_gpu_ms, draw + (sim.gpu_ms if sim else 0.0), 0.08)
	_frame_ms = lerpf(_frame_ms, delta * 1000.0, 0.08)
	# Gas has no edges to smooth: spend those milliseconds on particles instead.
	if visuals.blending():
		_govern_clock = -1.0
	var base := visuals.render_scale()
	var look := minf(base * [0.75, 1.0, 1.2][visuals.level], 1.0)
	if look != _last_look:
		_last_look = look
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED if base < 1.0 else Viewport.MSAA_4X
		get_viewport().scaling_3d_scale = look if xr else (look * float(OS.get_environment("KR_SCALE")) if OS.has_environment("KR_SCALE") else 1.0)
		_govern_clock = -1.0
	_govern_clock += delta
	if _govern_clock < 0.7:
		return
	_govern_clock = 0.0
	var hz := 90.0
	if xr and float(xr.get("display_refresh_rate")) > 30.0:
		hz = xr.get("display_refresh_rate")
	var budget := 1000.0 / hz
	if sim and not OS.has_environment("KR_CHUNKS"):
		# The rest is left for SteamVR's compositor and the video encoder.
		# Wide dead band and two bad readings before shrinking, so the count settles.
		_slow_checks = _slow_checks + 1 if _gpu_ms > budget * [0.45, 0.78, 0.88][visuals.level] or _frame_ms > budget * 1.12 else 0
		if _slow_checks >= 2:
			sim.chunks = maxi(sim.chunks - 1, 1)
			_slow_checks = 0
			_govern_clock = -2.0
		elif _gpu_ms < budget * [0.30, 0.62, 0.74][visuals.level] and _slow_checks == 0:
			sim.chunks = mini(sim.chunks + 1, GpuSim.MAX_CHUNKS)
	if OS.has_environment("KR_STATS"):
		print("WERTE phase=%.1f energy=%.2f takt=%.2f mitte=%s kopf=%s %s" % [Audio.phase, Audio.energy, Audio.clock.confidence, visuals.global_position.snapped(Vector3.ONE * 0.01), camera.global_position.snapped(Vector3.ONE * 0.01), visuals.state()])
		print("STATS %s chunks=%d gpu=%.2f sim=%.2f frame=%.2f size=%s" % [visuals.names[visuals.shown()],
			sim.chunks if sim else 0, _gpu_ms, sim.gpu_ms if sim else 0.0, _frame_ms,
			xr.get_render_target_size() if xr else Vector2(get_viewport().size)])


func _unhandled_key_input(e: InputEvent) -> void:
	if not e.is_pressed():
		return
	if _intro:
		_intro.skip()
		return
	match (e as InputEventKey).keycode:
		KEY_RIGHT: _travel(1)
		KEY_LEFT: _travel(-1)
		KEY_SPACE: _toggle_play()
		KEY_M: _toggle_menu()


## The opening as at a real start: once to its end, once skipped with a key.
func _test_opening() -> void:
	Audio.opening_over.connect(Audio.play_index.bind(0))
	for skipped: bool in [false, true]:
		_open()
		var began := Time.get_ticks_msec()
		while not _intro.visible:
			await get_tree().process_frame
		var shown := Time.get_ticks_msec()
		await get_tree().create_timer(1.0).timeout
		var closed := not ui_open and not menu.visible
		var playing := Audio.player.playing and Audio.current < 0
		if skipped:
			var key := InputEventKey.new()
			key.keycode = KEY_SPACE
			key.pressed = true
			Input.parse_input_event(key)
		while _intro:
			await get_tree().process_frame
		var took := (Time.get_ticks_msec() - shown) / 1000.0
		await get_tree().create_timer(0.5).timeout
		var good: bool = closed and playing and ui_open and Audio.current == 0 and Audio.player.playing and not Audio.player.stream_paused \
			and visuals.index == maxi(visuals.ids.find("supernova"), 0) and (took < 4.0 if skipped else absf(took - 11.8) < 0.6)
		print("INTROTEST %s: %s, %.1f s, gewartet %.1f s, Titel %d, Visual %d, Menü %s" % ["ok" if good else "FEHLER",
			"übersprungen" if skipped else "ganz", took, (shown - began) / 1000.0, Audio.current, visuals.index, "offen" if ui_open else "zu"])
	get_tree().quit()


## Films the opening for tools/flashcheck.py and takes pictures at the beats in KR_BEATS.
## Run with --fixed-fps 60; there is no sound, and time does not depend on the computer.
func _test_intro() -> void:
	var out := OS.get_environment("SHOT_DIR")
	Audio.source = Audio.Source.SYNTH
	_auto = false
	ui_open = false
	menu.visible = false
	while not visuals.warmed_up():
		await get_tree().process_frame
	var intro := Intro.new(visuals.rich)
	add_child(intro)
	intro.global_position = camera.global_position
	intro.handover.connect(_first_visual)
	var beats := OS.get_environment("KR_BEATS").split_floats(" ", false)
	var film: FileAccess
	for f in 720:
		await RenderingServer.frame_post_draw
		if f % 360 == 0:
			film = FileAccess.open("%s/%02d.lum" % [out, 1 + f / 360], FileAccess.WRITE)
		var img: Image
		if not beats.is_empty() and is_instance_valid(intro) and intro.t >= beats[0]:
			img = get_viewport().get_texture().get_image()
			img.save_png("%s/intro_%04.1f.png" % [out, beats[0]])
			beats.remove_at(0)
		if f % 2:
			continue
		img = get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(32, 20, Image.INTERPOLATE_TRILINEAR)
		film.store_buffer(img.get_data())
	film.close()
	print("INTROTEST Ende bei Schlag %.1f, Übergabe %s" % [intro.t, "ja" if visuals.index >= 0 else "NEIN"])
	get_tree().quit()


## The opening for two eyes, on the way it takes in the headset, but without one: this interface
## draws both views at once just as OpenXR does. Pictures of each eye. Needs a shell without
## SteamVR, see tools/stereotest.sh.
func _test_stereo() -> void:
	var pair := XRServer.find_interface("Native mobile")
	if pair == null or not pair.initialize():
		print("STEREOTEST FEHLER: kein Zwei-Augen-Bild")
		get_tree().quit()
		return
	XRServer.primary_interface = pair
	get_viewport().use_xr = true
	Audio.source = Audio.Source.SYNTH
	_open()
	while _intro == null or not _intro.visible:
		await get_tree().process_frame
	for beat: float in [3.0, 8.0, 16.3, 23.9]:
		while _intro and _intro.t < beat:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var rd := RenderingServer.get_rendering_device()
		var rid := RenderingServer.texture_get_rd_texture(RenderingServer.viewport_get_texture(get_viewport().get_viewport_rid()))
		var f := rd.texture_get_format(rid)
		for eye in f.array_layers:
			var img := Image.create_from_data(f.width, f.height, false, Image.FORMAT_RGBA8, rd.texture_get_data(rid, eye))
			img.convert(Image.FORMAT_RGB8)
			img.save_png("%s/auge_%04.1f_%d.png" % [OS.get_environment("SHOT_DIR"), beat, eye])
			img.resize(64, 64, Image.INTERPOLATE_TRILINEAR)
			var lit := 0
			for at in 4096:
				lit += int(img.get_pixel(at % 64, at / 64).get_luminance() > 0.02)
			print("STEREOTEST %s: Schlag %.1f, Auge %d, %d von 4096 Feldern hell, Format %d" % ["ok" if lit > (8 if beat > 4.0 else 0) else "FEHLER", beat, eye, lit, f.format])
	get_tree().quit()


## ONLY names visuals for a test, by number (from 1) or id.
func _asked_for(i: int) -> bool:
	var only := OS.get_environment("ONLY").split(",", false)
	return only.is_empty() or str(i + 1) in only or visuals.ids[i] in only


## Records tiny luminance films for tools/flashcheck.py. Run with --fixed-fps 60.
func _film_flashes() -> void:
	_auto = false
	Audio.source = Audio.Source.SYNTH
	ui_open = false
	menu.visible = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for i in visuals.count():
		if not _asked_for(i):
			continue
		visuals.show_visual(i)
		for f in 240:
			await get_tree().process_frame
		var film := FileAccess.open(OS.get_environment("SHOT_DIR") + "/%02d.lum" % (i + 1), FileAccess.WRITE)
		for f in 360:
			await RenderingServer.frame_post_draw
			if f % 2:
				continue
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(32, 20, Image.INTERPOLATE_TRILINEAR)
			film.store_buffer(img.get_data())
		film.close()
		print("FILM %d %s" % [i + 1, visuals.names[i]])
	get_tree().quit()


func _shoot() -> void:
	_auto = false
	Audio.source = Audio.Source.SYNTH
	ui_open = false
	menu.visible = false
	var out := ProjectSettings.globalize_path("res://").path_join("../shots")
	if OS.has_environment("SHOT_DIR"):
		out = OS.get_environment("SHOT_DIR")
	if OS.has_environment("KR_HEAD"):  # somebody who has walked away from the middle
		var v := OS.get_environment("KR_HEAD").split_floats(",")
		camera.position += Vector3(v[0], v[1], v[2])
	for pair in OS.get_environment("KR_POSE").split(",", false):  # single values of the body: head.x=0.3,right.roll=1
		Body.forced[pair.get_slice("=", 0)] = float(pair.get_slice("=", 1))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DirAccess.make_dir_recursive_absolute(out)
	for i in visuals.names.size():
		if not _asked_for(i):
			continue
		seed(i + 1)
		visuals.show_visual(i)
		while visuals.index != i or visuals._now == null:  # still warming up
			await get_tree().process_frame
		await get_tree().create_timer(float(OS.get_environment("WAIT")) if OS.has_environment("WAIT") else 2.5).timeout
		var a := Performance.get_monitor(Performance.TIME_FPS)
		await RenderingServer.frame_post_draw
		var picture := get_viewport().get_texture().get_image()
		picture.save_png("%s/%02d.png" % [out, i + 1])
		picture.resize(16, 10, Image.INTERPOLATE_TRILINEAR)
		var light := 0.0
		for at in 160:
			light = maxf(light, picture.get_pixel(at % 16, at / 16).get_luminance())
		print("SHOT %d %s fps=%d %s%s" % [i + 1, visuals.names[i], a, visuals._now.folder(), "" if light > 0.02 else "  FEHLER: fast schwarz"])
		for l in visuals._now.links:
			print("VERKNÜPFT %s: bewegt sich um %.2f%s" % [l, l.stirred, "" if l.stirred > 0.001 or not OS.has_environment("KR_BODY") else "  FEHLER: nichts tut sich"])
	get_tree().quit()


## Pulls a list with the pointer, as a pinch does; and what the hands see of themselves.
func _test_hands() -> void:
	_frozen = true
	_auto = false
	ui_open = false
	menu.visible = false
	var expect := func(what: String, good: bool, seen: Variant) -> void:
		print("HANDTEST %s: %s (%s)" % ["ok" if good else "FEHLER", what, seen])
	var clicked: Array[int] = []
	var panel := Panel3D.new()
	add_child(panel)
	panel.setup(Vector2i(600, 500))
	var rolls := ScrollContainer.new()
	var col := UI.column(4)
	for i in 40:
		var b := Button.new()
		b.text = "Titel %d" % i
		b.custom_minimum_size = Vector2(560, 54)
		b.pressed.connect(func() -> void: clicked.append(i))
		col.add_child(b)
	rolls.add_child(col)
	rolls.size = Vector2(600, 500)
	var sheet := Control.new()
	sheet.add_child(rolls)
	panel.fill(sheet)
	panel.global_position = camera.global_position + Vector3(0, -0.3, -1)
	var aim := func(way: Array) -> void:  # heights to pass through while pressing
		for n in way.size() + 4:
			var y: float = way[clampi(n - 2, 0, way.size() - 1)]
			panel.point(panel.global_transform * Vector3(0, (500.0 - y) * Panel3D.METRES, 1), Vector3.FORWARD, n >= 2 and n < way.size() + 2)
			await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout  # a new window loses and gets the focus, which costs a short press
	await aim.call([200.0, 206.0, 211.0, 204.0])
	expect.call("Klick mit unruhiger Hand", clicked == [3], clicked)
	await aim.call(range(400, 90, -10).map(func(y: int) -> float: return float(y)))
	var after := rolls.scroll_vertical
	expect.call("Ziehen schiebt die Liste und klickt nichts", clicked == [3] and after > 200 and after < 340, after)
	for n in 60:
		await get_tree().process_frame
	expect.call("sie läuft kurz nach und bleibt stehen", rolls.scroll_vertical > after and absf(panel._glide) < 400.0, rolls.scroll_vertical)
	panel._glide = 0.0
	rolls.scroll_vertical = 580
	await aim.call([200.0, 200.0, 200.0])
	expect.call("danach geht ein Klick auf das Richtige", clicked == [3, 13], clicked)
	panel.queue_free()
	# The elastic band: the hand turns by one radian within half a second and then stays.
	var v := Visual.new()
	var kept := visuals._now
	visuals._now = v
	var turned: Array[float] = []
	for n in 450:
		visuals.hold(Vector3.UP / 45.0 if n < 45 else Vector3.ZERO, 0.2 / 45.0 if n < 45 else 0.0)
		visuals._step_hands(v, 1.0 / 90.0)
		turned.append(v.grab.get_rotation_quaternion().get_angle())
	expect.call("Das Band zieht erst an", turned[9] < 0.04, "%.3f nach 0,1 s" % turned[9])
	expect.call("schwingt leicht über", turned.max() > 0.52 and turned.max() < 0.62, "%.3f" % turned.max())
	expect.call("und kommt nach dem halben Weg zur Ruhe", absf(turned[-1] - 0.5) < 0.01 and v.spin.length() < 0.01, "%.3f" % turned[-1])
	expect.call("auch beim Heranziehen", absf(v.pull - 0.3) < 0.01, "%.3f" % v.pull)
	for n in 20:
		visuals.hold(Vector3.UP / 45.0, 0.0)
		visuals._step_hands(v, 1.0 / 90.0)
	var pace := v.spin.length()
	visuals._step_hands(v, 1.0 / 90.0)
	expect.call("losgelassen läuft es von selbst weiter", v.spin.length() > pace * 0.95 and pace > 0.3, "%.2f rad/s" % pace)
	visuals._now = kept
	v.free()
	if not DisplayServer.get_name() == "headless":
		for i in 2:
			gestures.bare[i] = true
			gestures.tips[i] = camera.global_position + Vector3(0.12 * (i * 2 - 1), -0.05, -0.45)
			gestures.spots[i] = gestures.tips[i]
		gestures.shape = ["fist", "middle"]
		_glows.knows = false
		for n in 50:
			gestures._age[1] = 0.33
			await get_tree().process_frame
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/haende.png")
	get_tree().quit()


## Works through the whole menu with a controller ray, the other hand idling on the dock.
func _test_clicks() -> void:
	_frozen = true
	Audio.play_index(0)
	_place_ui()
	set_process(false)
	var done: Array[String] = []
	var note := func(what: Variant) -> void: done.append(str(what))
	for link: Array in [[menu.picked, "picked"], [menu.skipped, "skipped"], [menu.visual_picked, "visual"],
			[menu.auto_set, "auto"], [menu.offset_moved, "takt"]]:
		(link[0] as Signal).connect(func(v: Variant) -> void: note.call("%s %s" % [link[1], v]))
	for link: Array in [[menu.play_pressed, "play"], [menu.hide_pressed, "zu"], [menu.quit_pressed, "beenden"]]:
		(link[0] as Signal).connect(func() -> void: note.call(link[1]))
	menu.quit_pressed.disconnect(_ask_quit)
	var eye := camera.global_position + Vector3(0.2, -0.35, -0.2)
	var spot := func(panel: Panel3D, at: Vector2) -> Vector3:
		return panel.global_transform * (Vector3(at.x - panel._px.x * 0.5, panel._px.y - at.y, 0) * Panel3D.METRES)
	var click := func(panel: Panel3D, at: Vector2) -> void:
		for frame in 12:
			_inform()
			var use := {"active": true, "from": eye, "dir": ((spot.call(panel, at) as Vector3) - eye).normalized(),
				"pressed": frame >= 4 and frame < 8}
			var idle := {"active": true, "from": eye, "pressed": false,
				"dir": ((spot.call(menu.dock, Vector2(500, 60)) as Vector3) - eye).normalized()}
			var pair: Array[Dictionary] = [idle, use]
			_point_with(pair)
			if frame == 5 and OS.has_environment("KR_BLUR"):  # the window loses the focus in mid-click
				get_window().propagate_notification(NOTIFICATION_WM_WINDOW_FOCUS_OUT)
			await get_tree().process_frame
	var expect := func(what: String, good: bool) -> void:
		print("KLICKTEST %s: %s %s" % ["ok" if good else "FEHLER", what, done.slice(-1)])
	var wait := func() -> void:
		for i in 20:
			_inform()
			await get_tree().create_timer(0.04).timeout
	var keys := func() -> Array[Node]:
		return menu.leaf._content.find_children("*", "BaseButton", true, false).filter(func(k: Node) -> bool:
			return (k as Control).is_visible_in_tree() and (k as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE)
	await wait.call()
	var dock := menu.dock._content.find_children("*", "BaseButton", true, false).filter(func(k: Node) -> bool:
		return (k as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE)
	var middle := func(k: Control) -> Vector2: return k.get_global_rect().get_center()
	for step: Array in [[0, "skipped -1"], [1, "play"], [2, "skipped 1"]]:
		await click.call(menu.dock, middle.call(dock[step[0]]))
		expect.call(step[1], done.size() > 0 and done[-1] == step[1])
	# Visuals: every station.
	await click.call(menu.dock, middle.call(dock[4]))
	await wait.call()
	expect.call("Visuals aufgeklappt", menu.section == 1)
	if "--test-shelf" in OS.get_cmdline_user_args():
		await _test_shelf(click, wait, expect, spot, eye)
		get_tree().quit()
		return
	if "--test-lists" in OS.get_cmdline_user_args():
		await _test_lists(click, wait, keys, expect)
		get_tree().quit()
		return
	var stops: Array[Node] = keys.call()
	var hits := 0
	for i in visuals.count():
		await click.call(menu.leaf, middle.call(stops[i]))
		hits += int(done[-1] == "visual %d" % i)
	expect.call("%d von %d Stationen" % [hits, visuals.count()], hits == visuals.count())
	var before := _auto
	await click.call(menu.leaf, middle.call(stops[-1]))
	expect.call("Automatik umgeschaltet", _auto != before)
	await click.call(menu.leaf, middle.call(stops[-1]))
	# The line: out, in again, moved, into the depot, out of it, and shuffled.
	var all: Array[int] = []
	all.assign(range(visuals.count()))
	_lay_line(all.duplicate())
	var map: Menu.LoopMap = menu._sheet.find_children("*", "Control", true, false).filter(func(k: Node) -> bool: return k is Menu.LoopMap)[0]
	var on_map := func(at: Vector2) -> Vector2: return map.get_global_transform() * at
	var ring := func(i: int) -> Vector2: return on_map.call(map._at[i])
	var pull := func(i: int, to: Vector2) -> void:
		var from: Vector2 = ring.call(i)
		for frame in 40:
			_inform()
			var at: Vector2 = from.lerp(on_map.call(to), smoothstep(8.0, 28.0, frame))
			var use := {"active": true, "from": eye, "dir": ((spot.call(menu.leaf, at) as Vector3) - eye).normalized(),
				"pressed": frame >= 4 and frame < 34}
			if frame == 18 and OS.has_environment("KR_BLUR"):
				get_window().propagate_notification(NOTIFICATION_WM_WINDOW_FOCUS_OUT)
			var pair: Array[Dictionary] = [{"active": false, "from": eye, "dir": Vector3.UP, "pressed": false}, use]
			_point_with(pair)
			await get_tree().process_frame
		_inform()
		await wait.call()
	await pull.call(0, Menu.LoopMap._slot(3, all.size()))
	expect.call("Ziehen ohne \"Ändern\" verschiebt nichts", _line == all)
	await click.call(menu.leaf, middle.call(stops[-2]))
	await wait.call()
	expect.call("Ändern an, Depot sichtbar", map.changing and map.size.y > 480.0)
	await click.call(menu.leaf, ring.call(3))
	await wait.call()
	expect.call("Station 3 raus", 3 not in _line and _line.size() == all.size() - 1)
	visuals.show_visual(2)
	_inform()
	_travel(1)
	expect.call("Weiter überspringt sie", visuals.shown() == 4)
	await click.call(menu.leaf, ring.call(3))
	await wait.call()
	expect.call("Station 3 wieder drin, am Ende", _line.size() == all.size() and _line[-1] == 3)
	_lay_line(all.duplicate())
	await wait.call()
	await pull.call(0, Menu.LoopMap._slot(3, all.size()))
	expect.call("0 an Platz 3 gezogen", _line.find(0) == 3 and _line.size() == all.size())
	await pull.call(0, Vector2(500, -400))
	expect.call("Neben dem Menü losgelassen ändert nichts", _line.find(0) == 3 and not map._pulling)
	await pull.call(5, Vector2(500, Menu.LoopMap.DEPOT + 30))
	expect.call("5 ins Depot gezogen", 5 not in _line)
	await pull.call(5, Menu.LoopMap._slot(1, all.size()))
	expect.call("5 aus dem Depot an Platz 1 gezogen", _line.find(5) == 1)
	var later := Playlists.new()
	later.read(_cfg, visuals.ids, visuals.names)
	expect.call("Reihenfolge übersteht einen Neustart", later.line(visuals.ids) == _line)
	var line := _line.duplicate()
	await click.call(menu.leaf, middle.call(stops[-3]))
	var a := line.duplicate()
	var b := _line.duplicate()
	a.sort()
	b.sort()
	expect.call("Gemischt, nichts verloren", line != _line and a == b)
	_lay_line([7] as Array[int])
	await wait.call()
	await click.call(menu.leaf, ring.call(7))
	expect.call("Die letzte Station bleibt", _line == ([7] as Array[int]))
	_lay_line(all.duplicate())
	await wait.call()  # the stations glide across the key on their way
	await click.call(menu.leaf, middle.call(stops[-2]))
	await wait.call()
	expect.call("Fertig", not map.changing)
	# The catalog: every module, chosen, switched off and on, shown.
	visuals.modules.shop = "http://127.0.0.1:1/"
	menu.module_viewed.connect(func(m: Dictionary) -> void: note.call("ansehen " + m.id))
	await click.call(menu.leaf, middle.call(stops[-4]))
	await wait.call()
	var shelf: Array[Node] = keys.call()
	var gallery := menu._sheet.get_child(0) as Gallery
	expect.call("Katalog: %d Karten, ohne Server: %s" % [gallery._all.size(), menu.trouble], gallery._all.size() == visuals.count() and menu.trouble != "")
	expect.call("Katalog passt aufs Blatt: %d" % menu._sheet.get_combined_minimum_size().y, menu._sheet.get_combined_minimum_size().y <= Menu.LEAF)
	var found := 0
	for n in mini(gallery._all.size(), Gallery.PAGE):
		await click.call(menu.leaf, middle.call(shelf[n]))
		found += int(gallery.chosen == gallery._all[n].id and gallery._all[n].has("at"))
	expect.call("%d Karten gewählt" % found, found == mini(gallery._all.size(), Gallery.PAGE))
	var place := visuals.ids.find(gallery.chosen)
	await click.call(menu.leaf, middle.call(gallery._cards[0].get_parent().get_child(Gallery.PAGE + 3)))
	expect.call("Aus der Linie", place not in _line and _line.size() == all.size() - 1)
	await click.call(menu.leaf, middle.call(gallery._cards[0].get_parent().get_child(Gallery.PAGE + 3)))
	expect.call("Wieder drin", place in _line)
	_lay_line(all.duplicate())
	expect.call("Alle Bilder da", gallery._all.all(func(m: Dictionary) -> bool: return visuals.modules.picture_of(m) != null))
	await click.call(menu.leaf, middle.call(gallery._view))
	await wait.call()
	expect.call("Ansehen: %s läuft, Blatt zu" % visuals.names[place], done[-1] == "ansehen " + visuals.ids[place] and visuals.shown() == place and menu.section == -1)
	await click.call(menu.dock, middle.call(dock[4]))
	await wait.call()
	expect.call("Katalog kommt wieder, mit derselben Wahl", menu._sheet.get_child(0) is Gallery and (menu._sheet.get_child(0) as Gallery).chosen == visuals.ids[place])
	await click.call(menu.leaf, middle.call((menu._sheet.get_child(0) as Gallery).get_child(Gallery.PAGE + 4)))
	await wait.call()
	expect.call("Zurück zur Linie", menu._sheet.get_child(0) is Menu.LoopMap)
	# Music: the fields open and close, one at a time.
	await click.call(menu.dock, middle.call(dock[3]))
	await wait.call()
	var chips: Array[Node] = keys.call()
	var few := chips.size()
	await click.call(menu.leaf, middle.call(chips[0]))
	await wait.call()
	var many: Array[Node] = keys.call()
	expect.call("Radio aufgeklappt, %d Tasten" % many.size(), menu._folds[0].open and many.size() == few + Radio.STATIONS.size())
	menu.picked.disconnect(_pick)
	await click.call(menu.leaf, middle.call(many[few]))
	expect.call("ByteFM", done[-1] == 'picked { "radio": 0 }')
	await click.call(menu.leaf, middle.call(many[few + 1]))
	expect.call("rechte Spalte oben", done[-1] == 'picked { "radio": 6 }')
	menu.picked.connect(_pick)
	await click.call(menu.leaf, middle.call(many[0]))
	await wait.call()
	expect.call("alles zugeklappt", keys.call().size() == few)
	# Settings.
	await click.call(menu.dock, middle.call(dock[5]))
	await wait.call()
	var rows: Array[Node] = keys.call()
	await click.call(menu.leaf, middle.call(rows[0]))
	await wait.call()
	var offset := Audio.offset
	var ruler: Array[Node] = keys.call()
	await click.call(menu.leaf, middle.call(ruler[2]))
	expect.call("Takt +", absf(Audio.offset - offset + 0.02) < 0.001)
	await click.call(menu.leaf, middle.call(ruler[1]))
	expect.call("Takt –", absf(Audio.offset - offset) < 0.001)
	var level := visuals.level
	await click.call(menu.leaf, middle.call(ruler[3]))
	expect.call("Effektstärke %d -> %d" % [level, visuals.level], visuals.level == (level + 1) % 3)
	await click.call(menu.leaf, middle.call(ruler[3]))
	await click.call(menu.leaf, middle.call(ruler[3]))
	var traced := visuals.traced
	await click.call(menu.leaf, middle.call(ruler[4]))
	expect.call("Raytracing umgeschaltet", visuals.traced != traced and visuals._now.rays == (visuals.traced and visuals.rich))
	await click.call(menu.leaf, middle.call(ruler[4]))
	expect.call("Raytracing zurück, Stärke wie vorher", visuals.traced == traced and visuals.level == level)
	await click.call(menu.leaf, middle.call(ruler[5]))
	expect.call("Haltung: Sitzen", not _standing and not menu.standing)
	await click.call(menu.leaf, middle.call(ruler[5]))
	expect.call("Haltung: Stehen", _standing)
	await click.call(menu.leaf, middle.call(ruler[6]))
	await wait.call()
	expect.call("Steuerung passt aufs Blatt: %d von %d" % [menu._sheet.get_combined_minimum_size().y, Menu.LEAF], menu._sheet.get_combined_minimum_size().y <= Menu.LEAF)
	ruler = keys.call()
	await click.call(menu.leaf, middle.call(ruler[-2]))
	await wait.call()
	expect.call("Handgesten passen aufs Blatt: %d" % menu._sheet.get_combined_minimum_size().y, menu._sheet.get_combined_minimum_size().y <= Menu.LEAF)
	ruler = keys.call()
	gestures.uses = {"trigger": "index", "grab": "fist", "menu": "middle", "next": "clap"}
	await click.call(menu.leaf, middle.call(ruler[-2]))
	expect.call("Geste abgeschaltet, dann die nächste freie", gestures.uses.next == "")
	await click.call(menu.leaf, middle.call(ruler[-2]))
	expect.call("Ringfinger", gestures.uses.next == "ring")
	await click.call(menu.leaf, middle.call(ruler[-1]))
	expect.call("Beenden", done[-1] == "beenden")
	dock = menu.dock._content.find_children("*", "BaseButton", true, false).filter(func(k: Node) -> bool:
		return (k as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE)
	await click.call(menu.dock, middle.call(dock[5]))
	await wait.call()
	expect.call("Kapitel zu", menu.section == -1)
	await click.call(menu.dock, middle.call(dock[6]))
	await wait.call()
	expect.call("ausgeblendet", not ui_open and not menu.visible)
	_toggle_menu()
	await wait.call()
	expect.call("wieder da, nur die Leiste", menu.visible and menu.section == -1)
	get_tree().quit()


## Winds Trance through the first minutes and looks for stretches in which it goes dark.
func _test_long() -> void:
	_auto = false
	_frozen = true
	Audio.source = Audio.Source.SYNTH
	ui_open = false
	menu.visible = false
	visuals.show_visual(9)
	while not visuals.warmed_up() or visuals.index != 9 or visuals.blending():
		await get_tree().process_frame
	var bright: Array[float] = []
	var set_breath := float(OS.get_environment("KR_BREATH"))
	for i in 60:
		if OS.has_environment("KR_POISON") and i > 10:
			await RenderingServer.frame_post_draw
			var small := get_viewport().get_texture().get_image()
			small.resize(8, 8, Image.INTERPOLATE_BILINEAR)
			bright.append(small.get_pixel(1, 4).get_luminance() + small.get_pixel(6, 4).get_luminance())
			continue
		visuals._now._time = i * 4.0
		visuals._now._drift = i * 4.0 * 0.14
		visuals._now._breath = set_breath
		if i == 10 and OS.has_environment("KR_POISON"):  # one broken number, as from a bad sample
			Audio.surge = NAN
			Audio.energy = NAN
			Audio.phase = NAN
			Audio.bands[5] = NAN
			visuals._now._drift = NAN
			visuals.position.x = NAN
		for k in 2:
			await RenderingServer.frame_post_draw
		var picture := get_viewport().get_texture().get_image()
		picture.resize(32, 20, Image.INTERPOLATE_BILINEAR)
		var sum := 0.0
		for y in 20:
			for x in 32:
				sum += picture.get_pixel(x, y).get_luminance()
		bright.append(sum / 640.0)
		if OS.has_environment("SHOT_DIR") and i in [2, 8, 13, 17, 19, 21]:
			get_viewport().get_texture().get_image().save_png("%s/lang_%03d.png" % [OS.get_environment("SHOT_DIR"), i * 4])
	print("LANGTEST Trance: ", " ".join(bright.map(func(b: float) -> String: return "%.2f" % b)))
	get_tree().quit()


## Pictures of the menu in both looks.
## The tracks of Audius: played, kept, rolled in every way there is, sorted, narrowed down, searched.
func _test_shelf(click: Callable, wait: Callable, expect: Callable, spot: Callable, eye: Vector3) -> void:
	var middle := func(k: Control) -> Vector2: return k.get_global_rect().get_center()
	var picked: Array[int] = []
	menu.picked.disconnect(_pick)
	menu.picked.connect(func(what: Dictionary) -> void: picked.append(what.get("audius", -1)))
	menu.choose(0)
	await wait.call()
	audius.wake()
	menu._swing(menu._folds[1])
	await wait.call()
	var shelf: AudiusShelf = menu._sheet.find_children("*", "VBoxContainer", true, false).filter(func(k: Node) -> bool: return k is AudiusShelf)[0]
	var press := func(k: Control) -> void:
		await click.call(menu.leaf, middle.call(k))
		await wait.call()
	var pill := func(i: int) -> Control: return shelf.get_child(1).get_child(i)  # Playlist, then the genres
	var line := func(i: int) -> Control: return shelf.table._lines[shelf.table._shows.find(i)]
	var ids := func() -> Array: return audius.list.map(func(t: Dictionary) -> String: return t.id)
	var rolled := func() -> int: return shelf.table.roll.scroll_vertical
	var n := audius.list.size()
	expect.call("Audius auf, %d Titel, passt aufs Blatt: %d" % [n, menu._sheet.get_combined_minimum_size().y],
		menu._folds[1].open and n == 24 and menu._sheet.get_combined_minimum_size().y <= Menu.LEAF)
	expect.call("Titel bereinigt", audius.list[0].title == "Gezeiten" and audius.list[3].title == "Sommerset 2026")
	await press.call(line.call(1).get_child(0))
	expect.call("Zweiter Titel gewählt", picked == [1])
	# Rolling: pulled, wiped with a finger, with the stick, the arrows and the bar.
	var steer := func(from: Vector2, to: Vector2, pressed: Callable) -> void:
		for frame in 40:
			_inform()
			var at := from.lerp(to, smoothstep(8.0, 28.0, frame))
			var pair: Array[Dictionary] = [{"active": false, "from": eye, "dir": Vector3.UP, "pressed": false},
				{"active": true, "from": eye, "dir": ((spot.call(menu.leaf, at) as Vector3) - eye).normalized(), "pressed": pressed.call(frame)}]
			_point_with(pair)
			await get_tree().process_frame
	var centre: Vector2 = middle.call(shelf.table.roll) - Vector2(100, 0)
	await steer.call(centre + Vector2(0, 120), centre - Vector2(0, 120), func(f: int) -> bool: return f >= 4 and f < 34)
	expect.call("Gezogen: %d" % rolled.call(), rolled.call() > 150 and picked.size() == 1)
	await wait.call()
	shelf.table.roll.scroll_vertical = 0
	await steer.call(centre + Vector2(0, 120), centre - Vector2(0, 120), func(f: int) -> bool: return f >= 4 and f < 34 and f not in [18, 19, 20])
	expect.call("Gezogen, Kniff kurz verloren: %d, nichts gewählt" % rolled.call(), rolled.call() > 100 and picked.size() == 1)
	await wait.call()
	shelf.table.roll.scroll_vertical = 0
	menu.leaf._glide = 0.0
	menu.leaf.leave()
	for i in 20:
		menu.leaf.wheel(10.0)
		await get_tree().process_frame
	expect.call("Mit dem Stick, ohne hinzuzeigen: %d" % rolled.call(), rolled.call() == 200)
	shelf.table.roll.scroll_vertical = 0
	var side: Node = shelf.table.get_child(2)
	await press.call(side.get_child(2))
	expect.call("Pfeil blättert: %d" % rolled.call(), rolled.call() == int(5 * TrackTable.LINE))
	await press.call(line.call(8).get_child(0))
	expect.call("Der neunte Titel lässt sich wählen", picked == [1, 8])
	for i in 4:
		await press.call(side.get_child(2))
	expect.call("Bis ans Ende: %d, letzter Titel in Sicht" % rolled.call(), rolled.call() == int(shelf.table._farthest()) and line.call(23).visible)
	var bar: Rect2 = (side.get_child(1) as Control).get_global_rect()
	await click.call(menu.leaf, Vector2(bar.get_center().x, bar.position.y + 10))
	await wait.call()
	expect.call("Druck auf den Balken oben führt zum Anfang", rolled.call() == 0)
	# Sorting. The titles of the columns: title, plays, hearts, comments, tempo, length, date.
	var heads: Node = shelf._body.get_child(0).get_child(0)
	var ranks: Array = ids.call()
	shelf.table.roll.scroll_vertical = 500
	await press.call(heads.get_child(1))
	expect.call("Sortiert beginnt die Liste oben", rolled.call() == 0)
	var plays := audius.list.map(func(t: Dictionary) -> float: return t.plays)
	var falling := plays.duplicate()
	falling.sort()
	falling.reverse()
	expect.call("Nach Wiedergaben: %s zuerst" % plays[0], plays == falling and plays[0] > 70000)
	await press.call(heads.get_child(1))
	falling.reverse()
	expect.call("Umgekehrt", audius.list.map(func(t: Dictionary) -> float: return t.plays) == falling)
	await press.call(heads.get_child(1))
	expect.call("Beim dritten Mal wieder wie bei Audius", ids.call() == ranks and audius.order == "")
	await press.call(heads.get_child(0))
	expect.call("Nach Titel: %s" % audius.list[0].title, audius.list[0].title.to_lower() <= audius.list[1].title.to_lower() and audius.order == "title")
	audius.clear_view()
	audius._sift_again()
	# Filters.
	await press.call(shelf.get_child(0).get_child(1))
	expect.call("Filter offen, passen aufs Blatt", shelf.page == AudiusShelf.FILTER and shelf._body.get_child(0).get_combined_minimum_size().y <= AudiusShelf.BODY)
	var rows: Array[Node] = shelf._body.get_child(0).get_children()  # time, length, tempo, plays, hearts, comments, keys
	await press.call(rows[3].get_child(3))
	expect.call("Ab 10.000 mal gehört: %d" % audius.list.size(), audius.list.size() > 0 and audius.list.size() < n and audius.list.all(func(t: Dictionary) -> bool: return t.plays >= 10000))
	await press.call(rows[2].get_child(2))
	expect.call("Dazu ruhiges Tempo: keiner, und es wird gesagt: %s" % audius.note, audius.list.is_empty() and "Filter" in audius.note)
	await press.call(rows[2].get_child(1))
	await press.call(rows[0].get_child(3))
	expect.call("Zeitraum immer, der Filter bleibt", audius.span == "allTime" and "allTime" in audius._what and audius.sieve.size() == 1)
	await press.call(rows[6].get_child(2))
	expect.call("Zu den Titeln", shelf.page == AudiusShelf.LIST and shelf.table != null)
	await press.call(shelf.get_child(0).get_child(1))
	await press.call((shelf._body.get_child(0).get_child(6) as Node).get_child(1))
	expect.call("Zurückgesetzt", audius.list.size() == n and audius.sieve.is_empty() and audius.span == "month")
	# The plus beside a track.
	await press.call(shelf.get_child(0).get_child(1))
	for i: int in [4, 1]:
		await press.call(line.call(i).get_child(1))
	expect.call("Zwei Titel in die Playlist: %s" % [playlists.now.tracks], playlists.now.tracks == ([ranks[4], ranks[1]] as Array[String]) and playlists.now.music == Playlists.TRACKS)
	await press.call(pill.call(0))
	expect.call("Fach Playlist, in dieser Reihenfolge", audius.shelf == Audius.KEPT and ids.call() == Array(playlists.now.tracks))
	await press.call(line.call(0).get_child(1))
	expect.call("Einer raus, bleibt zum Zurücklegen stehen", playlists.now.tracks.size() == 1 and audius.list.size() == 2)
	await press.call(line.call(0).get_child(1))
	expect.call("Wieder drin", playlists.now.tracks.size() == 2)
	for i in 2:
		await press.call(line.call(i).get_child(1))
	expect.call("Ohne Titel wieder freie Musik", playlists.now.music == Playlists.FREE)
	await press.call(pill.call(0))
	expect.call("Leeres Fach sagt, was zu tun ist", audius.list.is_empty() and "Plus" in audius.note)
	await press.call(pill.call(2))
	expect.call("Techno", audius.shelf == 1 and audius.list.size() == n)
	# Searching.
	audius.words = "alt"
	await press.call(shelf.get_child(0).get_child(0))
	var key := func(word: String) -> Control:
		return shelf._body.find_children("*", "BaseButton", true, false).filter(func(k: Node) -> bool: return k.has_meta("text") and k.get_meta("text") == word)[0]
	for word: String in ["ü", "y", "q", "Löschen"]:
		await press.call(key.call(word))
	expect.call("Getippt und gelöscht, die alte Suche ist weg: %s" % audius.words, audius.words == "üy")
	await press.call(key.call("Suchen"))
	expect.call("Gesucht: %s" % audius._what, audius.shelf == -1 and shelf.page == AudiusShelf.LIST and "relevant" in audius._what)
	await press.call(shelf._body.get_child(0).get_child(0).get_child(2))
	expect.call("Nach Herzen: Audius sucht nach Beliebtheit", "popular" in audius._what and audius.list[0].hearts == 622.0)
	_ask_music()
	expect.call("Für die Playlist gelten Filter und Reihenfolge nicht", audius.order == "" and audius.sieve.is_empty())


## Playlists: a new one, its page, its name, switching, music, and what is left after a restart.
func _test_lists(click: Callable, wait: Callable, keys: Callable, expect: Callable) -> void:
	var all: Array[int] = []
	all.assign(range(visuals.count()))
	var middle := func(k: Control) -> Vector2: return k.get_global_rect().get_center()
	var tabs := func() -> Array[Node]:
		return menu._sheet.get_child(0).get_children().filter(func(k: Node) -> bool: return k is HBoxContainer)[0].get_children()
	var tab := func(i: int) -> void:
		await click.call(menu.leaf, middle.call((tabs.call() as Array)[i]))
		await wait.call()
	var press := func(at: int) -> void:
		await click.call(menu.leaf, middle.call((keys.call() as Array)[at]))
		await wait.call()
	var page := func() -> PlaylistPage: return menu._sheet.get_child(0) as PlaylistPage
	var file := ConfigFile.new()  # an old one, with names, as it was until the end of 2026
	file.set_value("visuals", "strecke", [visuals.names[3], visuals.ids[1]])
	file.set_value("visuals", "aus", [visuals.ids[0], visuals.names[5]])
	var lists := Playlists.new()
	lists.read(file, visuals.ids, visuals.names)
	var old := lists.line(visuals.ids)
	expect.call("Alte Linie übernommen: %s" % [old], lists.all.size() == 1 and old.slice(0, 2) == ([3, 1] as Array[int])
		and 0 not in old and 5 not in old and old.size() == visuals.count() - 2)
	file.set_value("playlists", "alle", [{"name": 7, "line": "x", "music": "Polka"}, 3, {"line": [visuals.ids[2], "gibt.es.nicht", 4]}])
	file.set_value("playlists", "jetzt", 99)
	lists.read(file, visuals.ids, visuals.names)
	expect.call("Verdorbene Einträge stören nicht", lists.all.size() == 2 and lists.at == 1 and lists.line(visuals.ids) == ([2] as Array[int])
		and lists.all[0].music == Playlists.FREE and lists.all[0].name == "7")
	_lay_line([4, 2, 6, 1] as Array[int])
	visuals.show_visual(2)
	await wait.call()
	await tab.call(1)
	expect.call("Neue Playlist, ihre Seite ist offen", playlists.all.size() == 2 and playlists.at == 1 and page.call() != null)
	expect.call("Sie beginnt als Kopie, das Visual bleibt", _line == ([4, 2, 6, 1] as Array[int]) and visuals.shown() == 2)
	# Keys of the page: name, delete, line; order 3 4; next 5 6 7; music 8 9 10.
	await press.call(0)
	var key := func(word: String) -> Control:
		return (keys.call() as Array).filter(func(k: Node) -> bool: return k.has_meta("text") and k.get_meta("text") == word)[0]
	for i in 10:
		await click.call(menu.leaf, middle.call(key.call("Löschen")))
	expect.call("Name gelöscht", playlists.now.name == "")
	for ch in "tee":
		await click.call(menu.leaf, middle.call(key.call(ch)))
	expect.call("Neuer Name %s" % playlists.now.name, playlists.now.name == "tee")
	await press.call(0)
	expect.call("Tastatur wieder zu", not page.call()._naming.open)
	expect.call("Seite passt aufs Blatt: %d" % menu._sheet.get_combined_minimum_size().y, menu._sheet.get_combined_minimum_size().y <= Menu.LEAF)
	await press.call(4)
	var mixed := _order.duplicate()
	mixed.sort()
	expect.call("Zufällig: Folge %s, die Linie bleibt" % [_order], playlists.now.shuffle and _order[0] == 2 and mixed == [1, 2, 4, 6] and _line == ([4, 2, 6, 1] as Array[int]))
	var seen := {}
	for i in _line.size():
		seen[visuals.shown()] = true
		var before := visuals.shown()
		_travel(1)
		if visuals.shown() == before:
			seen.clear()
	expect.call("Eine Runde zeigt jedes einmal", seen.size() == _line.size())
	await press.call(3)
	expect.call("Wieder wie auf der Linie", not playlists.now.shuffle and _order == _line)
	await press.call(5)
	expect.call("Von Hand", not _auto)
	await press.call(7)
	expect.call("Mit jedem Titel, schaltet die Automatik ein", _auto and playlists.now.by_track)
	visuals.show_visual(2)
	audius.current = {"id": "eins"}
	_heard = ""
	_listen_for_next()
	_auto_clock = AUTO_SECONDS + 1.0
	expect.call("Derselbe Titel: kein Wechsel, auch nach langer Zeit", not _time_is_up())
	audius.current = {"id": "zwei"}
	_listen_for_next()
	expect.call("Nächster Titel: Wechsel", _time_is_up())
	_travel(1)
	_listen_for_next()
	expect.call("Nur einmal", not _time_is_up())
	audius.current = {}
	_listen_for_next()
	_auto_clock = AUTO_SECONDS + 1.0
	expect.call("Ohne Titel geht es nach der Zeit", visuals.ended() != null or _time_is_up() or _heard != "")
	await press.call(6)
	expect.call("Nach Zeit", _auto and not playlists.now.by_track)
	await press.call(5)
	# Music of its own.
	await press.call(9)
	expect.call("Genre %s läuft: %s" % [playlists.now.music, audius.current.get("title")], playlists.now.music == "Charts" and audius.shelf == 0 and not audius.current.is_empty())
	await press.call(12)
	expect.call("Techno", playlists.now.music == "Techno" and audius.shelf == 1 and audius._queue.size() == 24)
	var ids := audius.list.map(func(t: Dictionary) -> String: return t.id)
	await press.call(10)
	expect.call("Feste Titel, noch keine: die Musik läuft weiter", playlists.now.music == Playlists.TRACKS and not audius.current.is_empty())
	_keep_track(ids[5])
	_keep_track(ids[2])
	await press.call(2)
	expect.call("Zur Linie", menu._sheet.get_child(0) is Menu.LoopMap)
	await tab.call(0)
	expect.call("Erste Playlist läuft mit ihrem ersten Visual", playlists.at == 0 and visuals.shown() == _line[0])
	_lay_line(all.duplicate())
	expect.call("Die Linien sind getrennt", playlists.all[1].line.size() == 4)
	await wait.call()  # without the depot the page is lower
	await tab.call(1)
	expect.call("Zweite: Visual %d, ihr erster Titel" % visuals.shown(), playlists.at == 1 and visuals.shown() == 4 and audius.current.get("id") == ids[5])
	audius.step(1)
	expect.call("Dann ihr zweiter", audius.current.id == ids[2])
	audius.step(1)
	expect.call("Und wieder von vorn", audius.current.id == ids[5])
	var text := _cfg.encode_to_text()
	var back := ConfigFile.new()
	expect.call("Datei lesbar", back.parse(text) == OK)
	lists.read(back, visuals.ids, visuals.names)
	expect.call("Übersteht einen Neustart", lists.all == playlists.all and lists.at == 1)
	expect.call("Von den Titeln stehen nur die Nummern darin", audius.list.all(func(t: Dictionary) -> bool: return t.title not in text and t.artist not in text))
	# Deleting asks first.
	await tab.call(1)
	expect.call("Zweiter Druck öffnet ihre Seite", page.call() != null)
	await press.call(1)
	expect.call("Löschen fragt nach", playlists.all.size() == 2)
	await press.call(1)
	expect.call("Gelöscht, die erste läuft", playlists.all.size() == 1 and playlists.at == 0 and _line == all and menu._sheet.get_child(0) is Menu.LoopMap)
	for i in Playlists.MOST + 1:
		menu.list_added.emit()
	menu.show_page(Menu.LINE)
	await wait.call()
	for p in playlists.all.slice(1):
		p.name = "MMMMMMMMMMMMMMMMMM"
	menu.show_page(Menu.LINE)
	await wait.call()
	expect.call("%d Playlists, mehr nicht, alle auf dem Blatt" % playlists.all.size(), playlists.all.size() == Playlists.MOST
		and (tabs.call() as Array).size() == Playlists.MOST and ((tabs.call() as Array)[-1] as Control).get_global_rect().end.x <= (menu._sheet.get_child(0) as Control).get_global_rect().end.x + 1.0)
	while playlists.all.size() > 1:
		playlists.at = playlists.all.size() - 1
		menu.list_removed.emit()
	audius.leave()
	audius.shelf = 0
	audius.list = []
	_lay_line(all.duplicate())
	menu.show_page(Menu.LINE)
	await wait.call()


func _test_ui() -> void:
	_frozen = true
	_auto = false
	Audio.play_index(0)
	camera.fov = 58.0
	if OS.has_environment("KR_POSE"):  # pitch, yaw, roll of the head, seen as wide as in the headset
		var pose := OS.get_environment("KR_POSE").split_floats(",")
		camera.rotation_degrees = Vector3(pose[0], pose[1], pose[2])
		camera.fov = 96.0
	_place_ui()
	if not OS.has_environment("KR_POSE"):
		camera.rotation.x = -0.06
	visuals.show_visual(1)
	var snap := func(n: String) -> void:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/ui_%s.png" % [OS.get_environment("SHOT_DIR"), n])
	await get_tree().create_timer(4.0).timeout
	await get_tree().create_timer(0.8).timeout
	await snap.call("0_leiste")
	for section in 3:
		menu.choose(section)
		if section == 1:
			visuals.show_visual(4)
		await get_tree().create_timer(0.16).timeout
		if section == 1 and OS.has_environment("KR_LINE"):  # three taken out, then being changed
			await get_tree().create_timer(0.9).timeout
			await snap.call("linie")
			_lay_line([10, 4, 11, 1, 6, 5, 3, 7, 9] as Array[int])
			await get_tree().create_timer(1.2).timeout
			await snap.call("linie_kurz")
			(menu._sheet.find_children("*", "Control", true, false).filter(func(k: Node) -> bool: return k is Menu.LoopMap)[0] as Menu.LoopMap)._change()
		if section == 0:
			await snap.call("auf")
		await get_tree().create_timer(0.9).timeout
		if section != 1:
			await snap.call("%d_zu" % (section + 1))
			menu._swing(menu._folds[0])
			await get_tree().create_timer(0.8).timeout
		await snap.call("%d_offen" % (section + 1))
		if section == 1:
			menu.show_page(Menu.CATALOG)
			await get_tree().create_timer(1.6).timeout
			await snap.call("katalog")
			for name: String in ["Kopfkino", "Ruhig ausklingen", "Nur Kugeln"]:
				playlists.add(visuals.ids)
				playlists.now.name = name
			playlists.at = 1
			menu.show_page(Menu.LINE)
			await get_tree().create_timer(1.2).timeout
			await snap.call("listen")
			menu.show_page(Menu.LIST)
			await get_tree().create_timer(0.8).timeout
			await snap.call("playlist")
			playlists.now.merge({"music": "Techno", "shuffle": true}, true)
			await get_tree().create_timer(0.8).timeout
			await snap.call("playlist_genre")
			playlists.now.merge({"music": Playlists.TRACKS, "tracks": ["a", "b", "c"], "by_track": true}, true)
			(menu._sheet.get_child(0) as PlaylistPage)._name()
			await get_tree().create_timer(0.8).timeout
			await snap.call("playlist_name")
			(menu._sheet.get_child(0) as PlaylistPage)._name_done()
			await get_tree().create_timer(0.8).timeout
			await snap.call("playlist_titel")
			menu.show_page(Menu.LINE)
		if section == 0:
			Audio.current = -1
			audius.wake()
			menu._swing(menu._folds[1])
			var until := Time.get_ticks_msec() + 8000
			while audius.note != "" and Time.get_ticks_msec() < until:
				await get_tree().process_frame
			audius.current = audius.list[2] if audius.list.size() > 2 else {}
			if audius.list.size() > 4:
				playlists.now.tracks.assign([audius.list[1].id, audius.list[4].id])
			await get_tree().create_timer(0.8).timeout
			_inform()
			await snap.call("1_audius")
			audius.words = "Progressive"
			var shelf := (menu._sheet.find_children("*", "Control", true, false).filter(func(k: Node) -> bool: return k is AudiusShelf)[0] as AudiusShelf)
			audius.sort_by("plays")
			shelf.table.turn(3.0)
			await get_tree().create_timer(0.8).timeout
			await snap.call("1_sortiert")
			audius.narrow("bpm", 3)
			audius.narrow("plays", 1)
			shelf.turn(AudiusShelf.FILTER)
			await get_tree().create_timer(0.8).timeout
			await snap.call("1_filter")
			audius.clear_view()
			shelf.turn(AudiusShelf.SEARCH)
			await get_tree().create_timer(0.4).timeout
			await snap.call("1_suche")
			audius.current = {}
	menu._swing(menu._folds[0])
	await get_tree().create_timer(0.8).timeout
	await snap.call("4_takt")
	menu._swing(menu._folds[1])
	await get_tree().create_timer(0.8).timeout
	await snap.call("5_steuerung")
	menu.choose(2)
	await get_tree().create_timer(0.5).timeout
	get_tree().quit()

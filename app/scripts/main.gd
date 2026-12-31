class_name Main
extends Node3D
## Wires headset, controllers, menu and visuals together. Without a headset the menu lies flat in
## the window (desk.gd) and the mouse takes the place of the hands (mouse_hand.gd).

const HEIGHT := 1.6
const MENU_SECONDS := 6.0
const CONFIG := "user://klangrausch.cfg"
const EDGES_IN_HEADSET := false  # smoothing of Visual.edges, not yet tried with two eyes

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
var tour := Tour.new()
var director := Director.new()
var last := LastTime.new()
var own: OwnMusic  # in the window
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
var figure := Figure.new()  # the listener's own body
var _skeletons: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]  # joints of the hands
var _credit := Credit.new()  # in the headset
var _pulse := Pulse.new()
var _groove := Groove.new()
var _standing := true  # 6 DOF: the visuals stay in the room
var _was_at := Vector3.ZERO  # the head, a frame ago
var _walking := 0.0  # above 0 the visuals come along, see _walks
var _steady := 0.0  # seconds since the headset is on and the room is set
var _poke: Array[int] = [0, 0]  # see Panel3D.poke
var _beams: Array[Steady] = [Steady.new(), Steady.new()]
var _genre := 0  # the one last looked at on Audius
var _menu_idle := 0.0
var _lead := 1
var _was_pressed: Array[bool] = [false, false]
var _hold := 0.0
var _hold_armed := false
var _grip: Array[bool] = [false, false]
var _unseen: Array[float] = [9.0, 9.0]  # seconds since that hand was last tracked
var _grip_wait := -1.0  # time since a single squeeze, or -1
var _grip_hand := 0
var _held := -1  # the hand whose grip holds on to the visual
var _held_from := Transform3D()
var _held_last := Transform3D()
var _steered := 0
var _since_grab := 9.0  # seconds since a grip last held something
var _quit_asked := 0
var _curtain: Curtain  # while it falls
var _notice: Notice  # before the very first picture
var desk: Desk  # in the window
var mouse: MouseHand  # there too
const LIGHT: Array[float] = [1.0, 0.65, 0.4]  # for eyes that everything is too bright for
const NO_HEADSET := "Keine VR-Brille gefunden. Verbinde sie mit SteamVR und versuch es noch einmal"

var _air := Environment.new()
var _intro: Intro  # while the opening runs
var twin: SideBySide  # a picture for each eye, in the window
var _thrift := Thrift.new()
## Makes many pixels of fewer without going soft. A Mac has a way of its own, which costs it least.
var _enlarger := Viewport.SCALING_3D_MODE_BILINEAR if RenderingServer.get_current_rendering_method() != "forward_plus" \
	else Viewport.SCALING_3D_MODE_METALFX_SPATIAL if OS.get_name() == "macOS" else Viewport.SCALING_3D_MODE_FSR
var _intro_held := true  # a button held since before does not skip it
var _off_head := OffHead.new()
var _low := false  # the music was turned down for that, and comes up again once it is heard


func _ready() -> void:
	add_child(origin)
	origin.add_child(camera)
	camera.near = 0.05
	camera.far = 250.0
	var env := WorldEnvironment.new()
	env.environment = _air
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
	visuals.appeared.connect(func(info: Dictionary) -> void:
		if _frozen:  # pictures and tests
			return
		if desk:
			desk.credit(Licence.lines(info))
		else:
			_credit.say(Licence.lines(info)))
	add_child(radio)
	add_child(audius)
	add_child(last)
	if _cfg.load(CONFIG) != OK:
		_cfg.set_value("musik", "genre", "Trance")  # for somebody new rather this than the charts
	last.read(_cfg)
	xr = XRServer.find_interface("OpenXR")
	if xr and not xr.is_initialized():
		xr = null
	Audio.offset = _cfg.get_value("takt", _offset_key(), _cfg.get_value("takt", "versatz", 0.0) if xr else 0.0)  # the latter from before 0.3
	_auto = _cfg.get_value("visuals", "auto", true)
	playlists.read(_cfg, visuals.ids, visuals.names)
	director.pace = _cfg.get_value("visuals", "dauer", director.pace)
	menu.pace = director.pace
	tour.mood = func(i: int) -> String: return str(visuals.modules.info(visuals.ids[i]).get("mood", ""))
	tour.gone = func(i: int) -> bool: return Modules.expired(visuals.modules.info(visuals.ids[i]))
	_line = playlists.line(visuals.ids)
	tour.lay(_line, playlists.now.shuffle)
	_genre = maxi(Playlists.genre(last.genre if last.track != "" and last.genre != "" else _cfg.get_value("musik", "genre", "")), 0)
	audius.changed.connect(_note_genre)
	gestures.read(_cfg)
	_glows.knows.assign(_cfg.get_value("gesten", "kann", []))
	for old: Array in [["gekonnt", "hand menu"], ["taste gekonnt", "button menu"]]:  # until 0.2.0
		if _cfg.get_value("gesten", old[0], false) == true and old[1] not in _glows.knows:
			_glows.knows.append(old[1])
	_glows.learned.connect(func(_what: String) -> void: _keep("gesten", "kann", _glows.knows))
	_pulse.level = clampi(_cfg.get_value("haende", "puls", 1), 0, 2)
	menu.knock = _pulse.level
	Visual.gentle = _cfg.get_value("fahrt", "ruhig", false) == true
	_dim(clampi(_cfg.get_value("grafik", "licht", 0), 0, LIGHT.size() - 1))
	add_child(_glows)
	figure.level = clampi(_cfg.get_value("koerper", "zeigen", Figure.HANDS), 0, Figure.WHOLE)
	menu.figure = figure.level
	add_child(figure)
	add_child(_credit)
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
	menu.flat = _at_desk()
	ui_root.add_child(menu)
	_make_hands()
	_wire_menu()
	if menu.flat:
		_sit_down()
	Audio.track_changed.connect(func(t: String) -> void: _track_title = t)

	# In the headset a long frame is worse than a wait.
	visuals.all_first = xr != null or OS.has_environment("KR_ALL_FIRST")
	_show_progress()
	visuals.delayed.connect(func(what: String) -> void:
		if desk:
			desk.tell("%s wird noch vorbereitet. So lange dauert das nur beim ersten Start" % what))
	if xr:
		get_viewport().use_xr = true
		visuals.worn = true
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
			if xr.has_signal(event):  # the first one also comes when the headset is taken off
				xr.connect(event, (_log_event if event == "session_stopping" else _quit.bind(true)).bind("SteamVR meldet " + event))
	else:
		camera.position.y = HEIGHT
		_place_ui()
		if desk:
			menu.depth = clampi(_cfg.get_value("fenster", "tiefe", 2), 1, SideBySide.DEPTHS.size() - 1)
			_show_twin(OS.has_environment("KR_SBS") or _cfg.get_value("fenster", "zwei_bilder", false) == true and (SideBySide.screen() >= 0 or _cfg.get_value("fenster", "auf_brille", false) != true))
	if OS.get_name() == "Android":
		get_tree().on_request_permissions_result.connect(
			func(_p: String, _g: bool) -> void: Audio.scan())
		OS.request_permission("android.permission.READ_MEDIA_AUDIO")
	Audio.scan()
	var shots := OS.get_cmdline_user_args()
	get_tree().auto_accept_quit = not shots.is_empty()  # see _notification
	var brought := Handover.take() if shots.is_empty() else {}
	# A player is opened several times a day, so in the window it comes only once.
	var opening := shots.is_empty() and brought.is_empty() and Intro.wanted(desk != null and _cfg.get_value("fenster", "intro", false) == true)
	if brought.get("titel") is Array and Audius.available():
		audius.browse_kept(brought.titel)
	elif shots.is_empty() and Audius.available():
		_ask_music()  # so that the list is there when the opening ends
		last.look_up()
	if shots.is_empty():
		OnWindows.register()
	var warned: bool = opening and not _cfg.get_value("hinweis", "gelesen", false)
	if warned:
		await _forewarn()
	if not opening and not "--test-intro" in shots and not "--test-opening" in shots and not "--test-stereo" in shots:
		if shots.is_empty():
			_last_visual()
		else:
			_first_visual()
	if _run_test(shots):
		pass
	elif not brought.is_empty():
		if xr:
			_put_menu_away()
			while not visuals.begun():
				await get_tree().process_frame
			_go_on(brought)
			_offer_menu()
		else:
			_go_on(brought)
			desk.tell(NO_HEADSET)
	elif opening:
		_open(warned)
	elif shots.is_empty():
		while not visuals.begun() and not (desk and desk.away):  # until then it would stutter
			await get_tree().process_frame
		_first_music()
		if desk and OS.get_name() == "Windows" and not "--fenster" in OS.get_cmdline_args():
			desk.tell(NO_HEADSET)
		if xr:
			_put_menu_away()
			_offer_menu()
	else:
		Audio.play_index(0)


## Without a headset. Tests of the menu in space say no.
func _at_desk() -> bool:
	return xr == null and OS.get_name() != "Android"


## For display glasses and 3D televisions, see side_by_side.gd.
func _show_twin(on: bool) -> void:
	if on == (twin != null):
		return
	if on:
		twin = SideBySide.new(camera)
		add_child(twin)
		desk.wear(twin)
	else:
		desk.wear(null, self)
		twin.queue_free()
		twin = null
	_set_depth(menu.depth)
	_last_look = -1.0


func _set_depth(i: int) -> void:
	menu.depth = i
	menu.twin = twin != null
	if twin:
		twin.depth = SideBySide.DEPTHS[i]


## By key or in the settings. Not at once: the input that asks for it is still on its way through the desk.
## If it was on glasses, it goes when they are gone, and comes back with them.
func _ask_twin(on: bool, depth := menu.depth) -> void:
	_keep("fenster", "auf_brille", on and SideBySide.screen() >= 0)
	_show_twin.call_deferred(on)
	_set_depth.call_deferred(depth)
	_keep("fenster", "zwei_bilder", on)
	_keep("fenster", "tiefe", depth)


func _follow_glasses() -> void:
	if _cfg.get_value("fenster", "zwei_bilder", false) == true and _cfg.get_value("fenster", "auf_brille", false) == true:
		_show_twin(SideBySide.screen() >= 0)


## Whatever draws the visual at the moment.
func _views() -> Array[Viewport]:
	return [twin.eyes[0], twin.eyes[1]] if twin else [get_viewport()]


## Sound and picture are apart by another time in the headset than on a screen with loudspeakers.
func _offset_key() -> String:
	return "versatz_brille" if xr else "versatz_fenster"


func _sit_down() -> void:
	ui_open = false  # that is the menu in space
	desk = Desk.new()
	mouse = desk.mouse
	mouse.camera = camera
	mouse.hands = hands
	mouse.height = HEIGHT
	mouse.pulled.connect(func(nearer: float) -> void:
		if not (visuals.holding(0) or visuals.holding(1)):
			visuals.hold(Vector3.ZERO, nearer))
	add_child(desk)
	var saved := {}
	if _cfg.has_section("fenster"):
		for key in _cfg.get_section_keys("fenster"):
			saved[key] = _cfg.get_value("fenster", key)
	desk.open(menu, saved)
	desk.kept.connect(func(key: String, value: Variant) -> void: _keep("fenster", key, value))
	desk.travelled.connect(_travel)
	desk.twin_asked.connect(_ask_twin)
	var glance := Timer.new()
	glance.wait_time = 1.0
	glance.autostart = true
	glance.timeout.connect(_follow_glasses)
	add_child(glance)
	menu.twin_asked.connect(_ask_twin)
	own = OwnMusic.new()
	if _frozen:
		own.note = ""
	add_child(own)
	own.read(_cfg)
	own.kept.connect(func(key: String, value: Variant) -> void: _keep(OwnMusic.SECTION, key, value))
	menu.own = own
	desk.brought.connect(_bring)
	own.told.connect(desk.tell)
	Audio.own_failed.connect(func(path: String) -> void: own.tell("Nicht abspielbar: " + own.about(path).title))
	desk.put_away.connect(func(on: bool) -> void:  # the music goes on, and nobody sees the rest
		visuals.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
		RenderingServer.render_loop_enabled = not on
		Engine.max_fps = 30 if on else 0)


## Files and folders for the window: the first one is heard at once, unless one of them is playing
## already. During the notice and before the opening they only become what is heard after it.
func _bring(paths: PackedStringArray) -> void:
	var shop := visuals.modules.workshop
	paths = shop.bring(paths)
	if not shop.offered.is_empty() or shop.word != "":
		_ask_for_modules()
	if paths.is_empty():
		return
	var first := await own.take(paths)
	if menu.section == 0:
		menu.open_shelf(OwnShelf)
	if first < 0:
		return
	if _notice or _intro and not _intro.visible:
		last.file = Audio.own[first]
		last.place = 0.0
		return
	if _intro:
		_intro.skip()
	elif Audio.own_current >= 0 and (Audio.sounding() or Audio.seeking()):
		return
	_pick({"own": first})


## A module is a program, so it comes only after a question. That stands on the page of one's own modules.
func _ask_for_modules() -> void:
	while _notice:
		await get_tree().process_frame
	if _intro:
		_intro.skip()
	while _intro:
		await get_tree().process_frame
	menu.open_page(Menu.OWN)


## Into the headset, with the same music and the same visual.
func _change_over() -> void:
	var with := {"visual": visuals.ids[maxi(visuals.shown(), 0)], "stelle": Audio.where()}
	if radio.current >= 0:
		with.sender = radio.current
	elif not audius.current.is_empty():
		with.titel = audius.coming()  # only numbers, more of Audius may not be kept
	visuals.modules.workshop.rest()  # the next one may look before this one is gone
	if Handover.leave(with):
		_quit("Weiter in der Brille")


## What the window handed over.
func _go_on(brought: Dictionary) -> void:
	if brought.get("visual") in visuals.ids:
		visuals.show_visual(visuals.ids.find(brought.visual))
	if brought.has("sender"):
		radio.play(int(brought.sender))
		return
	var until := Time.get_ticks_msec() + 8000
	while audius.note == "Lädt …" and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	if _has_music():
		return  # somebody was quicker
	if brought.has("titel") and not audius.list.is_empty():
		audius.play(0, false, brought.get("stelle", 0.0))
	else:
		_first_music()


## The opening hands over to this one, whatever was on before.
func _first_visual() -> void:
	visuals.show_visual(maxi(visuals.ids.find("supernova"), 0))


func _last_visual() -> void:
	var i := visuals.ids.find(last.visual)
	visuals.show_visual(i if i >= 0 and not tour.gone.call(i) else tour.first())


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
## was quicker and chose or looked for something else. `again`: first the track of last time.
func _play_asked(again := false) -> bool:
	var p := playlists.now
	var picks := _picks
	var shelf := audius.shelf
	var until := Time.get_ticks_msec() + 8000
	while (audius.note == "Lädt …" or (again and last.asking)) and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	if _picks != picks or audius.shelf != shelf or not is_same(p, playlists.now):
		return true
	var known := last.find_in(audius.list) if again else -1
	if audius.list.is_empty():
		return false
	var mixed: bool = p.shuffle or shelf != Audius.KEPT
	radio.leave()
	audius.play(known if known >= 0 else _any_song() if mixed else 0, mixed, last.place if known >= 0 and last.file == "" else 0.0)
	last.genre = Audius.SHELVES[shelf][0] if shelf >= 0 else ""
	_heard = audius.current.id  # this one belongs to the visual that is on
	return true


## To begin with, no set of two hours, and in Trance or Techno nothing that has slipped in there from hip-hop.
func _any_song() -> int:
	var fast: bool = audius.shelf >= 0 and Audius.SHELVES[audius.shelf][0] in ["Trance", "Techno"]
	var fit := range(audius.list.size()).filter(func(i: int) -> bool:
		var t := audius.list[i]
		return t.seconds >= 150 and t.seconds <= 720 and (not fast or t.bpm >= 118.0))
	return randi() % audius.list.size() if fit.is_empty() else fit.pick_random()


## Whether somebody has chosen some.
func _has_music() -> bool:
	return radio.current >= 0 or not audius.current.is_empty() or Audio.current >= 0 or Audio.own_current >= 0


## What was on last time. Without the net or ffmpeg the built-in track. While the opening runs it
## only loads.
func _first_music() -> void:
	if _has_music() or own and Audio.play_own(Audio.own.find(last.file), last.place):
		return
	var station := Radio.STATIONS.find_custom(func(s: Array) -> bool: return s[0] == last.station)
	if station >= 0 and Radio.available():
		_pick({"radio": station})
	elif not Audius.available() or not await _play_asked(true):
		if Audio.deck.held:
			await Audio.opening_over
		if not _has_music():
			Audio.play_index(0)


func _note_genre() -> void:
	if audius.shelf >= 0 and audius.shelf != _genre:
		_genre = audius.shelf
		_keep("musik", "genre", Audius.SHELVES[_genre][0])


func _forewarn(worn := xr != null) -> void:
	_put_menu_away()
	if desk:
		desk.asks = true
	_notice = Notice.new(worn)
	_notice.touched.connect(menu.touched.emit)
	(twin.stage if twin else ui_root).add_child(_notice)
	var calm: bool = await _notice.answered
	await get_tree().process_frame  # until the pointer is done with it
	menu.gentle_set.emit(calm)
	if calm:
		menu.dimmed.emit(1)
		if playlists.calm() >= 0:
			playlists.at = playlists.calm()
			_take_list()
			last.forget_music()
			if Audius.available():
				_ask_music()
	_keep("hinweis", "gelesen", true)
	_log_event("Hinweis gelesen, ruhige Fahrt: %s" % calm)
	_notice.queue_free()
	_notice = null
	if desk:
		desk.asks = false
	for i in 2:
		rays[i].visible = false
		dots[i].visible = false


## The opening, once everything is loaded and the headset is on somebody's head. SteamVR
## covers the first seconds with its own loading picture, so it has to be in front for a while,
## unless somebody is known to be `there`.
func _open(there := false) -> void:
	_put_menu_away()
	_intro = Intro.new(visuals.rich)
	_intro.visible = false
	_intro.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_intro)
	visuals.resting = desk != null  # the others come after it
	var patience := Time.get_ticks_msec() + 20000
	var since := Time.get_ticks_msec() - (4000 if there else 0)
	while not (visuals.warmed_up() if xr else visuals.is_ready(0)) or (xr and Time.get_ticks_msec() - since < 4000):
		if xr and not (_placed and _watched()) and (Time.get_ticks_msec() < patience or _taken_off()):
			since = Time.get_ticks_msec()
		await get_tree().process_frame
	_log_event("Intro beginnt")
	_intro.handover.connect(_first_visual)
	_intro.over.connect(func() -> void:
		_log_event("Intro zu Ende")
		_intro.queue_free()
		_intro = null
		visuals.resting = false
		_auto_clock = 0.0
		if desk:
			desk.visible = true
			_keep("fenster", "intro", true)
		else:
			_offer_menu())
	_intro.global_transform = Transform3D(_intro_facing(), camera.global_position)
	_intro.visible = true
	_intro.process_mode = Node.PROCESS_MODE_INHERIT
	_intro.begin(true)
	_first_music()


## While it is dark because the visuals get ready, see Visuals._get_ready(). Otherwise one would think
## that it hangs. This takes long only at the first start of a new version, or with another graphics card.
func _show_progress() -> void:
	var here := "%s %d" % [RenderingServer.get_video_adapter_name(), FileAccess.get_modified_time(OS.get_executable_path())]
	var patience := 5000 if _cfg.get_value("grafik", "bereit", "") == here else 0
	var text := Label3D.new()
	text.font = Look.now.text
	text.font_size = 48
	text.outline_size = 0
	text.pixel_size = 0.0016
	text.position = Vector3(0, -0.1, -2.0)
	text.modulate = Color(1, 1, 1, 0.8)
	text.no_depth_test = true
	camera.add_child(text)
	while not (visuals.warmed_up() if visuals.all_first else visuals.ready_count() > 0):
		if Time.get_ticks_msec() >= patience:
			text.text = "Die Grafik wird vorbereitet%s\nSo lange dauert das nur beim ersten Start" % (", %d von %d" % [visuals.ready_count(), visuals.count()] if visuals.all_first else "")
		await get_tree().process_frame
	text.queue_free()
	while not visuals.warmed_up():
		await get_tree().process_frame
	_keep("grafik", "bereit", here)


func _put_menu_away() -> void:
	if desk:
		desk.visible = false
		return
	ui_open = false
	menu.appear(false)
	menu.visible = false


## Nothing gets between the listener and the first pictures. Only if no music comes, the menu offers some.
func _offer_menu(patience := 20.0) -> void:
	while patience > 0.0:
		await get_tree().process_frame
		patience -= get_process_delta_time()
		if ui_open or Audio.where() > 0.0:
			return
	_log_event("Menü geöffnet, weil keine Musik kommt")
	_toggle_menu()


func _watched() -> bool:
	return xr.get_session_state() == OpenXRInterface.SESSION_STATE_FOCUSED and not _taken_off()


func _taken_off() -> bool:
	return xr != null and xr.is_user_presence_supported() and not xr.is_user_present()


## Off the head the music leaves and waits, and nothing else moves on either.
func _rest(what: int) -> void:
	match what:
		OffHead.FADE:
			_low = false
			Audio.fade(0.0, OffHead.OUT)
		OffHead.HOLD:
			_log_event("Brille abgesetzt, die Musik wartet")
			_hold_still(true)
			Audio.toggle()
		OffHead.GO_ON, OffHead.ANEW:
			_log_event("Die Musik geht weiter")
			_hold_still(false)
			if what == OffHead.ANEW and radio.current >= 0:
				radio.play(radio.current)
			else:
				Audio.toggle()
			_low = true
		OffHead.RISE:
			_low = true


func _hold_still(on: bool) -> void:
	Audio.frozen = on
	visuals.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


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
		elif _near(i):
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
	menu.module_removed.connect(_remove_module)
	menu.module_pictured.connect(_picture_module)
	visuals.modules.workshop.arrived = _welcome
	visuals.modules.workshop.left = _part_with
	menu.picked.connect(_pick)
	menu.skipped.connect(_skip)
	menu.play_pressed.connect(_toggle_play)
	menu.hide_pressed.connect(_toggle_menu)
	menu.quit_pressed.connect(_ask_quit)
	menu.headset_pressed.connect(_change_over)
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
	menu.pace_set.connect(func(seconds: float) -> void:
		director.pace = seconds
		menu.pace = seconds
		_keep("visuals", "dauer", seconds))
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
	menu.figure_set.connect(func(i: int) -> void:
		figure.level = i
		menu.figure = i
		_keep("koerper", "zeigen", i))
	menu.pulse_set.connect(func(i: int) -> void:
		_pulse.level = i
		menu.knock = i
		_keep("haende", "puls", i))
	menu.dimmed.connect(func(i: int) -> void:
		_dim(i)
		_keep("grafik", "licht", i))
	menu.gentle_set.connect(func(on: bool) -> void:
		Visual.gentle = on
		_keep("fahrt", "ruhig", on))
	menu.gesture_changed.connect(func(action: String) -> void:
		gestures.change(action)
		_keep("gesten", action, gestures.uses[action]))
	menu.offset_moved.connect(func(by: float) -> void:
		Audio.offset = clampf(snappedf(Audio.offset + by, 0.01), -0.3, 0.3)
		_keep("takt", _offset_key(), Audio.offset))
	menu.touched.connect(func() -> void:
		if xr:
			hands[_lead].trigger_haptic_pulse("haptic", 0.0, 0.25, 0.012, 0.0))


func _dim(i: int) -> void:
	menu.light = i
	_air.adjustment_enabled = i > 0
	_air.adjustment_brightness = LIGHT[i]
	_air.adjustment_saturation = 1.2  # what is darker looks paler, too


func _keep(section: String, key: String, value: Variant) -> void:
	_cfg.set_value(section, key, value)
	if not _frozen:
		Safe.write(CONFIG, _cfg.encode_to_text())


func _keep_last() -> void:
	last.write(_cfg)
	if not _frozen:
		Safe.write(CONFIG, _cfg.encode_to_text())


func _lay_line(line: Array[int]) -> void:
	_line = line
	playlists.lay(line, visuals.ids)
	tour.lay(_line, playlists.now.shuffle)
	_keep_lists()


func _keep_lists() -> void:
	playlists.write(_cfg)
	if not _frozen:
		Safe.write(CONFIG, _cfg.encode_to_text())


## The playlist is another one, but nothing on stage changes yet.
func _take_list() -> void:
	_line = playlists.line(visuals.ids)
	tour.lay(_line, playlists.now.shuffle)
	_keep_lists()
	_inform()


## Another playlist, or the same from the start: its first visual, and its music if it has any.
func _start_list(i: int) -> void:
	playlists.at = i
	_take_list()
	_show_now(tour.first())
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
		tour.lay(_line, value)
	elif key == "music" and not same:
		_start_music()


## A track taken out stays in sight until the next look, so that it can be put back.
func _keep_track(id: String) -> void:
	playlists.toggle(id)
	_keep_lists()


func _show_now(i: int) -> void:
	_auto_clock = 0.0
	_next_track = false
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
		if not menu.flat:  # there the leaf leaves enough of the visual free
			menu.fold_up()


## One's own module is there for the first time, or has changed. What is new goes on stage at once.
func _welcome(id: String, fresh: bool) -> void:
	while not visuals.begun() or _intro:
		await get_tree().process_frame
	var first := id not in visuals.ids
	visuals.modules.look_around()
	visuals.take_in(id, fresh)
	if first:
		_lay_line(playlists.line(visuals.ids))
	_inform()
	menu.refresh()
	if fresh:
		await visuals.ready_up(id)
		if id in visuals.ids:  # unless it is gone again
			_show_now(visuals.ids.find(id))


## One's own module is gone. If the app or the catalog have one of the same name, that one is back.
func _part_with(id: String) -> void:
	await _take_away(id, func() -> void:
		visuals.modules.workshop.ready_made.erase(id)
		visuals.modules.look_around())


func _remove_module(id: String) -> void:
	if visuals.modules.workshop.entry(id).is_empty():
		_take_away(id, visuals.modules.forget.bind(id))
	else:
		visuals.modules.workshop.remove(id)


func _take_away(id: String, gone: Callable) -> void:
	var i := visuals.ids.find(id)
	if i < 0:
		gone.call()
		menu.refresh()
		return
	var other := not visuals.modules.stands_in(id).is_empty()
	while not other and (visuals.shown() == i or visuals.busy_with(i)):
		if visuals.shown() == i:
			_travel(1)
			if visuals.shown() == i:  # nothing else is on the line
				_show_now(posmod(i + 1, visuals.count()))
		await get_tree().process_frame
		i = visuals.ids.find(id)
	gone.call()
	if other:
		visuals.take_in(id)
		await visuals.ready_up(id)
		if visuals.shown() == i:
			_show_now(i)
	else:
		visuals.drop(i)
		tour.drop(i)
		_take_list()
	_inform()
	menu.refresh()


## A picture of what is to be seen now, without anything before it, as the preview of one's own module.
func _picture_module(id: String) -> void:
	var at: String = visuals.modules.info(id).get("at", "")
	if at == "" or not desk or id not in visuals.ids:
		return
	if visuals.shown() != visuals.ids.find(id):
		_show_now(visuals.ids.find(id))
	while visuals.index != visuals.ids.find(id) or visuals.blending():
		if visuals.shown() != visuals.ids.find(id):  # another one has been chosen, or it is gone
			return
		await get_tree().process_frame
	desk.visible = false
	for i in 2:
		await RenderingServer.frame_post_draw
	var picture := _views()[0].get_texture().get_image()
	desk.visible = true
	var wide := mini(picture.get_width(), picture.get_height() * 8 / 5)
	var part := Vector2i(wide, wide * 5 / 8)
	picture = picture.get_region(Rect2i((picture.get_size() - part) / 2, part))
	picture.resize(512, 320, Image.INTERPOLATE_LANCZOS)
	picture.save_png(at + "/preview.png")


## On to the next visual of the line, or back. `lands`: see Visuals.show_visual.
func _travel(by: int, lands := 0.0) -> void:
	tour.arrive(visuals.shown())
	var goal := tour.step(by, Director.sound())
	_auto_clock = 0.0
	_next_track = false
	if goal != visuals.shown():
		visuals.show_visual(goal, lands)


## Whether the next visual is wanted. A story is told to its end, and only once.
func _wish() -> Director.Wish:
	var ended: Variant = visuals.ended()
	if ended != null:
		return Director.Wish.SOON if ended else Director.Wish.NONE
	if playlists.now.by_track and _heard != "":  # a station without titles goes by the clock
		return Director.Wish.NOW if _next_track else Director.Wish.NONE
	return director.wish(_auto_clock)


## The visuals rest while the music does.
func _direct(delta: float) -> void:
	_listen_for_next()
	if not Audio.sounding() and Audio.source != Audio.Source.SYNTH:
		return
	if ui_open and xr:
		return  # nobody chooses from a menu while the room behind it is being swapped
	_auto_clock += delta
	if director.due(visuals, _wish(), delta) and _auto:
		_log_event("Weiter: " + director.why)
		_travel(1, director.lands)


## Notices when another track begins.
func _listen_for_next() -> void:
	var what := ""
	if not audius.current.is_empty():
		what = audius.current.id
	elif radio.current >= 0:
		what = "%d %s" % [radio.current, radio.song] if radio.song != "" and radio.playing() else ""
	elif Audio.current >= 0:
		what = Audio.tracks[Audio.current]
	elif Audio.own_current >= 0:
		what = Audio.own[Audio.own_current]
	if what != _heard:
		_next_track = _heard != "" and what != ""
		_heard = what


## Tells the menu what it should show.
func _inform() -> void:
	menu.shown = visuals.shown()
	menu.line = _line
	tour.arrive(menu.shown)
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
	elif Audio.own_current >= 0 and own:
		var about := own.about(Audio.own[Audio.own_current])
		menu.playing = Audio.sounding()
		menu.over = about.artist
		menu.title = about.title
	else:
		menu.playing = Audio.sounding()
		menu.over = ""
		menu.title = _track_title if _track_title != "" else "Nichts ausgewählt"


func _pick(what: Dictionary) -> void:
	_picks += 1
	if what.has("audius"):
		radio.leave()
		audius.play(what.audius)
		last.genre = Audius.SHELVES[audius.shelf][0] if audius.shelf >= 0 else last.genre
	elif what.has("radio"):
		audius.leave()
		radio.play(what.radio)
	elif what.has("track"):
		audius.leave()
		radio.leave()
		Audio.play_index(what.track)
	elif what.has("own"):
		audius.leave()
		radio.leave()
		Audio.play_own(what.own)


func _skip(by: int) -> void:
	if not audius.current.is_empty():
		audius.step(by)
	elif radio.current >= 0:
		radio.play(radio.current + by)
	else:
		Audio.next(by)


func _toggle_play() -> void:
	if _off_head.waits():  # somebody wants to hear it without the headset
		_rest(_off_head.press())
	elif not audius.current.is_empty():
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
	if _intro or _notice:
		return  # there every button skips, see _during_intro; here one of two is asked for
	match action:
		"by_button", "menu_button":
			_log_event("Menü umgeschaltet durch " + action)
			_glows.learn("button menu")
			_toggle_menu()
		"ax_button": _toggle_play()


## The first press only arms the button; a double click does not count as two. While the curtain
## falls, one more does not wait for it.
func _ask_quit() -> void:
	if _curtain:
		_quit("nochmal gedrückt")
		return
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


func _quit(why: String, at_once := false) -> void:
	_log_event("BEENDET durch: " + why)
	_keep_last()
	if at_once or _curtain:
		get_tree().quit()
		return
	_curtain = Curtain.new()
	_curtain.down.connect(get_tree().quit)
	camera.add_child(_curtain)
	if desk:
		desk.leave(Curtain.SECONDS * 0.4)


func _log_event(text: String) -> void:
	print("%s %s" % [Time.get_time_string_from_system(), text])


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit("Fenster geschlossen", xr != null)
	elif what == NOTIFICATION_EXIT_TREE:
		_log_event("Programmende")


## SteamVR's compositor dies with an app that is killed mid-frame, so the launcher
## turns signals into this file and lets the session close properly.
func _check_quit() -> void:
	if Engine.get_process_frames() % 30 == 0 and OS.has_environment("KR_QUIT_FILE") \
			and FileAccess.file_exists(OS.get_environment("KR_QUIT_FILE")):
		_quit("Startskript (Signal oder Neustart)", true)


func _process(delta: float) -> void:
	_check_quit()
	if xr:
		_sense(delta)
	_glows.follow(gestures, _held_things(), ui_open or _notice != null, _intro != null, camera.global_transform, delta)
	_credit.follow(camera.global_transform, ui_open or _notice != null or _intro != null, delta)
	if xr and camera.position.length() > 0.2 and not _placed:
		_placed = true
		_place_ui()
	if xr and _placed and camera.global_position.is_finite():
		if _taken_off() or (_steady == 0.0 and not _watched()):
			_steady = 0.0  # whoever puts it on next may stand somewhere else
		else:
			_steady += delta
		var leash := visuals.roam() if _standing and _steady > 1.5 else 0.0
		visuals.global_position = camera.global_position if visuals.position == Vector3.ZERO \
			else _centre(visuals.global_position, camera.global_position, 0.0 if _walks(leash, delta) else leash, delta, 2.0 if leash > 0.0 else 8.0)
	elif not xr:
		visuals.position.y = HEIGHT
	if _notice:
		if xr and _notice.lost(camera.global_transform, gestures.bare[0] or gestures.bare[1], delta):
			_place_ui()
		_pointers()
		_govern(delta)
		return
	if _intro:
		_during_intro(delta)
		_reach_in(delta)
		_govern(delta)
		return
	_rest(_off_head.follow(_taken_off(), Audio.sounding(), delta))
	if _low and not Audio.seeking():
		_low = false
		Audio.fade(1.0, OffHead.IN)
	if _off_head.waits():
		_govern(delta)
		return
	if gestures.fired("menu"):
		_log_event("Menü umgeschaltet durch Handgeste")
		_glows.learn("hand menu")
		_toggle_menu()
	for way: Array in [["next", 1, "Weiter"], ["back", -1, "Zurück"]]:
		if gestures.fired(way[0]) and not ui_open and _held < 0:
			_log_event(way[2] + " durch Handgeste")
			_glows.learn("hand " + way[0])
			_travel(way[1])
	_pointers()
	_auto_hide(delta)
	_sticks(delta)
	_grips(delta)
	_reach_in(delta)
	if xr:
		_knock(delta)
	_govern(delta)
	_direct(delta)
	_inform()
	if last.note(radio, audius, visuals.ids[maxi(visuals.shown(), 0)], delta):
		_keep_last()


## The controllers as HandGlow wants to know them.
func _held_things() -> Array[Dictionary]:
	var out: Array[Dictionary] = [{}, {}]
	for i in 2:
		var c := hands[i]
		if _near(i) and not gestures.bare[i]:
			var grabs := _grip_pull(i) > 0.7
			out[i] = {"at": c.global_position - c.global_basis.z.normalized() * 0.03, "does": grabs or _trigger(i), "grabs": grabs}
	return out


## The bass drum, felt. Not by hands that hold nothing, nor by a controller that lies about.
func _knock(delta: float) -> void:
	var now := _pulse.beat(delta)
	for i in 2:
		if not _near(i) or gestures.bare[i]:
			continue
		var held := _pulse.held(i, hands[i].global_position, delta)
		if held and now.x > 0.0 and not _taken_off():
			hands[i].trigger_haptic_pulse("haptic", 0.0, now.x, now.y, 0.0)


## Where the visuals have their middle. They never follow the turning of the head. Standing
## (6 DOF) they stay in the room, and one walks about in them; only who walks
## farther than `leash` pulls them along. Seated (3 DOF, no leash) they come with the head.
## Some visuals allow only half a metre, see Visual.roam.
static func _centre(at: Vector3, head: Vector3, leash: float, delta: float, pace := 8.0) -> Vector3:
	if leash <= 0.0:
		return at.lerp(head, 1.0 - exp(-delta * pace))
	var off := head - at
	return at + off.limit_length(maxf(off.length() - leash, 0.0)) * (1.0 - exp(-delta * 2.0))


## Whoever puts the headset on at the desk and then walks to the middle of the room would drag the
## visuals along at the end of the leash, and stand at their edge from then on. So they come along
## all the way, until one stands still again.
func _walks(leash: float, delta: float) -> bool:
	var pace := (camera.global_position - _was_at).length() / maxf(delta, 0.001)
	_was_at = camera.global_position
	if leash <= 0.0:
		_walking = 0.0
		return false
	if visuals.global_position.distance_to(camera.global_position) > leash + 0.2:
		_walking = 1.5  # seconds of rest it takes
	elif pace < 0.25:
		_walking = maxf(_walking - delta, 0.0)
	return _walking > 0.0


## Feeds the gestures with what the cameras see.
func _sense(delta: float) -> void:
	var seen: Array[Dictionary] = [{}, {}]
	var sources: Array[String] = ["", ""]
	_look_for_hands(delta)
	# While the dashboard of SteamVR is open, what the hands do is meant for that.
	var ours: bool = xr == null or xr.get_session_state() == OpenXRInterface.SESSION_STATE_FOCUSED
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
			_skeletons[i].resize(XRHandTracker.HAND_JOINT_MAX)
			for n in XRHandTracker.HAND_JOINT_MAX:
				_skeletons[i][n] = at.call(n)
		else:
			_skeletons[i] = Figure.gripped(i, hands[i].global_transform) if _near(i) else PackedVector3Array()
		# SteamVR invents joints for a hand on a controller too. Where the source is not told,
		# the profile tells: bare hands come as a generic controller.
		var c := XRServer.get_tracker(["left_hand", "right_hand"][i]) as XRPositionalTracker
		var profile := c.profile if c else ""
		var source: int = t.hand_tracking_source if t else 0
		if not seen[i].is_empty():
			seen[i].pinch = hands[i].is_button_pressed("trigger_click")
		var free := source == XRHandTracker.HAND_TRACKING_SOURCE_UNOBSTRUCTED \
			or (source == XRHandTracker.HAND_TRACKING_SOURCE_UNKNOWN and ("generic" in profile or "hand_interaction" in profile))
		gestures.feed(i, seen[i] if free and ours else {}, camera.global_position, delta)
		if free and not seen[i].is_empty():
			var ahead: Vector3 = seen[i].palm - seen[i].wrist
			var thumb: Vector3 = seen[i].knuckles[0] - seen[i].knuckles[3]
			if ahead.cross(thumb).length() > 0.0001:
				_joints[i] = Basis.looking_at(ahead, thumb)
		sources[i] = "%d %s" % [source, profile.get_file()]
	gestures.settle(delta, Audio.clock.period if Audio.clock.confidence > 0.3 else 0.5)
	if _hand_log:
		_hand_log.note(gestures, seen, sources, delta)


## Is there a hand, or the mouse in its place?
func _live(i: int) -> bool:
	return mouse.live(i) if mouse else _near(i)


## Is that controller or hand being tracked? Asleep or out of sight the engine keeps the last place it
## had, and get_is_active() stays true. A moment without does not count: hands cross in front of each other.
func _near(i: int) -> bool:
	return xr != null and _unseen[i] < 0.3


func _look_for_hands(delta: float) -> void:
	for i in 2:
		_unseen[i] = 0.0 if hands[i].get_has_tracking_data() else _unseen[i] + delta


func _trigger(i: int) -> bool:
	return mouse.trigger and mouse.live(i) if mouse else gestures.on("trigger", i) if gestures.bare[i] else hands[i].is_button_pressed("trigger_click")


func _grip_pull(i: int) -> float:
	return float(mouse.grip and mouse.live(i)) if mouse else float(gestures.on("grab", i)) if gestures.bare[i] else (1.0 if hands[i].is_button_pressed("grip_click") else hands[i].get_float("grip"))


func _pointers() -> void:
	var open := ui_open or (_notice and _notice.pane)
	var states: Array[Dictionary] = []
	for i in 2:
		var c := hands[i]
		states.append({"active": open and _near(i),
			"from": c.global_position, "dir": -c.global_basis.z.normalized(),
			"pressed": _trigger(i), "touch": false})
		var was := _poke[i]
		_poke[i] = 0
		if not states[i].active or not gestures.bare[i]:
			_beams[i].forget()
			continue
		_calm(i, states[i], get_process_delta_time())
		for target: Panel3D in _panes():
			var near := target.poke(_beams[i].tip, was)
			if near > 0:
				_poke[i] = near
				var out := target.global_basis.z.normalized()
				# Pressed with the fingertip, or pinched right there as if to pick it up.
				states[i] = {"active": true, "from": _beams[i].tip + out * 0.1, "dir": -out, "pressed": near == 2 or states[i].pressed, "touch": true}
				if _poke[1 - i] < 2:
					_lead = i
				break
	_point_with(states)


## The beam of a bare hand: calmer than the hand, and a pinch clicks what was pointed at before it.
func _calm(i: int, state: Dictionary, delta: float) -> void:
	var beam := _beams[i]
	if gestures.uses.trigger == "index":
		state.pressed = gestures.tap[i]
	beam.follow(state.from, state.dir, gestures.tips[i], gestures.gap[i], state.pressed, delta)
	state.from = beam.from
	state.dir = beam.dir


## Any key and any click skips the opening, like every button in the headset.
func _input(e: InputEvent) -> void:
	if _intro and (e is InputEventKey or e is InputEventMouseButton) and e.is_pressed() and not e.is_echo():
		get_viewport().set_input_as_handled()
		if _intro.visible:  # not while everything still loads: its music would play on alone
			_intro.skip()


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
		rays[i].visible = h.active and i == _lead and not h.get("touch", false)
		dots[i].visible = false
		if not h.active or i != _lead:
			continue
		var hit := -1.0
		for target: Node3D in _panes():
			if hit > 0.0:
				target.leave()
				continue
			hit = target.point(h.from, h.dir, h.pressed)
		_draw_ray(i, h, hit)


func _panes() -> Array:
	return [_notice.pane] if _notice and _notice.pane else menu.targets()


func _draw_ray(i: int, h: Dictionary, hit: float) -> void:
	var length := hit if hit > 0.0 else 1.2
	var up := Vector3.UP if absf((h.dir as Vector3).y) < 0.98 else Vector3.RIGHT
	rays[i].global_transform = Transform3D(Basis.looking_at(h.dir, up), (h.from as Vector3) + (h.dir as Vector3) * length * 0.5).scaled_local(Vector3(1, 1, length))
	if hit > 0.0:
		dots[i].visible = true
		dots[i].global_position = (h.from as Vector3) + (h.dir as Vector3) * hit


## The menu leaves by itself once nobody points at it. It never returns by itself.
func _auto_hide(delta: float) -> void:
	if xr == null:
		return
	if ui_open:
		var used := dots[0].visible or dots[1].visible
		_menu_idle = 0.0 if used else _menu_idle + delta
		if _menu_idle > MENU_SECONDS:  # wherever it is: _toggle_menu() would bring it back in sight
			ui_open = false
			_hold_armed = false
			menu.appear(false)
		return
	var down := 0
	var low := true
	var calm := true
	for c in hands:
		if visuals.holding(hands.find(c)) or gestures.bare[hands.find(c)]:
			continue  # a ball in each hand is no gesture, and two fists only hold
		if _near(hands.find(c)) and (c.is_button_pressed("grip_click") or c.get_float("grip") > 0.7):
			var side: String = ["left", "right"][hands.find(c)]
			down += 1
			low = low and Body.read(side + ".raised") < 0.2
			calm = calm and Body.read(side + ".speed") < 0.15
	_menu_gesture(delta, down, low, calm)


## Both grips held for a second open the menu, but only with the hands at rest in the lap or at
## one's sides: raised, they hold on to the visual. A single grip changes the visual.
func _menu_gesture(delta: float, down: int, low := true, calm := true) -> void:
	if down == 0:
		_hold_armed = true  # a squeeze that began with the menu open does not count
	elif not low:
		_hold_armed = false  # nor one that began with raised hands
	_hold = _hold + delta if down == 2 and _hold_armed and calm else 0.0
	if _hold >= 1.0:
		_hold = 0.0
		_log_event("Menü geöffnet durch Geste (beide Griffe)")
		_toggle_menu()


## Each controller or hand becomes a beam that pushes particles; see hands.glslinc.
func _reach_in(delta: float) -> void:
	if _reach.is_empty():
		for i in 2:
			_reach.append({"from": Vector3.ZERO, "to": Vector3.ZERO, "v_from": Vector3.ZERO,
				"v_to": Vector3.ZERO, "on": 0.0, "grab": 0.0, "stir": 0.0})
		GpuSim.hands = _reach
	var body: Array[Dictionary] = [{}, {}]
	var head := {"at": camera.global_position, "basis": camera.global_basis.orthonormalized()}
	var robot := xr == null and OS.has_environment("KR_BODY")
	if robot:
		_play_robot(body, head, delta)
	for i in 2:
		var h := _reach[i]
		var live := _live(i) and not ui_open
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
		if robot:
			live = true
			from = body[i].at
			to = from - (body[i].basis as Basis).z * 4.5
			grab = body[i].trigger
		elif live and not gestures.ceded(i) and (mouse == null or mouse.busy()):
			body[i] = {"at": from, "basis": _joints[i] if gestures.bare[i] else hands[i].global_basis.orthonormalized(),
				"trigger": grab, "grip": _grip_pull(i)}
			if gestures.bare[i]:
				body[i].curl = gestures.curl[i]
				body[i].fan = gestures.fan[i]
		var taken := visuals.claims("trigger", i)
		if taken:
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
		# A hand that merely moves already leaves some light, without any button. It lingers, so that
		# it does not flicker with a hand that swings to and fro.
		h.stir = 0.0 if taken or not live else maxf(h.stir - delta * 0.6, smoothstep(0.25, 1.4, (h.v_from as Vector3).length() + 0.15 * (h.v_to as Vector3).length()))
		visuals.shine(i, to - visuals.global_position, maxf(h.grab, visuals.hand_light() * h.stir), delta)
	if ui_open or (xr != null and _taken_off()):
		head = {}
	Body.feed(head, body, visuals.global_position, delta)
	Body.groove = _groove.follow(head, body, Audio.clock.position, Audio.clock.period, Audio.clock.confidence, delta)
	RenderingServer.global_shader_parameter_set("a_groove", Body.groove)
	if robot:
		for i in 2:
			_skeletons[i] = Figure.gripped(i, Transform3D(body[i].basis, body[i].at))
	_show_figure(delta)


## In a window there is nobody to be seen, except in tests.
func _show_figure(delta: float) -> void:
	if xr == null and not OS.has_environment("KR_FIGURE"):
		figure.hide()
		return
	var does: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
	for i in 2:
		does[i] = Vector2(float(gestures.tap[i]) if ui_open and gestures.bare[i] else float(_trigger(i)), 1.0 if visuals.holding(i) else 0.4 * _grip_pull(i))
	figure.follow(camera.global_transform, _skeletons, does, visuals.global_position.y + Body.ground, _standing, delta)


## A made-up body for tests that never stops moving and hammers on trigger and grip, both hands in
## turn, and every other two seconds both at once. With KR_BODY=2 it dances in time instead, with
## nothing pressed.
func _play_robot(body: Array[Dictionary], head: Dictionary, delta: float) -> void:
	if _robot == 0.0:
		_robot_from = camera.position
	_robot += delta
	var t := _robot
	if OS.get_environment("KR_BODY") == "2":
		var x := Audio.clock.position * PI
		camera.position = _robot_from + Vector3(0.05 * sin(x), 0.025 * cos(x * 2.0), 0)
		head.at = camera.global_position
		head.basis = Basis(Vector3.RIGHT, 0.08 * cos(x * 2.0))
		for i in 2:
			var swing := sin(x + i * PI * 0.5)
			body[i] = {"at": _robot_from + Vector3(0.6 * i - 0.3 + 0.12 * swing, -0.2 + 0.18 * swing, -0.45),
				"basis": Basis.from_euler(Vector3(0.4 * swing, 0.3 * swing, 0)), "trigger": 0.0, "grip": 0.0}
		return
	camera.position = _robot_from + Vector3(0.30 * sin(t * 1.3), 0.16 * sin(t * 1.7), 0.15 * sin(t * 1.1))
	head.at = camera.global_position
	head.basis = Basis.from_euler(Vector3(0.3 * sin(t * 1.2), 0.5 * sin(t * 0.8), 0.25 * sin(t * 1.5)))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		body[i] = {"at": (head.at as Vector3) + Vector3(side * (0.32 + 0.24 * sin(t * 1.9)), -0.15 + 0.18 * sin(t * 1.4 + i * 2.0), -0.45 + 0.12 * sin(t * 1.6 + i)),
			"basis": Basis.from_euler(Vector3(0.6 * sin(t * 1.5 + i), 0.6 * sin(t * 1.1 + i), 1.3 * sin(t * 2.6 + i * 1.7))),
			"trigger": float(fposmod(t * 4.0 + i * 0.5, 1.0) < 0.5), "grip": float(fposmod(t * 3.3 + i * (0.5 if fposmod(t, 4.0) < 2.0 else 0.0), 1.0) < 0.5)}


func _grips(delta: float) -> void:
	if xr == null and OS.has_environment("KR_GRAB"):  # a turning robot hand for tests: radians per second
		var v := OS.get_environment("KR_GRAB").split_floats(",")
		visuals.hold(Vector3(v[0], v[1], v[2]) * delta, v[3] * delta if v.size() > 3 else 0.0)
		return
	var pull: Array[float] = [0.0, 0.0]
	for i in 2:
		if _live(i):
			pull[i] = _grip_pull(i)
		elif _grip[i]:
			_grip_wait = -1.0  # lost, not let go: that means nothing
	var now := hands[_grip_hand].global_transform
	var moved := 0.0
	if _grip_wait >= 0.0:
		moved = maxf(now.origin.distance_to(_held_from.origin) / 0.08,
			now.basis.get_rotation_quaternion().angle_to(_held_from.basis.get_rotation_quaternion()) / 0.3)
	if mouse:
		moved = 2.0  # it takes hold at once: a click does not mean the next visual
	var before := _held
	var was := _grip.duplicate()
	# Someone who has just turned something wants to take hold again, not to move on.
	if _squeezed(delta, pull, moved) and _since_grab > 1.2 and not gestures.bare[_grip_hand] and mouse == null and not ui_open:
		_log_event("Weiter durch kurzen Griffdruck")
		_glows.learn("button next")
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


## Pictures per second to be reached: what headset or screen can show.
func _refresh_rate() -> float:
	var hz: float = xr.get("display_refresh_rate") if xr else DisplayServer.screen_get_refresh_rate(get_window().current_screen)
	if hz > 30.0:
		return hz if xr else minf(hz, 120.0)
	return 90.0 if xr else 60.0


## Fills the GPU: adds a million particles at a time while the frame budget allows.
func _govern_desktop(delta: float) -> void:
	RenderingServer.global_shader_parameter_set("a_quality", [1.6, 2.0, 2.4][visuals.level])
	if desk and desk.away:  # nothing is drawn, and what was measured last says nothing
		_govern_clock = -1.0
		return
	var sim := visuals.sim
	var draw := 0.0
	for view in _views():
		RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
		draw += RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid())
	_gpu_ms = lerpf(_gpu_ms, draw + (sim.gpu_ms if sim else 0.0), 0.08)
	_frame_ms = lerpf(_frame_ms, delta * 1000.0, 0.08)
	# Gas has no edges to smooth: spend those milliseconds on particles instead.
	if visuals.blending():
		_govern_clock = -1.0
	var base := visuals.render_scale()
	# What is meant for the many pixels of a headset looks jagged in a small window. What one eye
	# gets to see counts, not both together; if that is too much, see thrift.gd.
	var seen := twin.picture() if twin else get_window().size
	var few := maxf(sqrt(2560.0 * 1440.0 / maxf(seen.x * seen.y, 1.0)), 1.0) if desk else 1.0
	var id := visuals.ids[maxi(visuals.shown(), 0)]
	var look := minf(minf(snappedf(base * few, 0.05), 1.0) * [0.75, 1.0, 1.2][visuals.level], 1.0) * (_thrift.scale(id) if desk else 1.0)
	var filter := visuals.edges() and (xr == null or EDGES_IN_HEADSET)
	for view in _views():
		view.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if filter else Viewport.SCREEN_SPACE_AA_DISABLED
		view.msaa_3d = Viewport.MSAA_DISABLED if base < 1.0 or filter else Viewport.MSAA_4X
	if look != _last_look:
		_last_look = look
		for view in _views():
			if desk:
				view.scaling_3d_mode = _enlarger if look < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
			view.scaling_3d_scale = look * (float(OS.get_environment("KR_SCALE")) if OS.has_environment("KR_SCALE") else 1.0)
		_govern_clock = -1.0
	_govern_clock += delta
	if _govern_clock < 0.7:
		return
	_govern_clock = 0.0
	var budget := 1000.0 / _refresh_rate()
	if desk and (not sim or sim.chunks == 1) and _thrift.weigh(id, _gpu_ms, _frame_ms, 0.7):
		return
	if sim and not OS.has_environment("KR_CHUNKS"):
		# The rest is left for SteamVR's compositor and the video encoder.
		# Wide dead band and two bad readings before shrinking, so the count settles. A long frame
		# alone says nothing: it may only have waited for the screen.
		var idle: bool = _gpu_ms < budget * [0.30, 0.62, 0.74][visuals.level]
		_slow_checks = _slow_checks + 1 if _gpu_ms > budget * [0.45, 0.78, 0.88][visuals.level] or (_frame_ms > budget * 1.12 and not idle) else 0
		if _slow_checks >= 2:
			sim.chunks = maxi(sim.chunks - 1, 1)
			_slow_checks = 0
			_govern_clock = -2.0
		elif idle and _slow_checks == 0:
			sim.chunks = mini(sim.chunks + 1, GpuSim.MAX_CHUNKS)
	if OS.has_environment("KR_STATS"):
		print("WERTE phase=%.1f energy=%.2f takt=%.2f mitte=%s kopf=%s %s" % [Audio.phase, Audio.energy, Audio.clock.confidence, visuals.global_position.snapped(Vector3.ONE * 0.01), camera.global_position.snapped(Vector3.ONE * 0.01), visuals.state()])
		print("STATS %s chunks=%d gpu=%.2f sim=%.2f frame=%.2f size=%s" % [visuals.names[visuals.shown()],
			sim.chunks if sim else 0, _gpu_ms, sim.gpu_ms if sim else 0.0, _frame_ms,
			xr.get_render_target_size() if xr else Vector2(get_viewport().size)])


## While the headset is on. At the desk there are more, see desk.gd.
func _unhandled_key_input(e: InputEvent) -> void:
	if desk or not e.is_pressed() or e.is_echo() or _notice:
		return
	match (e as InputEventKey).keycode:
		KEY_RIGHT: _travel(1)
		KEY_LEFT: _travel(-1)
		KEY_SPACE: _toggle_play()
		KEY_M: _toggle_menu()


## Tests live in tests.gd, which extends this and overrides it. True: this one goes its own way.
func _run_test(_asked: PackedStringArray) -> bool:
	return false

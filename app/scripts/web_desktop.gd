class_name WebDesktop
extends Node
## A hidden Chromium on the PC, shown as a texture and driven over its DevTools socket.
## Offers the same methods as the Android plugin, so browser.gd can use either.
## Chromium picks a free port, listens on this machine only, and keeps its own profile.

const APP := "org.chromium.Chromium"

var texture := ImageTexture.new()

var _size: Vector2i
var _home := ""
var _profile := ""
var _ws: WebSocketPeer
var _wait := 0.0
var _id := 0
var _pages: Array[Dictionary] = []  # open pages, newest (a login popup, say) last
var _shown := false
var _casting := ""
var _decoding := -1
var _frame: Dictionary = {}
var _move_clock := 0.0


static func installed() -> bool:
	return OS.get_name() == "Linux" and (DirAccess.dir_exists_absolute(
		OS.get_environment("HOME") + "/.local/share/flatpak/app/" + APP)
		or DirAccess.dir_exists_absolute("/var/lib/flatpak/app/" + APP))


func start(size: Vector2i, url: String) -> void:
	_size = size
	_home = url
	_profile = OS.get_environment("HOME") + "/.var/app/%s/data/%s" % [APP,
		OS.get_environment("KR_PROFILE") if OS.has_environment("KR_PROFILE") else "klangrausch"]
	DirAccess.remove_absolute(_port_file())
	OS.create_process("flatpak", ["run", APP, "--headless=new", "--remote-debugging-port=0",
		"--remote-debugging-address=127.0.0.1", "--user-data-dir=" + _profile, "--no-first-run",
		"--lang=de", "--autoplay-policy=no-user-gesture-required",
		"--window-size=%d,%d" % [size.x, size.y], "about:blank"])


func shut_down() -> void:
	if _ws and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_send("Browser.close", {}, "")
		for i in 20:
			_ws.poll()
			OS.delay_msec(10)
	if _decoding >= 0:
		WorkerThreadPool.wait_for_task_completion(_decoding)
		_decoding = -1


func _exit_tree() -> void:
	shut_down()


func _port_file() -> String:
	return _profile + "/DevToolsActivePort"


func _process(delta: float) -> void:
	_move_clock += delta
	if _ws == null:
		_wait += delta
		if _wait < 0.2 or _profile == "":
			return
		_wait = 0.0
		var lines := FileAccess.get_file_as_string(_port_file()).split("\n", false)
		if lines.size() >= 2:
			_ws = WebSocketPeer.new()
			_ws.inbound_buffer_size = 1 << 24
			_ws.max_queued_packets = 4096
			_ws.connect_to_url("ws://127.0.0.1:%s%s" % [lines[0], lines[1]])
			_wait = -1.0
		return
	_ws.poll()
	if _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_ws = null
		_pages.clear()
		_casting = ""
		return
	if _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	if _wait == -1.0:
		_wait = 0.0
		_send("Target.setDiscoverTargets", {"discover": true}, "")
	while _ws and _ws.get_available_packet_count() > 0:
		_receive(_ws.get_packet())
	_finish_frame()
	_cast()


func _send(method: String, params := {}, session := "-") -> void:
	if _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	if session == "-":
		if _pages.is_empty() or _pages[-1].session == "":
			return
		session = _pages[-1].session
	_id += 1
	var m := {"id": _id, "method": method, "params": params}
	if session != "":
		m["sessionId"] = session
	_ws.send_text(JSON.stringify(m))


func _receive(packet: PackedByteArray) -> void:
	# Pictures are large: they are unpacked on a worker thread, and the next one is
	# only requested afterwards, so a slow moment never builds up a queue.
	if packet.slice(0, 48).get_string_from_ascii().contains("screencastFrame"):
		if _decoding < 0:
			_decoding = WorkerThreadPool.add_task(_decode.bind(packet))
		return
	var m: Variant = JSON.parse_string(packet.get_string_from_utf8())
	if not m is Dictionary:
		return
	var p: Dictionary = m.get("params", {})
	match m.get("method", ""):
		"Target.targetCreated", "Target.targetInfoChanged":
			var info: Dictionary = p.targetInfo
			var known := false
			for page in _pages:
				if page.target == info.targetId:
					page.title = info.title
					known = true
			if not known and info.type == "page" and not str(info.url).begins_with("chrome"):
				_pages.append({"target": info.targetId, "title": info.title, "session": "",
					"first": _pages.is_empty()})
				_send("Target.attachToTarget", {"targetId": info.targetId, "flatten": true}, "")
		"Target.targetDestroyed":
			_pages = _pages.filter(func(page: Dictionary) -> bool: return page.target != p.targetId)
		"Target.attachedToTarget":
			for page in _pages:
				if page.target == p.targetInfo.targetId:
					page.session = p.sessionId
					_send("Page.enable", {}, p.sessionId)
					_send("Emulation.setDeviceMetricsOverride", {"width": _size.x, "height": _size.y,
						"deviceScaleFactor": 1.25, "mobile": false}, p.sessionId)
					if page.first:
						_send("Page.navigate", {"url": _home}, p.sessionId)


func _decode(packet: PackedByteArray) -> void:
	var m: Dictionary = JSON.parse_string(packet.get_string_from_utf8())
	var img := Image.new()
	if img.load_jpg_from_buffer(Marshalls.base64_to_raw(m.params.data)) != OK:
		img = null
	_frame = {"image": img, "ack": m.params.sessionId, "session": m.get("sessionId", "")}


func _finish_frame() -> void:
	if _decoding < 0 or not WorkerThreadPool.is_task_completed(_decoding):
		return
	WorkerThreadPool.wait_for_task_completion(_decoding)
	_decoding = -1
	var img: Image = _frame.image
	if img and Vector2i(texture.get_size()) == img.get_size():
		texture.update(img)
	elif img:
		texture.set_image(img)
	_send("Page.screencastFrameAck", {"sessionId": int(_frame.ack)}, _frame.session)


## Pictures flow only while the panel is on view, and only from the topmost page.
func _cast() -> void:
	var want: String = _pages[-1].session if _shown and not _pages.is_empty() else ""
	if want == _casting:
		return
	if _casting != "":
		_send("Page.stopScreencast", {}, _casting)
	_casting = want
	if want != "":
		_send("Page.bringToFront", {}, want)
		_send("Page.startScreencast", {"format": "jpeg", "quality": 82, "everyNthFrame": 2}, want)


func set_shown(on: bool) -> void:
	_shown = on


func run_js(code: String) -> void:
	_send("Runtime.evaluate", {"expression": code, "userGesture": true})


func getTitle() -> String:
	return _pages[-1].title if not _pages.is_empty() else "Browser startet …"


func loadUrl(url: String) -> void:
	_send("Page.navigate", {"url": url})


func reload() -> void:
	_send("Page.reload")


func goBack() -> void:
	if _pages.size() > 1:
		_send("Page.close")
	else:
		run_js("history.back()")


func togglePlay() -> void:
	run_js("(document.querySelector('.playControls__play') ?? {click(){const m=document.querySelector('audio,video'); m && (m.paused ? m.play() : m.pause())}}).click()")


func pauseMedia() -> void:
	run_js("document.querySelectorAll('audio,video').forEach(m => m.pause()); document.querySelector('.playControls__play.playing')?.click()")


## action: 0 down, 1 up, 2 move, 3 cancel.
func touch(action: int, x: float, y: float) -> void:
	var kind: String = ["mousePressed", "mouseReleased", "mouseMoved", "mouseReleased"][action]
	if action == 2:
		if _move_clock < 0.033:
			return
		_move_clock = 0.0
	if action == 3:
		x = -10.0
		y = -10.0
	_send("Input.dispatchMouseEvent", {"type": kind, "x": x, "y": y, "clickCount": 0 if action == 2 else 1,
		"button": "none" if action == 2 else "left"})


func scroll(x: float, y: float, amount: float) -> void:
	_send("Input.dispatchMouseEvent", {"type": "mouseWheel", "x": x, "y": y, "deltaX": 0,
		"deltaY": -amount * 22.0})


func typeText(text: String) -> void:
	if text == "\b" or text == "\n":
		var code := 8 if text == "\b" else 13
		var key := {"type": "keyDown", "windowsVirtualKeyCode": code, "key": "Backspace" if code == 8 else "Enter"}
		if code == 13:
			key["text"] = "\r"
		_send("Input.dispatchKeyEvent", key)
		key = {"type": "keyUp", "windowsVirtualKeyCode": code, "key": key.key}
		_send("Input.dispatchKeyEvent", key)
	else:
		_send("Input.insertText", {"text": text})

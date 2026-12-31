class_name OnlyOne
extends Node
## Keeps a second Klangrausch from playing over the first and overwriting its settings, as when it
## runs in a window and is then started in the headset. The first one holds a port on this computer
## and answers whoever knocks with its name. Another folder of settings is another Klangrausch.

const FIRST_PORT := 23710  # below those that systems hand out by themselves
const PATIENCE := 1500  # milliseconds

var _name := "Klangrausch %d\n" % OS.get_user_data_dir().hash()
static var _port := FIRST_PORT + OS.get_user_data_dir().hash() % 200
static var _door := TCPServer.new()


## This one is about to leave and has started its successor, which must not take it for another.
static func let_go() -> void:
	_door.stop()


## For whoever starts the next one: returns when the one before is gone, or after 20 seconds.
static func wait() -> void:
	var until := Time.get_ticks_msec() + 20000
	while _door.listen(_port, "127.0.0.1") != OK and Time.get_ticks_msec() < until:
		OS.delay_msec(100)
	_door.stop()
	OS.delay_msec(1000)  # the engine puts away the headset after the door is closed


## True if there is another one. If somebody else has the port, or nobody answers, there is none.
func taken() -> bool:
	if _door.listen(_port, "127.0.0.1") == OK:
		return false
	var line := StreamPeerTCP.new()
	line.connect_to_host("127.0.0.1", _port)
	var until := Time.get_ticks_msec() + PATIENCE
	while Time.get_ticks_msec() < until:
		line.poll()
		if line.get_status() == StreamPeerTCP.STATUS_ERROR:
			return false
		if line.get_status() == StreamPeerTCP.STATUS_CONNECTED and line.get_available_bytes() >= _name.length():
			return line.get_utf8_string(_name.length()) == _name
		OS.delay_msec(10)
	return false


func _process(_delta: float) -> void:
	while _door.is_connection_available():
		var guest := _door.take_connection()
		guest.put_data(_name.to_utf8_buffer())
		guest.disconnect_from_host()
		if not get_viewport().use_xr:
			DisplayServer.window_move_to_foreground()


## In the window or in the headset, whichever this one was started for. Then it leaves.
func excuse() -> void:
	print("Klangrausch läuft schon, dieses hier beendet sich")
	var origin := XROrigin3D.new()
	var camera := XRCamera3D.new()
	var text := Label3D.new()
	add_child(origin)
	origin.add_child(camera)
	camera.add_child(text)
	text.position.z = -2.0
	text.pixel_size = 0.002
	text.font_size = 48
	text.outline_size = 0
	text.font = Look.now.text
	var xr := XRServer.find_interface("OpenXR")
	if xr and xr.is_initialized():
		get_viewport().use_xr = true
		text.text = "Klangrausch läuft schon.\nBeende es dort und starte es dann hier neu."
		await get_tree().create_timer(9.0).timeout
	else:
		text.text = "Klangrausch läuft schon."
		await get_tree().create_timer(3.0).timeout
	get_tree().quit()

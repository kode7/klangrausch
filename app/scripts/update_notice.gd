class_name UpdateNotice
extends Notice
## Asks whether the new Klangrausch may come, shows how far it is, and says so if it does not work.
## `answered` is true once the new one lies ready.

var _updater: Updater
var _title: Label
var _text: Label
var _bar := Control.new()
var _yes: UI.Tap
var _no: UI.Tap
var _shown := -1


func _init(worn: bool, updater: Updater) -> void:
	_updater = updater
	super(worn)


func _write(_worn: bool) -> Control:
	var col := UI.column(16)
	_title = _line("Klangrausch %s ist da" % _updater.version, 40, Look.now.lit2, Look.now.title)
	_text = _line("", 27)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.max_lines_visible = 5
	_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_bar.custom_minimum_size = Vector2(0, 14)
	_bar.draw.connect(func() -> void:
		Look.now.fill(_bar, Rect2(Vector2.ZERO, _bar.size), Look.now.tile, 7.0)
		Look.now.fill(_bar, Rect2(Vector2.ZERO, Vector2(maxf(_bar.size.x * _updater.share, 14.0), _bar.size.y)), Look.now.lit, 7.0))
	var keys := UI.row(28)
	_yes = UI.word_key("Jetzt einspielen", Vector2(200, 104), _press, 36)
	_no = UI.word_key("Später", Vector2(200, 104), _leave, 36)
	for k: UI.Tap in [_yes, _no]:
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		k.mouse_entered.connect(touched.emit)
		keys.add_child(k)
	for part: Control in [_title, _text, _bar, keys, _line("Danach startet Klangrausch neu. Alles Eigene bleibt, wie es ist.", 23, Look.now.dim)]:
		col.add_child(part)
	_show()
	return UI.inset(col, 44, 34)


func _process(delta: float) -> void:
	super(delta)
	if _updater.stage != _shown or _shown == Updater.LOADING:
		_show()


func _show() -> void:
	var stage := _updater.stage
	_bar.modulate.a = 1.0 if stage == Updater.LOADING else 0.0
	_bar.queue_redraw()
	if stage == Updater.LOADING:
		var all := _updater.bytes / 1e6
		_text.text = "Lädt: %d von %d MB" % [all * _updater.share, all]
	if stage == _shown:
		return
	_shown = stage
	_yes.visible = stage == Updater.THERE or stage == Updater.FAILED and pane == null  # no browser in the headset
	_no.visible = stage != Updater.TRYING and stage != Updater.READY
	_yes.set_meta("text", "Zur Webseite" if stage == Updater.FAILED else "Jetzt einspielen")
	_no.set_meta("text", {Updater.LOADING: "Abbrechen", Updater.FAILED: "Schließen"}.get(stage, "Später"))
	_yes.queue_redraw()
	_no.queue_redraw()
	match stage:
		Updater.THERE: _text.text = "\n".join(_updater.news.slice(0, 4).map(func(what: String) -> String: return "– " + what))
		Updater.TRYING, Updater.READY: _text.text = "Prüft die neue Fassung …"
		Updater.FAILED: _text.text = _updater.trouble + ". Die bisherige läuft weiter."


func _press() -> void:
	if _updater.stage == Updater.FAILED:
		OS.shell_open(Modules.SITE)
		answered.emit(false)
	elif _updater.stage == Updater.THERE:
		var ready := await _updater.fetch()
		if ready or _updater.stage == Updater.THERE and OS.get_name() == "Android":
			answered.emit(ready)


func _leave() -> void:
	if _updater.stage == Updater.LOADING:
		_updater.stop()  # and back to the question
	else:
		answered.emit(false)

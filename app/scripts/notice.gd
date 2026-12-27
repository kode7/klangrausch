class_name Notice
extends Node3D
## Comes before the very first picture, once: what awaits the eyes, and a calmer way through it.
## A pane in space for the headset, a plain sheet for the mouse in a window.

signal answered(calm: bool)
signal touched

const AREA := Vector2(940, 530)

var pane: Panel3D  # in the headset
var sheet: Control
var _far := 0.0  # how far away it was put up
var _near := false  # for a fingertip
var _astray := 0.0


func _init(worn: bool) -> void:
	sheet = _write(worn)
	if worn:
		pane = Panel3D.new()
		pane.setup(AREA)
		pane.fill(sheet)
		pane.position.y = -AREA.y * Panel3D.METRES * 0.5
		add_child(pane)
	else:
		var layer := CanvasLayer.new()
		layer.layer = 10
		layer.add_child(sheet)
		add_child(layer)
		sheet.size = AREA
		sheet.draw.connect(func() -> void:
			Look.now.fill(sheet, Rect2(Vector2.ZERO, AREA), Look.now.tile, 30.0)
			Look.now.line(sheet, Look.now.field(Rect2(Vector2.ZERO, AREA), 30.0), Look.now.lit2, 2.5))


func _process(_delta: float) -> void:
	if not pane:
		var room := get_viewport().get_visible_rect().size
		sheet.scale = Vector2.ONE * minf(minf(room.x / AREA.x, room.y / AREA.y) * 0.85, 1.4)
		sheet.position = (room - AREA * sheet.scale) * 0.5


func _write(worn: bool) -> Control:
	var col := UI.column(16)
	col.add_child(_line("Kurz vorab", 40, Look.now.lit2, Look.now.title))
	col.add_child(_line("Hier pulsiert Licht im ganzen %s. Bei Epilepsie oder wenn dir Lichtblitze zu schaffen machen: bitte nicht benutzen." % ("Blickfeld" if worn else "Bild"), 27))
	col.add_child(_line("Die Bilder bewegen sich stark. Wird dir unwohl, %s." % ("setz die Brille ab" if worn else "schau weg und mach eine Pause"), 27))
	var room := Control.new()
	room.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(room)
	var keys := UI.row(28)
	col.add_child(keys)
	for calm: bool in [false, true]:
		var k := UI.word_key("Lieber ruhig" if calm else "Los", Vector2(200, 104), answered.emit.bind(calm), 36)
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		k.mouse_entered.connect(touched.emit)
		keys.add_child(k)
	col.add_child(_line("„Lieber ruhig“ fährt sanfter, mit weniger Licht und stiller Musik. Umstellen geht jederzeit im Menü.", 23, Look.now.dim))
	return UI.inset(col, 44, 34)


func _line(text: String, size: int, color := Look.now.ink, font: Font = Look.now.text) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Has the pane to be put up again? After a second behind one's back or far off, since the headset
## may have lain on the table, and when hands turn up that need it within reach.
func lost(eye: Transform3D, near: bool, delta: float) -> bool:
	var way := global_position - eye.origin
	if _far == 0.0:
		_far = way.length()
	var seen := (-eye.basis.z).angle_to(way) < deg_to_rad(40.0) and way.length() > _far * 0.6 and way.length() < _far * 1.5
	_astray = 0.0 if seen else _astray + delta
	if _astray < 1.0 and near == _near:
		return false
	_near = near
	_far = 0.0
	_astray = 0.0
	return true

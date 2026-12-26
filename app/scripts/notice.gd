class_name Notice
extends Panel3D
## Comes before the very first picture, once: what awaits the eyes, and a calmer way through it.

signal answered(calm: bool)
signal touched

const AREA := Vector2i(940, 530)

var _far := 0.0  # how far away it was put up
var _near := false  # for a fingertip
var _astray := 0.0


func _init(worn: bool) -> void:
	setup(AREA)
	var col := UI.column(16)
	col.size = AREA
	col.add_child(_line("Kurz vorab", 40, Look.now.lit2, Look.now.title))
	col.add_child(_line("Hier pulsiert Licht im ganzen Blickfeld. Bei Epilepsie oder wenn dir Lichtblitze zu schaffen machen: bitte nicht benutzen.", 27))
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
	col.add_child(_line("„Lieber ruhig“ fährt sanfter. Umstellen kannst du das jederzeit in den Einstellungen.", 21, Look.now.dim))
	fill(UI.inset(col, 44, 34))
	scale = Vector3.ONE * (1.0 if worn else 2.0)  # a window shows more around it than eyes see
	position.y = -AREA.y * METRES * 0.5 * scale.y


func _line(text: String, size: int, color := Look.now.ink, font: Font = Look.now.text) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Has it to be put up again? After a second behind one's back or far off, since the headset may
## have lain on the table, and when hands turn up that need it within reach.
func lost(eye: Transform3D, near: bool, delta: float) -> bool:
	var way := global_transform * Vector3(0, AREA.y * METRES * 0.5, 0) - eye.origin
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

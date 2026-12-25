class_name Look
extends RefCounted
## A theme of the menu: its colours and typefaces, and how it draws a line, a word, a frame.
## 0 is black piano lacquer with the signage of a Japanese underground, 1 is Tokyo in neon.

const NAMES: Array[String] = ["Klavierlack", "Tokyo Neon"]

static var now: Look

var id := 0
var neon := false
var ink: Color
var dim: Color
var faint: Color
var tile: Color  # what can be pressed; nearly opaque, because light adds up in the headset
var tile_hot: Color
var lit: Color  # what is active
var lit2: Color
var text: Font
var strong: Font
var title: Font


static func wear(i: int) -> void:
	now = Look.new(i)


func _init(i: int) -> void:
	id = clampi(i, 0, NAMES.size() - 1)
	neon = id == 1
	var plus: Font = load("res://fonts/MPLUS1.ttf")
	if neon:
		ink = Color("eaf4ff")
		dim = Color("98a9e0")
		faint = Color("4a3f96")
		tile = Color("150c33", 0.9)
		tile_hot = Color("2b1a63", 0.95)
		lit = Color("ff2e93")
		lit2 = Color("21e6ff")
		text = _with(load("res://fonts/ChakraPetch-Medium.ttf"), plus)
		strong = _with(load("res://fonts/ChakraPetch-SemiBold.ttf"), plus)
		title = _with(load("res://fonts/TiltNeon.ttf"), plus)
	else:
		ink = Color("f4f4f2")
		dim = Color("a9acb1")
		faint = Color("393c42")
		tile = Color("1c1e22", 0.9)
		tile_hot = Color("2f3238", 0.95)
		lit = Color("f2432f")
		lit2 = Color("f4f4f2")
		text = _weight(plus, 400)
		strong = _weight(plus, 600)
		title = _weight(plus, 300)


static func _weight(font: Font, weight: int) -> Font:
	var v := FontVariation.new()
	v.base_font = font
	v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return v


static func _with(font: Font, spare: Font) -> Font:
	var v := FontVariation.new()
	v.base_font = font
	v.fallbacks = [_weight(spare, 450)]
	return v


## Writes with the baseline at `at`; `width` cuts long text and is what `align` refers to.
func write(c: CanvasItem, at: Vector2, s: String, size: int, color: Color, font: Font = null,
		width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	font = font if font else text
	if width > 0.0:
		s = fit(s, size, font, width)
	c.draw_string(font, at, s, align, width, size, color)


## Shortens with an ellipsis.
func fit(s: String, size: int, font: Font, width: float) -> String:
	if wide(s, size, font) <= width:
		return s
	while s.length() > 1 and wide(s + "…", size, font) > width:
		s = s.left(-1)
	return s.strip_edges() + "…"


func wide(s: String, size: int, font: Font = null) -> float:
	return (font if font else text).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## A word that shines when `power` is up; in lacquer it is simply printed.
func shine(c: CanvasItem, at: Vector2, s: String, size: int, color: Color, font: Font,
		power := 1.0, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	if neon and power > 0.01:
		for ring: Array in [[0.42, 0.05], [0.24, 0.08], [0.11, 0.16]]:
			c.draw_string_outline(font, at, s, align, width, size, int(size * ring[0]),
				Color(color, ring[1] * power))
	c.draw_string(font, at, s, align, width, size,
		color.lerp(Color.WHITE, 0.45 * power) if neon else color)


## A line that is a glowing tube in neon and flat paint in lacquer.
func line(c: CanvasItem, points: PackedVector2Array, color: Color, width: float, power := 1.0) -> void:
	if neon and power > 0.01:
		for ring: Array in [[6.0, 0.05], [3.6, 0.10], [2.0, 0.22]]:
			c.draw_polyline(points, Color(color, ring[1] * power), width * ring[0], true)
	c.draw_polyline(points, color, width, true)
	if neon and power > 0.01:
		c.draw_polyline(points, Color(1, 1, 1, 0.75 * power), width * 0.4, true)


func ring(c: CanvasItem, at: Vector2, radius: float, color: Color, width: float, power := 1.0) -> void:
	var points := PackedVector2Array()
	for i in 49:
		points.append(at + Vector2.from_angle(TAU * i / 48.0) * radius)
	line(c, points, color, width, power)


## The outline of a field: soft corners in lacquer, two cut ones in neon.
func field(r: Rect2, corner := 12.0) -> PackedVector2Array:
	var p := PackedVector2Array()
	if neon:
		var a := r.position
		var b := r.end
		return PackedVector2Array([Vector2(a.x + corner, a.y), Vector2(b.x, a.y), Vector2(b.x, b.y - corner),
			Vector2(b.x - corner, b.y), Vector2(a.x, b.y), Vector2(a.x, a.y + corner), Vector2(a.x + corner, a.y)])
	corner = minf(corner, minf(r.size.x, r.size.y) * 0.5 - 0.5)
	for q in 4:
		var middle := Vector2(r.end.x - corner if q in [0, 3] else r.position.x + corner,
			r.end.y - corner if q < 2 else r.position.y + corner)
		for i in 9:
			p.append(middle + Vector2.from_angle((q + i / 8.0) * PI * 0.5) * corner)
	p.append(p[0])
	return p


func fill(c: CanvasItem, r: Rect2, color: Color, corner := 12.0) -> void:
	if color.a > 0.002:
		var p := field(r, corner)
		p.remove_at(p.size() - 1)
		c.draw_colored_polygon(p, color)

class_name Look
extends RefCounted
## The look of the menu, Tokyo in neon: its colours and typefaces, and how it draws a line,
## a word, a frame.

static var now := Look.new()

var ink := Color("eaf4ff")
var dim := Color("98a9e0")
var faint := Color("4a3f96")
var tile := Color("150c33", 0.9)  # what can be pressed; nearly opaque, because light adds up in the headset
var tile_hot := Color("2b1a63", 0.95)
var lit := Color("ff2e93")  # what is active
var lit2 := Color("21e6ff")
var text := _type("ChakraPetch-Medium")
var strong := _type("ChakraPetch-SemiBold")
var title := _type("TiltNeon")


## M PLUS 1 steps in for characters the others lack, such as Japanese titles.
static func _type(file: String) -> Font:
	var plus := FontVariation.new()
	plus.base_font = load("res://fonts/MPLUS1.ttf")
	plus.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 450}
	var v := FontVariation.new()
	v.base_font = load("res://fonts/%s.ttf" % file)
	v.fallbacks = [plus]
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


## A word that shines when `power` is up.
func shine(c: CanvasItem, at: Vector2, s: String, size: int, color: Color, font: Font,
		power := 1.0, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	if power > 0.01:
		for ring: Array in [[0.42, 0.05], [0.24, 0.08], [0.11, 0.16]]:
			c.draw_string_outline(font, at, s, align, width, size, int(size * ring[0]),
				Color(color, ring[1] * power))
	c.draw_string(font, at, s, align, width, size,
		color.lerp(Color.WHITE, 0.45 * power))


## A line that is a glowing tube.
func line(c: CanvasItem, points: PackedVector2Array, color: Color, width: float, power := 1.0) -> void:
	if power > 0.01:
		for ring: Array in [[6.0, 0.05], [3.6, 0.10], [2.0, 0.22]]:
			c.draw_polyline(points, Color(color, ring[1] * power), width * ring[0], true)
	c.draw_polyline(points, color, width, true)
	if power > 0.01:
		c.draw_polyline(points, Color(1, 1, 1, 0.75 * power), width * 0.4, true)


func ring(c: CanvasItem, at: Vector2, radius: float, color: Color, width: float, power := 1.0) -> void:
	var points := PackedVector2Array()
	for i in 49:
		points.append(at + Vector2.from_angle(TAU * i / 48.0) * radius)
	line(c, points, color, width, power)


## The outline of a field, two corners cut off.
func field(r: Rect2, corner := 12.0) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	return PackedVector2Array([Vector2(a.x + corner, a.y), Vector2(b.x, a.y), Vector2(b.x, b.y - corner),
		Vector2(b.x - corner, b.y), Vector2(a.x, b.y), Vector2(a.x, a.y + corner), Vector2(a.x + corner, a.y)])


func fill(c: CanvasItem, r: Rect2, color: Color, corner := 12.0) -> void:
	if color.a > 0.002:
		var p := field(r, corner)
		p.remove_at(p.size() - 1)
		c.draw_colored_polygon(p, color)

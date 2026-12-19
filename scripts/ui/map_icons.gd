class_name MapIcons
## Smooth map markers shared by the minimap and the world map: each a small
## filled shape with a dark outline, drawn on any CanvasItem.
##   beacon      a crystal in its biome's colour
##   town/home   a rounded tile in the town's colour / a little house
##   quest/side  gold and green diamonds with a white heart
##   rocket      the launch pad
##   lord        a gold crown       stronghold  a stone keep (dim once opened)
##   contact     a round dot        (none)      a portal ring
##   raid        a chest with a keyhole, in the place's colour

const INK := Color(0.02, 0.03, 0.05, 0.92)


static func draw(canvas: CanvasItem, kind: String, at: Vector2, color: Color, scale := 1.0, dim := 1.0) -> void:
	var s := scale
	match kind:
		"beacon":
			var crystal := _poly(at, [Vector2(0, -8), Vector2(4.5, -2), Vector2(0, 5), Vector2(-4.5, -2)], s)
			_outlined(canvas, crystal, color, 2.2 * s)
			canvas.draw_colored_polygon(_poly(at, [Vector2(0, -6), Vector2(2, -2), Vector2(0, -1)], s), Color(1, 1, 1, 0.75))
			canvas.draw_line(at + Vector2(-4, 7) * s, at + Vector2(4, 7) * s, INK, 3.0 * s, true)
		"raid":
			var chest := _rounded(at + Vector2(0, 1) * s, Vector2(6.5, 4.5) * s, 1.4 * s)
			_outlined(canvas, chest, color, 2.2 * s)
			canvas.draw_line(at + Vector2(-6.5, -0.5) * s, at + Vector2(6.5, -0.5) * s, INK, 1.4 * s, true)
			canvas.draw_circle(at + Vector2(0, 1.2) * s, 1.3 * s, INK)
		"contact":
			canvas.draw_circle(at, 4.0 * s, INK)
			canvas.draw_circle(at, 2.8 * s, color)
		"home":
			var house := _poly(at, [Vector2(0, -7), Vector2(6, -1.5), Vector2(4.5, -1.5), Vector2(4.5, 5),
				Vector2(-4.5, 5), Vector2(-4.5, -1.5), Vector2(-6, -1.5)], s)
			_outlined(canvas, house, color, 2.2 * s)
			canvas.draw_rect(Rect2(at + Vector2(-1.2, 1) * s, Vector2(2.4, 4) * s), Color.WHITE)
		"town":
			var tile := _rounded(at, Vector2(5.5, 5.5) * s, 2.0 * s)
			_outlined(canvas, tile, color, 2.2 * s)
			canvas.draw_circle(at, 1.4 * s, Color(1, 1, 1, 0.85))
		"quest", "side":
			var r := (6.5 if kind == "quest" else 5.0) * s
			var diamond := _poly(at, [Vector2(0, -r), Vector2(r, 0), Vector2(0, r), Vector2(-r, 0)], 1.0)
			_outlined(canvas, diamond, color, 2.4 * s)
			canvas.draw_circle(at, r * 0.3, Color.WHITE)
		"rocket":
			var body := _poly(at, [Vector2(0, -9), Vector2(3, -4), Vector2(3, 4), Vector2(5.5, 7), Vector2(-5.5, 7), Vector2(-3, 4), Vector2(-3, -4)], s)
			_outlined(canvas, body, Color("f4efe4"), 2.0 * s)
			canvas.draw_colored_polygon(_poly(at, [Vector2(0, -9), Vector2(3, -4), Vector2(-3, -4)], s), Color("e4553f"))
			canvas.draw_circle(at + Vector2(0, -0.5) * s, 1.5 * s, Color("6ec8ff"))
		"lord":
			var crown := _poly(at, [Vector2(-6.5, 4), Vector2(-6.5, -5), Vector2(-3, -1), Vector2(0, -7),
				Vector2(3, -1), Vector2(6.5, -5), Vector2(6.5, 4)], s)
			_outlined(canvas, crown, Color("edbd52") * Color(dim, dim, dim), 2.2 * s)
			canvas.draw_circle(at + Vector2(0, 1) * s, 1.6 * s, Color("db5451"))
		"stronghold":
			var keep := _poly(at, [Vector2(-6, 6), Vector2(-6, -6), Vector2(-3.5, -6), Vector2(-3.5, -4), Vector2(-1.2, -4),
				Vector2(-1.2, -6), Vector2(1.2, -6), Vector2(1.2, -4), Vector2(3.5, -4), Vector2(3.5, -6), Vector2(6, -6), Vector2(6, 6)], s)
			_outlined(canvas, keep, Color("b4c0cc") * Color(dim, dim, dim), 2.2 * s)
			canvas.draw_rect(Rect2(at + Vector2(-1.6, 1.5) * s, Vector2(3.2, 4.5) * s), Color("3c4656"))
		_:
			canvas.draw_circle(at, 5.2 * s, INK)
			canvas.draw_arc(at, 3.4 * s, 0.0, TAU, 20, color, 2.2 * s, true)
			canvas.draw_circle(at, 1.2 * s, Color.WHITE)


static func _poly(at: Vector2, points: Array, s: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in points: out.append(at + p * s)
	return out


static func _rounded(at: Vector2, half: Vector2, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		var c := at + (half - Vector2.ONE * radius) * corner
		var start := corner.angle() - PI * 0.25
		for i in 4:
			out.append(c + Vector2.from_angle(start + PI * 0.5 * i / 3.0) * radius)
	return out


static func _outlined(canvas: CanvasItem, shape: PackedVector2Array, fill: Color, width: float) -> void:
	canvas.draw_polyline(shape + PackedVector2Array([shape[0]]), INK, width * 2.0, true)
	canvas.draw_colored_polygon(shape, INK)
	canvas.draw_colored_polygon(shape, fill)


## Ring colours of the city map's badges.
const BADGE_COLORS := {anvil = Color("c9ced6"), wizard = Color("a58cff"), mug = Color("f0b04a"), leaf = Color("7fd36a"),
	book = Color("c6f566"), shop = Color("ffd166"), portal = Color("b48cff"), talk = Color("e8eef0"),
	orb = Color("d8c8ff"), tree = Color("8fe07a")}


## A round glass badge with a white glyph: a person or place on the city map.
static func badge(canvas: CanvasItem, kind: String, at: Vector2, alpha := 1.0, scale := 1.0) -> void:
	var ring: Color = BADGE_COLORS.get(kind, Color.WHITE)
	var r := 11.0 * scale
	canvas.draw_circle(at + Vector2(0, 2) * scale, r + 1.5, Color(0, 0, 0, 0.35 * alpha))
	canvas.draw_circle(at, r, Color(UIStyle.BG, 0.9 * alpha))
	canvas.draw_arc(at, r - 1.0, 0, TAU, 32, Color(ring, alpha), 2.2 * scale, true)
	var ink := Color(ring.lerp(Color.WHITE, 0.55), alpha)
	var s := scale
	match kind:
		"anvil":
			canvas.draw_colored_polygon(_poly(at, [Vector2(-6, -3), Vector2(5, -3), Vector2(7, -1), Vector2(2, 0), Vector2(2, 2),
				Vector2(4, 4), Vector2(-4, 4), Vector2(-2, 2), Vector2(-2, 0), Vector2(-6, -1)], s), ink)
		"wizard":
			canvas.draw_colored_polygon(_poly(at, [Vector2(-1, -7), Vector2(3, 2), Vector2(-4, 2)], s), ink)
			canvas.draw_line(at + Vector2(-6, 3) * s, at + Vector2(6, 3) * s, ink, 2.0 * s, true)
			canvas.draw_circle(at + Vector2(0.5, -1) * s, 1.0 * s, Color(ring, alpha))
		"mug":
			canvas.draw_rect(Rect2(at + Vector2(-4.5, -4) * s, Vector2(7, 9) * s), ink)
			canvas.draw_arc(at + Vector2(3, 0.5) * s, 2.6 * s, -PI * 0.5, PI * 0.5, 10, ink, 1.8 * s, true)
			canvas.draw_rect(Rect2(at + Vector2(-4.5, -5.5) * s, Vector2(7, 2) * s), Color(1, 1, 1, alpha))
		"leaf":
			canvas.draw_colored_polygon(_poly(at, [Vector2(0, -7), Vector2(4, -3), Vector2(4, 1), Vector2(0, 6), Vector2(-4, 1), Vector2(-4, -3)], s), ink)
			canvas.draw_line(at + Vector2(0, -5) * s, at + Vector2(0, 6) * s, Color(UIStyle.BG, alpha), 1.2 * s, true)
		"book":
			canvas.draw_colored_polygon(_poly(at, [Vector2(-6, -4), Vector2(-0.5, -3), Vector2(-0.5, 5), Vector2(-6, 4)], s), ink)
			canvas.draw_colored_polygon(_poly(at, [Vector2(0.5, -3), Vector2(6, -4), Vector2(6, 4), Vector2(0.5, 5)], s), ink)
		"shop":
			canvas.draw_circle(at, 5.5 * s, ink)
			canvas.draw_arc(at, 3.6 * s, 0, TAU, 16, Color(UIStyle.BG, alpha), 1.4 * s, true)
		"portal":
			canvas.draw_arc(at, 5.5 * s, 0, TAU, 24, ink, 2.4 * s, true)
			canvas.draw_circle(at, 2.0 * s, Color(ring, alpha))
		"orb":
			canvas.draw_circle(at, 6.5 * s, Color(ring, 0.35 * alpha))
			canvas.draw_circle(at, 4.5 * s, ink)
			canvas.draw_circle(at + Vector2(-1.5, -1.5) * s, 1.4 * s, Color(1, 1, 1, alpha))
		"tree":
			canvas.draw_rect(Rect2(at + Vector2(-1, 1) * s, Vector2(2, 5) * s), ink)
			canvas.draw_circle(at + Vector2(0, -2) * s, 5.0 * s, ink)
		_:  # talk: a speech bubble
			canvas.draw_colored_polygon(_rounded(at + Vector2(0, -1) * s, Vector2(6, 4.2) * s, 2.0 * s), ink)
			canvas.draw_colored_polygon(_poly(at, [Vector2(-3, 2), Vector2(-4.5, 6), Vector2(0, 2.5)], s), ink)

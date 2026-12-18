class_name HousePlanner
extends Control
## The House screen's Planner: one floor of the house (or the yard) seen from
## above, drawn from the house layout (scripts/fellowship/house_layouts.json):
## rooms, walls, the door, the stairs, and every spot with what stands there.
## Drag a piece onto another spot to move it (a swap when both fit); click a
## spot to see it in the side panel. Spots of a later tier show their lock.

signal selected(slot_id: String)
signal move_requested(from_slot: String, to_slot: String)

const SPOT := {S = 1.3, M = 1.9, L = 2.7, XL = 3.4, bench = 1.9, yard = 3.0}

var floor_name := "ground"  # ground, upper or yard
var tier := 1
var picked := ""
var accent := Color("5fe3c0")
var _scale := 30.0
var _offset := Vector2.ZERO
var _hover := ""
var _press := ""
var _press_at := Vector2.ZERO
var _dragging := false
var _mouse := Vector2.ZERO
var _clock := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(queue_redraw)


func _process(delta: float) -> void:
	_clock += delta
	queue_redraw()


func _lay() -> Dictionary:
	return FellowshipHouse.layout(maxi(1, tier))


func _slots() -> Dictionary:
	return FellowshipClient.data().get("slots", {})


## The spots shown on this floor, open or not.
func _spot_ids() -> Array[String]:
	var out: Array[String] = []
	var anchors: Dictionary = FellowshipHouse.layout(FellowshipCatalog.max_tier()).get("slots", {})
	for id: String in anchors:
		var s := FellowshipCatalog.slot(id)
		if s.is_empty(): continue
		var yard := str(s.get("area", "")) == "yard"
		if floor_name == "yard":
			if yard: out.append(id)
		elif not yard and (int(s.get("floor", 0)) == 1) == (floor_name == "upper"):
			out.append(id)
	return out


## A spot's anchor: this tier's when it is open, else the largest house's.
func _anchor(id: String) -> Array:
	var a: Variant = _lay().get("slots", {}).get(id)
	if a is Array: return a
	return FellowshipHouse.layout(FellowshipCatalog.max_tier()).get("slots", {}).get(id, [0, 0, 0])


func _open(id: String) -> bool:
	return FellowshipCatalog.slot_tier(id) <= tier and _lay().get("slots", {}).has(id)


func _bounds() -> Rect2:
	var lay := _lay()
	var fp: Array = lay.get("footprint", [-12, -8, -2, 2])
	var r := Rect2(Vector2(float(fp[0]), float(fp[1])), Vector2(float(fp[2]) - float(fp[0]), float(fp[3]) - float(fp[1])))
	if floor_name == "yard":
		r = r.merge(Rect2(-24, -24, 48, 48))
	for id: String in _spot_ids():
		if not _open(id): continue
		var a := _anchor(id)
		r = r.expand(Vector2(float(a[0]), float(a[2])))
	return r.grow(2.0)


func _fit() -> void:
	var b := _bounds()
	_scale = minf((size.x - 40.0) / maxf(b.size.x, 1.0), (size.y - 40.0) / maxf(b.size.y, 1.0))
	_offset = size * 0.5 - b.get_center() * _scale


func _to_screen(p: Vector2) -> Vector2:
	return _offset + p * _scale


func _spot_rect(id: String) -> Rect2:
	var a := _anchor(id)
	var s := FellowshipCatalog.slot(id)
	var w := float(SPOT.get(str(s.get("size", "S")), 1.5))
	if id == "pet_yard" and a.size() >= 6:
		var rect := Rect2(Vector2(float(a[0]) - float(a[4]) * 0.5, float(a[2]) - float(a[5]) * 0.5), Vector2(float(a[4]), float(a[5])))
		return Rect2(_to_screen(rect.position), rect.size * _scale)
	var px := maxf(w * _scale, 54.0)
	var c := _to_screen(Vector2(float(a[0]), float(a[2])))
	return Rect2(c - Vector2(px, px) * 0.5, Vector2(px, px))


func _spot_at(p: Vector2) -> String:
	var best := ""
	var best_area := INF
	for id: String in _spot_ids():
		var r := _spot_rect(id)
		if r.has_point(p) and r.get_area() < best_area:
			best = id
			best_area = r.get_area()
	return best


## Whether the piece in `from` may go to `to` (swapping when `to` is taken).
func can_drop(from: String, to: String) -> bool:
	if from == "" or to == "" or from == to or not _open(to): return false
	var slots := _slots()
	var c := str(slots.get(from, {}).get("c", ""))
	if c == "" or not FellowshipCatalog.fits(c, to): return false
	var other := str(slots.get(to, {}).get("c", ""))
	if other == "": return true
	return not FellowshipCatalog.construction(other).get("fixed", false) and FellowshipCatalog.fits(other, from)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
		_hover = _spot_at(_mouse)
		if _press != "" and not _dragging and _mouse.distance_to(_press_at) > 6.0:
			var c := str(_slots().get(_press, {}).get("c", ""))
			if c != "" and not FellowshipCatalog.construction(c).get("fixed", false) and FellowshipClient.can("decorate"):
				_dragging = true
				GameAudio.play("ui.hover", Vector3.INF, {cooldown = 0.05})
		mouse_default_cursor_shape = Control.CURSOR_DRAG if _dragging else Control.CURSOR_POINTING_HAND if _hover != "" else Control.CURSOR_ARROW
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press = _spot_at(event.position)
			_press_at = event.position
			_dragging = false
		else:
			var over := _spot_at(event.position)
			if _dragging:
				if can_drop(_press, over): move_requested.emit(_press, over)
			elif _press != "" and over == _press:
				GameAudio.play("ui.click", Vector3.INF, {cooldown = 0.05})
				selected.emit(_press)
			_press = ""
			_dragging = false
		accept_event()


func _draw() -> void:
	_fit()
	var lay := _lay()
	var font := UIStyle.font()
	# A faint metre grid.
	var b := _bounds()
	for x in range(floori(b.position.x), ceili(b.end.x) + 1, 2):
		draw_line(_to_screen(Vector2(x, b.position.y)), _to_screen(Vector2(x, b.end.y)), Color(1, 1, 1, 0.025), 1.0)
	for z in range(floori(b.position.y), ceili(b.end.y) + 1, 2):
		draw_line(_to_screen(Vector2(b.position.x, z)), _to_screen(Vector2(b.end.x, z)), Color(1, 1, 1, 0.025), 1.0)
	var fp: Array = lay.get("footprint", [-12, -8, -2, 2])
	var house := Rect2(_to_screen(Vector2(float(fp[0]), float(fp[1]))), Vector2(float(fp[2]) - float(fp[0]), float(fp[3]) - float(fp[1])) * _scale)
	if floor_name == "yard":
		# The plot, its lawn and the house as a block.
		draw_style_box(UIStyle.flat(Color("2f4a2c", 0.55), Color.TRANSPARENT, 10, 0), Rect2(_to_screen(Vector2(-24, -24)), Vector2(48, 48) * _scale))
		draw_style_box(UIStyle.flat(Color("6b5a48", 0.85), Color.TRANSPARENT, 4, 0), house)
		draw_string(UIStyle.heading_font(), house.get_center() + Vector2(-60, 10), "THE HOUSE", HORIZONTAL_ALIGNMENT_CENTER, 120, 26, Color(UIStyle.TEXT, 0.7))
	else:
		var y := 3.5 if floor_name == "upper" else 0.0
		draw_style_box(UIStyle.flat(Color(0, 0, 0, 0.25), Color.TRANSPARENT, 4, 0), house.grow(4))
		for r: Array in lay.get("inside", []):
			if absf(float(r[4]) - y) > 0.5: continue
			var room := Rect2(_to_screen(Vector2(float(r[0]), float(r[1]))), Vector2(float(r[2]) - float(r[0]), float(r[3]) - float(r[1])) * _scale)
			draw_rect(room, Color("b98d5c", 0.55))
			# Floor boards.
			var step := maxf(_scale * 0.5, 8.0)
			var x := room.position.x + step
			while x < room.end.x:
				draw_line(Vector2(x, room.position.y), Vector2(x, room.end.y), Color(0, 0, 0, 0.08), 1.0)
				x += step
		# Walls of this storey.
		for c: Array in lay.get("colliders", []):
			var cy := float(c[1])
			if float(c[4]) < 1.2 or cy < y or cy > y + 3.4: continue
			var wall := Rect2(_to_screen(Vector2(float(c[0]) - float(c[3]) * 0.5, float(c[2]) - float(c[5]) * 0.5)), Vector2(float(c[3]), float(c[5])) * _scale)
			if wall.size.x > house.size.x * 0.9 and wall.size.y > house.size.y * 0.9: continue
			draw_rect(wall, Color("2a2220"))
		for s: Array in lay.get("stairs", []):
			var st := Rect2(_to_screen(Vector2(float(s[0]), float(s[1]))), Vector2(float(s[2]) - float(s[0]), float(s[3]) - float(s[1])) * _scale)
			draw_rect(st, Color(1, 1, 1, 0.08))
			var n := 8
			for i in n:
				var yy := st.position.y + st.size.y * (i + 0.5) / n
				draw_line(Vector2(st.position.x, yy), Vector2(st.end.x, yy), Color(1, 1, 1, 0.18), 1.5)
			draw_string(font, st.get_center() + Vector2(-40, 5), "STAIRS", HORIZONTAL_ALIGNMENT_CENTER, 80, 13, Color(UIStyle.TEXT, 0.6))
		if floor_name == "ground":
			var door: Array = lay.get("door", [-8, 0, 1])
			var dp := _to_screen(Vector2(float(door[0]), float(fp[3])))
			draw_rect(Rect2(dp - Vector2(0.9 * _scale, 4), Vector2(1.8 * _scale, 8)), Color("c6f566", 0.8))
			draw_string(font, dp + Vector2(-50, 26), "DOOR", HORIZONTAL_ALIGNMENT_CENTER, 100, 14, Color(UIStyle.ACCENT, 0.8))
	# The spots.
	var slots := _slots()
	var drag_c := str(slots.get(_press, {}).get("c", "")) if _dragging else ""
	for id: String in _spot_ids():
		_draw_spot(id, slots.get(id, {}), drag_c)
	# The piece being dragged follows the mouse.
	if _dragging and drag_c != "":
		var tex := HouseScreen.thumb(drag_c, int(slots.get(_press, {}).get("lvl", 1)))
		var r := _spot_rect(_press)
		var at := Rect2(_mouse - r.size * 0.5, r.size)
		draw_style_box(UIStyle.flat(Color(accent, 0.35), Color.TRANSPARENT, 8, 0), at.grow(4))
		if tex: draw_texture_rect(tex, at, false, Color(1, 1, 1, 0.9))


func _draw_spot(id: String, here: Dictionary, drag_c: String) -> void:
	var r := _spot_rect(id)
	var font := UIStyle.font()
	var open := _open(id)
	var c := str(here.get("c", ""))
	var lvl := int(here.get("lvl", 0))
	var hover := id == _hover
	if not open:
		# A later tier's spot shows only where this house already reaches.
		if floor_name != "yard":
			var fp: Array = _lay().get("footprint", [-12, -8, -2, 2])
			var a := _anchor(id)
			if float(a[0]) < float(fp[0]) or float(a[0]) > float(fp[2]) or float(a[2]) < float(fp[1]) or float(a[2]) > float(fp[3]): return
		draw_style_box(UIStyle.flat(Color(0, 0, 0, 0.25), Color.TRANSPARENT, 6, 0), r)
		draw_string(font, r.get_center() + Vector2(-r.size.x * 0.5, 5), "TIER %d" % FellowshipCatalog.slot_tier(id), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, Color(UIStyle.TEXT_DIM, 0.6))
		return
	var fill := Color(1, 1, 1, 0.06)
	if _dragging:
		if id == _press: fill = Color(1, 1, 1, 0.02)
		elif can_drop(_press, id): fill = Color(accent, 0.3 if hover else 0.16)
		else: fill = Color(0, 0, 0, 0.2)
	elif hover: fill = Color(1, 1, 1, 0.12)
	draw_style_box(UIStyle.flat(fill, Color.TRANSPARENT, 8, 0), r)
	if id == picked: draw_rect(r.grow(3), accent, false, 2.5)
	if c == "":
		# An empty spot: a dashed edge and its size.
		_dashed(r.grow(-3), Color(1, 1, 1, 0.25))
		var size_name := str(HouseScreen.SIZE_NAMES.get(str(FellowshipCatalog.slot(id).get("size", "S")), "")).to_upper()
		draw_string(font, r.get_center() + Vector2(-r.size.x * 0.5, 5), "+ " + size_name, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, Color(UIStyle.TEXT_DIM, 0.8))
		return
	if _dragging and id == _press: return
	var tex := HouseScreen.thumb(c, maxi(1, lvl))
	var inner := r.grow(-4)
	if id == "pet_yard":
		_dashed(r.grow(-2), Color("c9a46a", 0.8))
		var s := minf(inner.size.x, inner.size.y) * 0.5
		inner = Rect2(r.get_center() - Vector2(s, s) * 0.5, Vector2(s, s))
	if tex: draw_texture_rect(tex, inner, false, Color(1, 1, 1, 0.55) if lvl <= 0 else Color.WHITE)
	if lvl <= 0:
		draw_string(font, r.position + Vector2(0, r.size.y - 6), "BUILDING", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, FellowshipUI.BUILD_COLOR)
	if bool(here.get("fresh", false)):
		var pulse := 0.5 + 0.5 * sin(_clock * 4.0)
		draw_rect(r.grow(4 + pulse * 3), Color("7dffa8", 0.5 + pulse * 0.4), false, 2.5)
		draw_string(UIStyle.heading_font(), r.position + Vector2(0, -8), "NEW", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 18, Color("7dffa8"))
	if hover or id == picked:
		var name := str(FellowshipCatalog.construction(c).get("name", c))
		var text := name + ("  %d" % lvl if lvl > 0 and FellowshipCatalog.max_level(c) > 1 else "")
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 16
		var at := Vector2(r.get_center().x - w * 0.5, r.end.y + 6)
		draw_style_box(UIStyle.flat(Color(UIStyle.BG, 0.92), Color.TRANSPARENT, 4, 0), Rect2(at, Vector2(w, 24)))
		draw_string(font, at + Vector2(8, 17), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UIStyle.TEXT)


func _dashed(r: Rect2, color: Color) -> void:
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
	for i in 4:
		draw_dashed_line(corners[i], corners[i + 1], color, 1.5, 6.0)

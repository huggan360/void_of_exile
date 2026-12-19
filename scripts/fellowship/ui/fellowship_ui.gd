class_name FellowshipUI
extends RefCounted
## Small shared pieces for the fellowship panels.

const BUILD_COLOR := Color("8fd4ff")  # timers running
const READY_COLOR := Color("ffd84a")  # ready to claim


## A text field stops the player walking while it has focus.
static func bind_typing(field: LineEdit) -> void:
	field.focus_entered.connect(func() -> void: _set_typing(field, true))
	field.focus_exited.connect(func() -> void: _set_typing(field, false))
	field.tree_exiting.connect(func() -> void: _set_typing(field, false))


static func _set_typing(node: Node, value: bool) -> void:
	if not node.is_inside_tree(): return
	var player := node.get_tree().get_first_node_in_group("local_player")
	if player and "typing" in player:
		player.typing = value
		if value and player.has_method("_cancel_weapon_actions"): player._cancel_weapon_actions()


## "Tier 3: Wizard's Residence", "Alchemy Table, level 2", "Research: Swift Hands II".
static func project_title(key: String, project: Dictionary) -> String:
	match str(project.get("kind", "")):
		"tier":
			var n := int(project.get("target", 0))
			return "House tier %d: %s" % [n, FellowshipCatalog.tier(n).get("name", "")]
		"research":
			var r: Dictionary = FellowshipCatalog.research_defs().get(str(project.get("target", "")), {})
			return "Research: %s %s" % [r.get("name", "?"), roman(int(project.get("to_level", 1)))]
		"build":
			return "New %s" % FellowshipCatalog.construction(str(project.get("target", ""))).get("name", "construction")
		"upgrade":
			var c := str(FellowshipClient.data().get("slots", {}).get(key, {}).get("c", project.get("target", "")))
			return "%s to level %d" % [FellowshipCatalog.construction(c).get("name", "?"), int(project.get("to_level", 2))]
	return "Project"


## "just now", "5 min ago", "3 h ago", "2 days ago".
static func ago(t: float) -> String:
	if t <= 0.0: return ""
	var s := maxf(0.0, FellowshipClient.now() - t)
	if s < 60: return "just now"
	if s < 3600: return "%d min ago" % int(s / 60)
	if s < 86400: return "%d h ago" % int(s / 3600)
	return "1 day ago" if s < 172800 else "%d days ago" % int(s / 86400)


static func roman(n: int) -> String:
	return ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII"][clampi(n, 0, 8)]


## A short status line for a project and its colour.
static func project_status(project: Dictionary) -> Array:
	match FellowshipClient.project_state(project):
		"funding": return ["Not fully paid", UIStyle.BAD]
		"waiting": return ["Waiting for a free builder", UIStyle.TEXT_DIM]
		"building": return ["%s left" % FellowshipCatalog.duration_text(FellowshipClient.time_left(project)), BUILD_COLOR]
		"ready": return ["Ready to claim", READY_COLOR]
	return ["", UIStyle.TEXT_DIM]


## Progress 0..1 of a project: gathering, then the build timer.
static func project_progress(project: Dictionary) -> float:
	var state := FellowshipClient.project_state(project)
	if state in ["funding", "waiting"]: return FellowshipClient.paid_fraction(project)
	var start := float(project.get("started", 0.0))
	var end := float(project.get("ends", 0.0))
	if end <= start: return 1.0
	return clampf((FellowshipClient.now() - start) / (end - start), 0.0, 1.0)


## The item list of a cost as small icon+count chips (and the Dots first).
static func cost_chips(cost: Dictionary, have: Dictionary = {}, font := 16) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if int(cost.get("dots", 0)) > 0:
		row.add_child(DotsCounter.amount(int(cost.dots), font))
	var items: Dictionary = cost.get("items", {})
	for id: String in items:
		row.add_child(item_chip(id, int(items[id]), int(have.get(id, 0 if not have.is_empty() else -1)), font))
	if row.get_child_count() == 0: row.add_child(UIStyle.label("Free", font, UIStyle.TEXT_DIM))
	return row


## An item icon with "have/need" or "xN".
static func item_chip(id: String, need: int, have := -1, font := 16) -> HBoxContainer:
	var chip := HBoxContainer.new()
	chip.add_theme_constant_override("separation", 5)
	chip.mouse_filter = Control.MOUSE_FILTER_PASS
	var icon := TextureRect.new()
	icon.texture = icon_of(id)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(26, 26)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	chip.add_child(icon)
	var text := "x%d" % need if have < 0 else "%d/%d" % [mini(have, need), need]
	var color := UIStyle.TEXT if have < 0 or have >= need else UIStyle.BAD
	var label := UIStyle.label(text, font, color)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_child(label)
	var item := Items.make(id) if Items.exists(id) else null
	chip.tooltip_text = item.item_name if item else id
	return chip


static func icon_of(id: String) -> Texture2D:
	var path := "res://items/textures/%s.png" % id
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## How many of each item id the local player carries (backpack and quickslots).
static func carried(stats: PlayerStats) -> Dictionary:
	# Never empty, so cost chips always compare ("0/2" for what you lack).
	var out := {_counted = 0}
	if stats == null: return out
	for inventory: Array in [stats.backpack, stats.quick]:
		for item: Item in inventory:
			if item and item.infusion == "": out[item.id] = int(out.get(item.id, 0)) + item.count
	return out


## A thin rounded progress bar.
class Bar:
	extends Control
	var value := 0.0
	var color := UIStyle.ACCENT
	func _init(height := 8.0) -> void:
		custom_minimum_size.y = height
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func set_value(v: float, c: Color) -> void:
		if is_equal_approx(v, value) and c == color: return
		value = v
		color = c
		queue_redraw()
	func _draw() -> void:
		var r := size.y * 0.5
		draw_style_box(UIStyle.flat(Color(1, 1, 1, 0.08), Color.TRANSPARENT, int(r), 0), Rect2(Vector2.ZERO, size))
		if value > 0.0:
			draw_style_box(UIStyle.flat(color, Color.TRANSPARENT, int(r), 0), Rect2(Vector2.ZERO, Vector2(maxf(size.y, size.x * value), size.y)))

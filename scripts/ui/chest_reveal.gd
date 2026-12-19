class_name ChestReveal
extends Control
## A raid chest opening (docs/RAIDS.md): its items turn over one at a time in a row
## of glass slots under the middle of the screen, each in its rarity's colour and with
## its own sound (RaidLoot.rarity), the rarest after a short held breath. Then it
## fades on its own; the items wait in the chest (the bag panel) to be taken.
## Never takes the mouse.

const SLOT := 68.0
const STEP := 0.55
const HOLD := 2.4
## Party members this far from the chest get a line in the toasts instead.
const NEAR := 20.0

var bag_id := 0
var opener := ""
var _items: Array = []
var _type := "cache"
var _slots: Array[Panel] = []
var _row := HBoxContainer.new()
var _title: Label
var _sub: Label
var _t := 0.0
var _shown := 0
var _next := 0.6
var _done_at := -1.0


static func show_for(world: Node3D, p_bag_id: int, who: String) -> void:
	var record := GameServer.bag(p_bag_id)
	var player: Node3D = world.get_tree().get_first_node_in_group("local_player") as Node3D
	if not record.is_empty() and player and (record.pos as Vector3).distance_to(player.global_position) > NEAR:
		var hud: Hud = world.get_tree().get_first_node_in_group("hud") as Hud
		if hud: hud.toasts.push("%s opened a %s." % [who, LootBag.display_name(str(record.type))], LootBag.title_color(str(record.type)), 4.0)
		return
	for old: Node in world.get_tree().get_nodes_in_group("chest_reveal"): old.queue_free()
	var reveal := ChestReveal.new()
	reveal.bag_id = p_bag_id
	reveal.opener = who
	GameScreen.mount(world.get_tree().root, reveal, 55)


func _ready() -> void:
	add_to_group("chest_reveal")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UIStyle.theme()
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.anchor_left = 0.5
	column.anchor_right = 0.5
	column.anchor_top = 0.6
	column.anchor_bottom = 0.6
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	_title = UIStyle.heading("", 30, UIStyle.TEXT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 10)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_row)
	_sub = UIStyle.label("", UIStyle.SIZE_SMALL, UIStyle.TEXT_DIM)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_sub)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)


func _load() -> bool:
	var record := GameServer.bag(bag_id)
	if record.is_empty(): return false
	_type = str(record.type)
	_items = (record.items as Array).filter(func(i: Variant) -> bool: return i != null)
	_title.text = LootBag.display_name(_type).to_upper()
	_title.add_theme_color_override("font_color", LootBag.title_color(_type))
	for i in _items.size(): _slots.append(_slot())
	return true


func _slot() -> Panel:
	var slot := Panel.new()
	slot.custom_minimum_size = Vector2(SLOT, SLOT)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UIStyle.flat(Color(UIStyle.BG_LIGHT, 0.92), Color.TRANSPARENT, 8, 0)
	box.shadow_color = Color(0, 0, 0, 0.3)
	box.shadow_size = 8
	slot.add_theme_stylebox_override("panel", box)
	slot.set_meta("ui_glass", true)
	var mark := UIStyle.heading("?", 26, Color(UIStyle.TEXT_DIM, 0.45))
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mark.name = "Mark"
	slot.add_child(mark)
	slot.pivot_offset = Vector2(SLOT, SLOT) * 0.5
	_row.add_child(slot)
	return slot


func _process(delta: float) -> void:
	_t += delta
	if _slots.is_empty():
		if not _load():
			if _t > 3.0: queue_free()
			return
	if _shown < _items.size() and _t >= _next:
		_reveal(_shown)
		_shown += 1
		if _shown < _items.size():
			# A held breath before something rare.
			var coming := RaidLoot.rarity(_items[_shown])
			_next = _t + (STEP + 0.45 if coming >= 3 else STEP)
		else:
			_done_at = _t
			_sub.text = "Opened by %s" % opener
	if _done_at >= 0.0 and _t > _done_at + HOLD:
		_done_at = INF
		var tween := create_tween()
		tween.tween_property(self, "modulate:a", 0.0, 0.5)
		tween.tween_callback(queue_free)


func _reveal(i: int) -> void:
	var item: Item = _items[i]
	var slot := _slots[i]
	var rarity := RaidLoot.rarity(item)
	var tint: Color = RaidLoot.RARITY_COLORS[rarity]
	slot.get_node("Mark").queue_free()
	var box := UIStyle.flat(Color(tint.darkened(0.55), 0.95), Color.TRANSPARENT, 8, 0)
	box.border_width_bottom = 4
	box.border_color = tint
	box.shadow_color = Color(tint, 0.25 + rarity * 0.12)
	box.shadow_size = 6 + rarity * 5
	slot.add_theme_stylebox_override("panel", box)
	var icon := ItemIcon.new()
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 10
	icon.offset_top = 10
	icon.offset_right = -10
	icon.offset_bottom = -10
	icon.show_item(item)
	slot.add_child(icon)
	if item.count > 1:
		var count := UIStyle.label(str(item.count), UIStyle.SIZE_SMALL, UIStyle.TEXT)
		count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		count.offset_left = -26
		count.offset_top = -24
		count.offset_right = -6
		count.offset_bottom = -2
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		slot.add_child(count)
	slot.tooltip_text = item.item_name
	slot.scale = Vector2(1.35, 1.35)
	var tween := create_tween()
	tween.tween_property(slot, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_sub.text = item.item_name
	_sub.add_theme_color_override("font_color", tint)
	GameAudio.play(RaidLoot.RARITY_SOUNDS[rarity])

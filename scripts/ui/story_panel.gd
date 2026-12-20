class_name StoryPanel
extends PanelContainer
## Story items' own slots (PlayerStats.story), under the backpack card while the backpack
## is open from Tab or at a chest, never beside the smith, a shop or a trader. Yellow
## translucent glass. As many slots as story items carried, plus room for the story items
## in the chest you stand at; gone when there are none. Story items never go in the
## backpack: drag or double-click them here from a story chest.

signal item_hovered(item: Item)
signal item_unhovered

const COLUMNS := 8
const TINT := Color("ffd25a")

var stats: PlayerStats
## The bag the backpack is open at (HUD), for the story items still to take from it.
var bag: LootBag
var _slots: Array[ItemSlot] = []
var _grid := GridContainer.new()


func _init(p_stats: PlayerStats) -> void:
	stats = p_stats


func _ready() -> void:
	var box := UIStyle.flat(Color(TINT.darkened(0.55), 0.62), Color.TRANSPARENT, 10, 12)
	box.border_width_top = 3
	box.border_color = Color(TINT, 0.9)
	add_theme_stylebox_override("panel", box)
	set_meta("ui_glass", true)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	column.add_child(UIStyle.heading("Story items", UIStyle.SIZE_LARGE, TINT))
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	column.add_child(_grid)
	stats.changed.connect(refresh)
	GameServer.bag_changed.connect(func(_id: int) -> void: refresh())
	hide()


## Story items still in the chest you stand at.
func _waiting() -> int:
	if bag == null or not is_instance_valid(bag): return 0
	var record := GameServer.bag(bag.bag_id)
	if record.is_empty(): return 0
	return (record.items as Array).filter(func(i: Variant) -> bool: return i != null and (i as Item).is_story()).size()


## How many slots to show (0 hides the card).
func wanted() -> int:
	var carried := stats.story.filter(func(i: Variant) -> bool: return i != null).size()
	return carried + _waiting()


func refresh() -> void:
	var count := wanted()
	while _slots.size() < count:
		var slot := ItemSlot.new("", stats, {kind = "story", key = _slots.size()})
		slot.hovered.connect(func(_s: ItemSlot, item: Item) -> void: item_hovered.emit(item))
		slot.unhovered.connect(func() -> void: item_unhovered.emit())
		slot.modulate = Color(1.0, 0.97, 0.85)
		_grid.add_child(slot)
		_slots.append(slot)
	while _slots.size() > count:
		_slots.pop_back().queue_free()
	for i in _slots.size():
		_slots[i].place = {kind = "story", key = i}
		_slots[i].set_item(stats.story[i] if i < stats.story.size() else null)

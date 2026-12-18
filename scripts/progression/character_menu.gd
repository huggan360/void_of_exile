class_name CharacterMenu
extends Control
## Full-screen dossier: live character, real inventory, Legacy, round local map.
var hud: Hud
var stats: PlayerStats
var player: Player
var tab := 0
var _pages: Array[Control] = []
var _tabs: Array[Button] = []
var _avatar: CharacterAvatar
var _name := UIStyle.heading("", 34)
var _level := UIStyle.label("", 18, UIStyle.TEXT_DIM)
var _badge := TextureRect.new()
var _blessing_name := UIStyle.rich("", 16)
var _gear: Dictionary = {}
var _map_host := Control.new()
var _map_page := VBoxContainer.new()
var _map_note := UIStyle.label("", 18, UIStyle.TEXT_DIM)
var _map_saved_visible := false
var _map_embedded := false
var _map_3d := false  # the tab shows WorldMap3D, not the round minimap
var _star_chart: SpaceMap  # in space: the tab holds the star chart
var _chart_parent: Node
var _inventory: InventoryPanel
var _stats: StatsPanel
var _character_flow := HFlowContainer.new()
var _stats_timer := 0.0
var _reward_stats := UIStyle.rich("", 16)
var _fellowship := FellowshipView.new()
var _fellowship_page: Control
var _fields: ShaderMaterial
const TAB_NAMES := ["Character", "Legacy Tree", "Map", "Fellowship"]
const FELLOWSHIP_TAB := 3

class PortraitStage extends Control:
	func _draw() -> void:
		var center := Vector2(size.x*.5, size.y*.70)
		for i in 4:
			var radius := minf(size.x*.42, 170.0) - i*12.0
			draw_arc(center, radius, 0, TAU, 80, Color(UIStyle.ACCENT, .04 + float(i)*.01), 2.0)
		for i in 16:
			var a := TAU*float(i)/16.0
			var r := minf(size.x*.42, 170.0)
			var p := center + Vector2.from_angle(a)*r
			draw_rect(Rect2(p-Vector2.ONE*2.0, Vector2.ONE*4.0), Color(UIStyle.ACCENT, .35))

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 30
	var background := ColorRect.new()
	var glass := ShaderMaterial.new()
	glass.shader = preload("res://shaders/menu_fields.gdshader")
	_fields = glass
	background.material = glass
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	var copy := BackBufferCopy.new()
	copy.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(copy)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + edge, 48 if edge in ["left", "right"] else 26)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	margin.add_child(column)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 14)
	for i in TAB_NAMES.size():
		var button := UIStyle.button(TAB_NAMES[i])
		button.custom_minimum_size = Vector2(220, 54)
		# The fellowship's tab is fellowship red when chosen, like its screens.
		UIStyle.button_styles(button,"fellowship_tab" if i == FELLOWSHIP_TAB else "tab")
		button.add_theme_font_size_override("font_size", 22)
		button.toggle_mode = true
		button.pressed.connect(show_tab.bind(i))
		tabs.add_child(button)
		_tabs.append(button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(spacer)
	tabs.add_child(LegacyCounter.new())
	var close_button := UIStyle.button("Close  [" + AppSettings.binding_text("character") + "]")
	close_button.pressed.connect(close)
	tabs.add_child(close_button)
	column.add_child(tabs)
	var body := Control.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)
	var character := _make_character()
	var legacy := LegacyPanel.new()
	_pages = [character, legacy, _make_map(), _make_fellowship()]
	for page in _pages:
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		body.add_child(page)
	Legacy.changed.connect(refresh)
	stats.changed.connect(refresh)
	resized.connect(_fit_layout)
	hide()

func _make_character() -> Control:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_character_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_character_flow.add_theme_constant_override("h_separation", 30)
	_character_flow.add_theme_constant_override("v_separation", 25)
	scroll.add_child(_character_flow)
	var portrait := VBoxContainer.new()
	portrait.custom_minimum_size.x = 350
	portrait.add_theme_constant_override("separation", 10)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	portrait.add_child(_name)
	portrait.add_child(_level)
	var stage := PortraitStage.new()
	stage.custom_minimum_size = Vector2(350, 440)
	_avatar = CharacterAvatar.new(stats.class_id, 350, true)
	_avatar.full_body = true
	_avatar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(_avatar)
	portrait.add_child(stage)
	_badge.texture = LegacyArt.blessed_badge()
	_badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_badge.stretch_mode = TextureRect.STRETCH_SCALE
	_badge.custom_minimum_size = Vector2(210, 54)
	_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var blessed := UIStyle.heading("Blessed", 25, Color("fff0c1"))
	blessed.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blessed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	blessed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge.add_child(blessed)
	portrait.add_child(_badge)
	_blessing_name.custom_minimum_size.x = 350
	portrait.add_child(_blessing_name)
	_character_flow.add_child(portrait)
	var inventory_column := VBoxContainer.new()
	inventory_column.custom_minimum_size.x = 620
	inventory_column.add_theme_constant_override("separation", 18)
	inventory_column.add_child(UIStyle.heading("Equipment", 25))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	for slot: String in PlayerStats.GEAR_SLOTS:
		var cell := VBoxContainer.new()
		var label := UIStyle.label(slot.capitalize(), 16, UIStyle.GOLD)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(label)
		var item := ItemSlot.new(slot.capitalize(), stats, {kind = "gear", key = slot})
		item.hovered.connect(func(_slot: ItemSlot, value: Item) -> void: hud._tooltip.show_item(value))
		item.unhovered.connect(hud._tooltip.hide)
		_gear[slot] = item
		cell.add_child(item)
		row.add_child(cell)
	inventory_column.add_child(row)
	_inventory = InventoryPanel.new(stats)
	_inventory.item_hovered.connect(hud._tooltip.show_item)
	_inventory.item_unhovered.connect(hud._tooltip.hide)
	inventory_column.add_child(_inventory)
	_inventory.ready.connect(func() -> void: _inventory.add_theme_stylebox_override("panel", UIStyle.content_panel(0)))
	inventory_column.add_child(UIStyle.heading("Fortune", 22))
	_reward_stats.custom_minimum_size.x = 570
	inventory_column.add_child(_reward_stats)
	_character_flow.add_child(inventory_column)
	_stats = StatsPanel.new(stats)
	_stats.expanded_notes = true
	_stats.custom_minimum_size.x = 510
	_stats.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_character_flow.add_child(_stats)
	_stats.ready.connect(func() -> void: _stats.add_theme_stylebox_override("panel", UIStyle.content_panel(0)))
	return scroll

func _make_fellowship() -> Control:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_fellowship.dialog_host = self
	scroll.add_child(_fellowship)
	_fellowship_page = scroll
	return scroll

func _make_map() -> Control:
	_map_page.add_theme_constant_override("separation", 8)
	_map_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_host.resized.connect(fit_map)
	_map_page.add_child(_map_host)
	_map_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_map_page.add_child(_map_note)
	var chart := UIStyle.button("Open Astral chart")
	chart.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	chart.pressed.connect(func() -> void:
		close()
		if player.spatial_controller is SpaceTraversal: (player.spatial_controller as SpaceTraversal).toggle_map())
	chart.visible = false  # the star chart now fills the tab in space
	_map_page.add_child(chart)
	return _map_page

func open(index := 0) -> void:
	if hud.account_bar.is_open(): hud.account_bar.toggle()
	hud.interaction.close()
	hud._stats_panel.hide()
	hud.blessing_panel.close()
	hud._tooltip.hide()
	Legacy.ensure_sandbox(stats)
	show()
	modulate.a = 0.0
	create_tween().tween_property(self,"modulate:a",1.0,.2)
	show_tab(index)
	refresh()
	Legacy.request("state")

func close() -> void:
	_unembed_map()
	hide()
	hud._tooltip.hide()
	player.map_open = false
	player.ui_blocked = false

func show_tab(index: int) -> void:
	if tab == 2: _unembed_map()
	tab = clampi(index, 0, _pages.size() - 1)
	for i in _pages.size():
		_pages[i].visible = i == tab
		_tabs[i].set_pressed_no_signal(i == tab)
	if tab == 2: _embed_map()
	# The backdrop's bright band turns fellowship red on the Fellowship tab.
	_fields.set_shader_parameter("accent", UIStyle.FELLOWSHIP if tab == FELLOWSHIP_TAB else UIStyle.ACCENT)
	refresh()

func _embed_map() -> void:
	if _map_embedded: return
	# The 3D world map fills the tab where there is a 2D map; in space the
	# star chart does; the round minimap stays for the rest.
	if hud.world_map.can_open():
		if hud.world_map.get_parent() != _map_host: _map_host.add_child(hud.world_map)
		_map_3d = true
		_map_embedded = true
		_map_saved_visible = hud.minimap.visible
		hud.minimap.visible = false  # under the menu, still painting
		_map_note.text = WorldMap3D.HINT
		hud.world_map.open()
		return
	if player.spatial_controller is SpaceTraversal and is_instance_valid((player.spatial_controller as SpaceTraversal).map):
		_star_chart = (player.spatial_controller as SpaceTraversal).map
		_chart_parent = _star_chart.get_parent()
		_star_chart.reparent(_map_host, false)
		_star_chart.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_star_chart.embedded = true
		_star_chart.show()
		_map_embedded = true
		_map_note.text = "Drag: turn the chart   -   Wheel: zoom"
		return
	_map_saved_visible = hud.minimap.visible
	_map_embedded = true
	hud.minimap.reparent(_map_host, false)
	hud.minimap.visible = _map_saved_visible
	_map_note.text = "Mouse wheel to zoom  -  Select a beacon or player to travel" if _map_saved_visible else "No local map is available here."
	fit_map.call_deferred()

func _unembed_map() -> void:
	if not _map_embedded: return
	_map_embedded = false
	if is_instance_valid(_star_chart):
		_star_chart.hide()
		_star_chart.embedded = false
		if is_instance_valid(_chart_parent): _star_chart.reparent(_chart_parent, false)
		_star_chart.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_star_chart = null
		return
	if _map_3d:
		_map_3d = false
		hud.world_map.close()
		hud.minimap.visible = _map_saved_visible
		return
	hud.minimap.reparent(hud._ui_root, false)
	hud.minimap.set_expanded(false)
	hud.minimap.visible = _map_saved_visible
	hud._place_minimap()

func fit_map() -> void:
	if not _map_embedded or not _map_saved_visible or _map_3d or is_instance_valid(_star_chart): return
	var diameter := maxf(264.0, minf(_map_host.size.x - 24, _map_host.size.y - 16))
	hud.minimap.set_expanded(true, floorf(diameter / PixelArt.SCALE))
	var span := hud.minimap.custom_minimum_size
	hud.minimap.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	hud.minimap.offset_left = -span.x*.5
	hud.minimap.offset_right = span.x*.5
	hud.minimap.offset_top = -span.y*.5
	hud.minimap.offset_bottom = span.y*.5
	hud._map_backdrop.hide()
	hud._map_hint.hide()

## The tab's map handles its own mouse wheel (the 3D world map, the star chart).
func map_takes_wheel() -> bool:
	return _map_3d or is_instance_valid(_star_chart)

func _fit_layout() -> void:
	# The fellowship page stays left of the backdrop's bright band.
	if _fellowship_page: _fellowship_page.offset_right = -size.x * 0.27
	if _inventory == null or not _inventory.is_node_ready(): return
	# A smaller interface wraps columns and narrows the real backpack grid.
	_inventory._grid.columns = 4 if size.x < 1400 else 8
	var parent := _inventory.get_parent() as Control
	parent.custom_minimum_size.x = 340 if size.x < 1400 else 620
	fit_map()

func refresh() -> void:
	if not is_node_ready() or not visible: return
	var def := PlayerClasses.get_def(stats.class_id)
	_name.text = str(def.get("name", stats.class_id.capitalize()))
	_level.text = "Level %d  -  %s" % [stats.level, Account.username() if Account.username() != "" else "Exile"]
	_avatar.set_class(stats.class_id)
	_avatar.set_gear(stats.gear)
	for slot: String in _gear: _gear[slot].set_item(stats.gear.get(slot))
	_badge.visible = not stats.blessing.is_empty()
	var held := LegacyDefs.blessing(str(stats.blessing.get("id", "")))
	_blessing_name.text = "[b]%s[/b]" % TextMarkup.escape(str(held.get("name", "")))
	if not held.is_empty():
		_blessing_name.text += "\n" + "\n".join((held.bad + held.good).map(func(e: Dictionary) -> String: return TextMarkup.color(str(e.text), UIStyle.BAD if float(e.value) < 0 else UIStyle.GOOD)))
	var loot := stats.loot_modifiers()
	_reward_stats.text = "Personal equipment chance  +%s%%\nLegendary  +%s%%    Divine  +%s%%\nPet eggs  +%s%%    Consumables  +%s%%\nGrade upgrades  +1: %s%%    +2: %s%%\nDismantling Dots  +%s%%\nAccount XP  +%s%%" % [
		_pct(loot.equipment), _pct(loot.legendary), _pct(loot.divine), _pct(loot.egg), _pct(loot.consumable), _pct(loot.tier), _pct(loot.grade_two), _pct(stats.modifier("dismantle")), _pct(stats.modifier("account_xp"))]
	_fit_layout()

func _process(delta: float) -> void:
	if not visible: return
	if player.frozen or player.input_locked or player.cinematic_locked:
		close()
		return
	player.map_open = true
	_stats_timer -= delta
	if _stats_timer <= 0.0 and tab == 0:
		_stats_timer = .5
		_stats.refresh()
		refresh()

static func _pct(value: float) -> String:
	return String.num(value*100.0, 1).trim_suffix(".0")

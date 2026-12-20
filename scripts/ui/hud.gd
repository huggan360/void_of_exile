class_name Hud
extends ResponsiveUILayer
## The game's on-screen interface, built from the reusable pieces in
## scripts/ui (UIStyle, StatBar, XpRing, ItemSlot, ItemTooltip, ToastFeed,
## StatsPanel, InventoryPanel, Minimap):
##   top left      the character you play (CharacterPicker: in the Tavern
##                 it opens to change, make or delete characters, and the
##                 fallen ones' records); toasts under it
##   top center    the account's XP bar and level, with the reward drawer
##                 (AccountBar); under it the health bar of a boss you're
##                 fighting (BossBars: one, or two side by side)
##   top right     Stats button, XP ring with level, gear slots, and the two
##                 quickslots (F and G) for elixirs; left of them the
##                 developers' alerts (GameAlerts)
##   bottom center health bar with the magic bar under it
##   anywhere      drag an item out of your inventory onto the world to drop it
##   bottom right  round minimap (mouse wheel zooms it)
##   left half     backpack while Tab is held or you stand on a loot bag, with
##                 the bag under it (drag items around or double-click them)

const SLOTS := [["weapon", "Bow"], ["armor", "Cloak"], ["spell", "Spell"], ["bonus", "Bonus"]]
const MARGIN := 18
## Large map: screen height kept free (top bar, health bars, hint) and the downward nudge.
const MAP_RESERVED := 290.0
const MAP_SHIFT := 6.0
const HEART := ["..o.o..", ".oRoRo.", "oRWRRRo", "oRRRRRo", ".oRRRo.", "..oRo..", "...o..."]
const STAR := ["...o...", "..oYo..", "ooYWYoo", "oYYYYYo", ".oYYYo.", "oYo.oYo", "oo...oo"]
## A little green ship (her hull) and a flame (boost, jetpack) for the bars aboard.
const SHIP := ["...o...", "..oGo..", ".oGWGo.", ".oGGGo.", "oGGGGGo", "oGoGoGo", "oo.o.oo"]
const FLAME := ["...o...", "..oYo..", "..oYYo.", ".oYWYo.", "oYWWYo.", "oYYYYo.", ".oooo.."]

var stats: PlayerStats
var player: Player
var toasts := ToastFeed.new()
var minimap := Minimap.new()
## The 3D world map in the U menu's Map tab (M) where there is a 2D map; space keeps its star chart.
var world_map := WorldMap3D.new()
## A player's card, from a name clicked in the chat.
var player_card: PlayerCard
## The keys for what you are doing now, right above the minimap (KeyHelp).
var key_help := KeyHelp.new()
## Debug: key help rows shown instead of the Tavern's own (main.gd --prompts).
var debug_key_rows: Array = []
var _map_backdrop := ColorRect.new()
var _drunk_overlay := ColorRect.new()
var _drunk := 0.0
## While aboard or out on a spacewalk the bars show other things (set each
## frame by SpaceTraversal): {hp = [value, max, caption, color, light], mp = [...]}.
var bar_override := {}
var _bar_icons := ["heart", "star"]
var _bars_restyled := false
var _map_hint: Label
var buff_strip := BuffStrip.new()
var _bars: Control

var account_bar := AccountBar.new()
var _world: GameWorld
var _home := ""
var picker: CharacterPicker
var _where := ""
var _hp_bar := StatBar.new(UIStyle.HP, UIStyle.HP_LIGHT, 7)
## Aboard: the ship's four breakable parts, over the hull bar.
var _ship_parts := ShipPartIcons.new()
## At the helm: the throttle, a short upright bar on the left (SpaceTraversal).
var throttle := ThrottleBar.new()
var _mp_bar := StatBar.new(UIStyle.MAGIC, UIStyle.MAGIC_LIGHT, 5)
var _xp_ring := XpRing.new()
var _stats_panel: StatsPanel
var _tooltip := ItemTooltip.new()
var _slots := {}  # slot id -> ItemSlot
var _inventory: InventoryPanel
var _bag_panel: BagPanel
## Bram's forge, under the backpack while you talk to the smith.
var forge: ForgePanel
## A shopkeeper's wares, on the right while you talk to them.
var shop: ShopPanel
var trade: TradePanel
var _story: StoryPanel
var fleet: FleetPanel
var dossier: CharacterMenu
var blessing_panel: BlessingPanel
var legacy_cooldowns := LegacyCooldowns.new()
var _center := CenterContainer.new()
var _stack := VBoxContainer.new()  # backpack, and the loot bag under it
var _quick: Array[ItemSlot] = []
var _drop_zone := DropZone.new()
var _boss_bar := BossBars.new()
var event_banner := EventBanner.new()
var interaction := InteractionCard.new()
## The small prompt beside the player and the dot on the thing (benches, folk).
var interaction_prompt := InteractionPrompt.new()
## Tap a key again and again to fill it (boss fights, tale moments).
var tap_challenge := TapChallenge.new()
var chat: ChatPanel
var social_panel: SocialPanel
var party_invites: PartyInviteFeed
var quest_banner := QuestBanner.new()
## Minimap markers for the campaign's objectives (CampaignClient.markers).
var quest_markers := Callable()
var _fps_readout := Label.new()
var _fps_timer := 0.0
var _stats_button: Button
var _equipment_column: VBoxContainer
## Loot bags of the current world (set by Main).
var loot: LootBags


## Covers the screen while dragging: letting go of an item over the world
## (not over a slot) drops it on the ground.
class DropZone extends Control:
	var hud: Hud

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.has("from") and data.from.kind != "bag"

	func _drop_data(_at: Vector2, data: Variant) -> void:
		hud.drop_to_ground(data.from)


func _init(p_stats: PlayerStats, p_player: Player) -> void:
	stats = p_stats
	player = p_player


func _ready() -> void:
	add_to_group("hud")
	var root := make_ui_root()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIStyle.theme()
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_fps_readout.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_fps_readout.position = Vector2(8, 4)
	_fps_readout.z_index = 100
	_fps_readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIStyle.text(_fps_readout,16,UIStyle.TEXT_DIM)
	root.add_child(_fps_readout)
	interaction_prompt.card = interaction
	interaction_prompt.player = player
	root.add_child(interaction_prompt)
	root.add_child(interaction)
	interaction.set_meta("player", player)
	root.add_child(tap_challenge)

	# Top left: toasts, under the character picker (added last, so its
	# dropdown draws over the rest).
	toasts.position = Vector2(MARGIN, MARGIN + 100)
	toasts.custom_minimum_size = Vector2(320, 0)
	root.add_child(toasts)

	# Behind everything else, so slots get drops first.
	_drop_zone.hud = self
	_drop_zone.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drop_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_drop_zone)

	# Under the account bar: the bar of the boss you're fighting.
	root.add_child(_boss_bar)
	_boss_bar.position.y = MARGIN + AccountBar.HEADER_HEIGHT + 8
	# Under it: world-wide notices (the realm closing, the castle's March).
	event_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	event_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	event_banner.offset_left = -260
	event_banner.offset_right = 260
	event_banner.offset_top = MARGIN + AccountBar.HEADER_HEIGHT + 8
	root.add_child(event_banner)

	# Bottom center: health and magic.
	var bars := VBoxContainer.new()
	_bars = bars
	bars.add_theme_constant_override("separation", 10)
	bars.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bars.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bars.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hp_bar.set_icon(PackedStringArray(HEART), {"o": UIStyle.OUTLINE, "R": UIStyle.HP, "W": Color(1, 0.8, 0.8)})
	_mp_bar.set_icon(PackedStringArray(STAR), {"o": UIStyle.OUTLINE, "Y": UIStyle.MAGIC, "W": Color(1, 1, 0.85)})
	var bars_size := _hp_bar.custom_minimum_size + Vector2(0, _mp_bar.custom_minimum_size.y + 10)
	bars.offset_top = -MARGIN - bars_size.y
	bars.offset_bottom = -MARGIN
	bars.offset_left = -bars_size.x * 0.5
	bars.offset_right = bars_size.x * 0.5
	bars.add_child(_hp_bar)
	bars.add_child(_mp_bar)
	root.add_child(bars)
	_ship_parts.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_ship_parts.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_ship_parts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var parts_size := _ship_parts.custom_minimum_size
	_ship_parts.offset_bottom = bars.offset_top-8
	_ship_parts.offset_top = _ship_parts.offset_bottom-parts_size.y
	_ship_parts.offset_left = -parts_size.x*0.5
	_ship_parts.offset_right = parts_size.x*0.5
	_ship_parts.hide()
	root.add_child(_ship_parts)
	throttle.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	throttle.grow_vertical = Control.GROW_DIRECTION_BOTH
	var throttle_size := throttle.custom_minimum_size
	throttle.offset_left = MARGIN+12
	throttle.offset_right = throttle.offset_left+throttle_size.x
	throttle.offset_top = -throttle_size.y*0.5
	throttle.offset_bottom = throttle_size.y*0.5
	throttle.hide()
	root.add_child(throttle)
	UIStyle.add_shadow(_hp_bar)
	UIStyle.add_shadow(_mp_bar)


	# Bottom right: minimap. The large map (M) dims the world behind it.
	_map_backdrop.color = Color(0.02, 0.02, 0.05, 0.62)
	_map_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_backdrop.hide()
	root.add_child(_map_backdrop)
	root.move_child(_map_backdrop, 0)  # under every HUD element, over the world
	# Drunk: a swirl over the world only, under the HUD.
	_drunk_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drunk_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var swirl := ShaderMaterial.new()
	swirl.shader = preload("res://shaders/drunk_swirl.gdshader")
	_drunk_overlay.material = swirl
	_drunk_overlay.hide()
	root.add_child(_drunk_overlay)
	root.move_child(_drunk_overlay, 0)
	_map_hint = UIStyle.label("M: close map  -  mouse wheel: zoom", 16, UIStyle.TEXT)
	_map_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_map_hint.hide()
	_map_backdrop.add_child(_map_hint)
	_place_minimap()
	minimap.player = player
	root.add_child(minimap)
	UIStyle.add_shadow(minimap, true)
	root.add_child(key_help)
	_place_minimap()
	buff_strip.effects = stats.buffs
	root.add_child(buff_strip)

	# Top right: Dots and stats button, then XP ring and gear.
	var column := VBoxContainer.new()
	_equipment_column = column
	column.add_theme_constant_override("separation", 10)
	column.alignment = BoxContainer.ALIGNMENT_BEGIN
	column.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	column.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	column.offset_left = -MARGIN - 280
	column.offset_right = -MARGIN
	column.offset_top = MARGIN
	root.add_child(column)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(top_spacer)
	var legacy_counter := LegacyCounter.new()
	legacy_counter.open_requested.connect(func() -> void: dossier.open(1))
	top_row.add_child(legacy_counter)
	top_row.add_child(account_bar.dots)
	var stats_button := UIStyle.button("Stats")
	_stats_button = stats_button
	stats_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	stats_button.pressed.connect(toggle_stats)
	top_row.add_child(stats_button)
	column.add_child(top_row)
	_xp_ring.size_flags_horizontal = Control.SIZE_SHRINK_END
	column.add_child(_xp_ring)
	UIStyle.add_shadow(_xp_ring, true)
	var slot_grid := GridContainer.new()
	slot_grid.columns = 2
	slot_grid.add_theme_constant_override("h_separation", int(ItemSlot.SLOT_GAP))
	slot_grid.add_theme_constant_override("v_separation", int(ItemSlot.SLOT_GAP))
	slot_grid.size_flags_horizontal = Control.SIZE_SHRINK_END
	column.add_child(slot_grid)
	for entry in SLOTS:
		var slot := ItemSlot.new(entry[1], stats, {kind = "gear", key = entry[0]})
		slot.hovered.connect(func(_s: ItemSlot, item: Item) -> void: _tooltip.show_item(item))
		slot.unhovered.connect(_tooltip.hide)
		slot_grid.add_child(slot)
		_slots[entry[0]] = slot
	for i in PlayerStats.QUICKSLOTS:
		var slot := ItemSlot.new("Quickslot", stats, {kind = "quick", key = i})
		slot.key_hint = ["F", "G"][i]
		slot.hovered.connect(func(_s: ItemSlot, item: Item) -> void: _tooltip.show_item(item))
		slot.unhovered.connect(_tooltip.hide)
		slot_grid.add_child(slot)
		_quick.append(slot)

	# Stats tab: hangs to the left of the right-hand column.
	_stats_panel = StatsPanel.new(stats)
	_stats_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_stats_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_stats_panel.offset_right = -MARGIN - 290
	_stats_panel.offset_top = MARGIN
	_stats_panel.z_index = 30
	_stats_panel.hide()
	root.add_child(_stats_panel)

	# Left of the right-hand column, under the stats tab: the developers' alerts (GameAlerts).
	var alerts := GameAlerts.new()
	alerts.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	alerts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	alerts.offset_left = -MARGIN - 290 - GameAlerts.WIDTH
	alerts.offset_right = -MARGIN - 290
	alerts.offset_top = MARGIN
	alerts.z_index = 20
	root.add_child(alerts)

	# Middle: backpack (Tab, or standing on a bag) with the bag under it.
	# Centered in the left half, so your character (mid-screen) stays in view.
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center.anchor_right = 0.5
	_center.offset_right = 0.0
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_center)
	_stack.add_theme_constant_override("separation", 10)
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.add_child(_stack)
	_inventory = InventoryPanel.new(stats)
	_inventory.item_hovered.connect(_tooltip.show_item)
	_inventory.item_unhovered.connect(_tooltip.hide)
	_inventory.hide()
	_stack.add_child(_inventory)
	_story = StoryPanel.new(stats)
	_story.item_hovered.connect(_tooltip.show_item)
	_story.item_unhovered.connect(_tooltip.hide)
	_stack.add_child(_story)
	_bag_panel = BagPanel.new(stats)
	_bag_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bag_panel.item_hovered.connect(_tooltip.show_item)
	_bag_panel.item_unhovered.connect(_tooltip.hide)
	_bag_panel.hide()
	_stack.add_child(_bag_panel)
	forge = ForgePanel.new(stats)
	forge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	forge.interaction = interaction
	forge.dots = account_bar.dots
	forge.item_hovered.connect(_tooltip.show_item)
	forge.item_unhovered.connect(_tooltip.hide)
	_stack.add_child(forge)
	shop = ShopPanel.new(stats)
	shop.interaction = interaction
	shop.item_hovered.connect(_tooltip.show_item)
	shop.item_unhovered.connect(_tooltip.hide)
	var right := CenterContainer.new()
	right.set_anchors_preset(Control.PRESET_FULL_RECT)
	right.anchor_left = 0.5
	right.offset_left = 0.0
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(right)
	right.add_child(shop)
	trade = TradePanel.new(stats)
	trade.interaction = interaction
	trade.item_hovered.connect(_tooltip.show_item)
	trade.item_unhovered.connect(_tooltip.hide)
	right.add_child(trade)
	fleet = FleetPanel.new()
	fleet.interaction = interaction
	add_centered(fleet)

	# Top center: the account's XP bar, level and reward drawer.
	account_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	account_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var bar_width := AccountBar.BAR_SIZE.x
	account_bar.offset_left = -bar_width * 0.5
	account_bar.offset_right = bar_width * 0.5
	account_bar.offset_top = MARGIN
	root.add_child(account_bar)
	# Top left: who you play.
	picker = CharacterPicker.new(stats)
	picker.position = Vector2(MARGIN, MARGIN)
	root.add_child(picker)

	legacy_cooldowns.player = player
	root.add_child(legacy_cooldowns)
	legacy_cooldowns.dock_to(_bars)
	legacy_cooldowns.failed.connect(func(message: String) -> void: toasts.push(message,UIStyle.BAD))
	blessing_panel = BlessingPanel.new()
	blessing_panel.player = player
	add_centered(blessing_panel)
	dossier = CharacterMenu.new()
	dossier.hud = self
	dossier.stats = stats
	dossier.player = player
	root.add_child(dossier)
	world_map.hud = self
	world_map.minimap = minimap
	world_map.player = player
	world_map.travelled.connect(dossier.close)
	minimap.world_map = world_map
	Legacy.ensure_sandbox(stats)
	_tooltip.stats = stats
	_tooltip.z_index = 60
	root.add_child(_tooltip)  # last, so it draws over everything
	stats.changed.connect(_refresh)
	AppSettings.bindings_changed.connect(_update_binding_hints)
	_update_binding_hints()
	_refresh()


func _update_binding_hints() -> void:
	for i in _quick.size():
		_quick[i].key_hint = AppSettings.binding_text("quick_%d" % (i+1))
		_quick[i].tooltip_text = _quick[i].key_hint
		_quick[i].queue_redraw()


## Bottom right normally; large and centred while the map is open.
func _place_minimap() -> void:
	if is_instance_valid(dossier) and dossier._map_embedded:
		dossier.fit_map()
		return
	var span := minimap.custom_minimum_size
	_map_backdrop.visible = minimap.expanded
	_map_hint.visible = minimap.expanded
	if minimap.expanded:
		# Centred in the band between the top bar and the health bars.
		minimap.set_anchors_preset(Control.PRESET_CENTER)
		minimap.grow_horizontal = Control.GROW_DIRECTION_BOTH
		minimap.grow_vertical = Control.GROW_DIRECTION_BOTH
		minimap.offset_left = -span.x * 0.5
		minimap.offset_top = -span.y * 0.5 + MAP_SHIFT
		minimap.offset_right = span.x * 0.5
		minimap.offset_bottom = span.y * 0.5 + MAP_SHIFT
		_map_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_map_hint.offset_left = -300
		_map_hint.offset_right = 300
		_map_hint.offset_top = span.y * 0.5 + MAP_SHIFT + 10
		_map_hint.offset_bottom = span.y * 0.5 + MAP_SHIFT + 34
		return
	minimap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	minimap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	minimap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	minimap.offset_left = -MARGIN - span.x
	minimap.offset_top = -MARGIN - span.y
	minimap.offset_right = -MARGIN
	minimap.offset_bottom = -MARGIN
	key_help.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	key_help.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	key_help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	key_help.offset_left = -MARGIN - 320
	key_help.offset_right = -MARGIN
	key_help.offset_top = -MARGIN - span.y - 220
	key_help.offset_bottom = -MARGIN - span.y - 12


func toggle_map() -> void:
	if dossier.visible and dossier.tab == 2: dossier.close()
	elif dossier.visible: dossier.show_tab(2)
	else: dossier.open(2)


## Top-left corner of the small minimap (the buff strip lines up with it).
func _minimap_corner() -> Vector2:
	var span := Vector2(Minimap.ART_PIXELS, Minimap.ART_PIXELS) * PixelArt.SCALE
	return _ui_root.size - Vector2(MARGIN, MARGIN) - span


func toggle_stats() -> void:
	_stats_panel.visible = not _stats_panel.visible
	if _stats_panel.visible:
		_stats_panel.refresh()


## Debug: shows a slot's tooltip as if hovered.
func debug_show_tooltip(slot_id: String) -> void:
	_tooltip.show_item(stats.gear.get(slot_id))


func set_world(world: GameWorld, fog_of_war: FogOfWar) -> void:
	if is_instance_valid(dossier) and dossier.visible: dossier.close()
	if is_instance_valid(blessing_panel): blessing_panel.close()
	interaction.set_world(world)
	minimap.fog_of_war = fog_of_war
	if minimap.expanded:
		minimap.set_expanded(false)
		_place_minimap()
	minimap.setup(world)
	_world = world
	# The world map gets ready in the background shortly after arriving.
	get_tree().create_timer(1.5).timeout.connect(func() -> void:
		if world_map.get_parent() == null: dossier._map_host.add_child(world_map)
		if is_instance_valid(world) and _world == world: world_map.prepare(world))
	refresh_markers()


## Bottom left: chat with its friends and party panel. The quest tracker
## sits at the left edge below the character picker, with notices below it.
func add_social(social: SocialClient, body_of: Callable) -> void:
	minimap.social = social
	chat = ChatPanel.new()
	chat.social = social
	chat.player = player
	chat.body_of = body_of
	social_panel = SocialPanel.new()
	social_panel.social = social
	social_panel.chat = chat
	chat.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	chat.grow_vertical = Control.GROW_DIRECTION_BEGIN
	chat.offset_left = MARGIN
	chat.offset_top = -MARGIN
	chat.offset_bottom = -MARGIN
	_ui_root.add_child(chat)
	# Over the chat log, sitting right on its buttons (see _process).
	_ui_root.add_child(social_panel)
	chat.panel_requested.connect(social_panel.show_tab)
	player_card = PlayerCard.new()
	player_card.social = social
	player_card.chat = chat
	player_card.tooltip = _tooltip
	_ui_root.add_child(player_card)
	chat.name_clicked.connect(player_card.show_for)
	party_invites=PartyInviteFeed.new()
	party_invites.social=social
	toasts.add_child(party_invites)
	toasts.move_child(party_invites,0)
	quest_banner.social = social
	quest_banner.set_anchors_preset(Control.PRESET_TOP_LEFT)
	quest_banner.offset_left = MARGIN
	quest_banner.offset_right = MARGIN + 380
	quest_banner.offset_top = MARGIN + 116
	_ui_root.add_child(quest_banner)
	_ui_root.move_child(_tooltip, -1)


## Portals, the towns (each in its own color), your home and the launch pad.
func refresh_markers() -> void:
	minimap.markers.clear()
	if not is_instance_valid(_world):
		return
	for pos in _world.portal_positions():
		minimap.markers.append({pos = pos, color = Color(0.75, 0.55, 1.0)})
	if _world is IslandWorld:
		# Only towns with a steward (where you can set home), and your home.
		for v in (_world as IslandWorld).generator.villages:
			var home: bool = v.display_name == stats.home
			if not home and not v.residents.any(func(r: Dictionary) -> bool: return r.get("role", "") == "steward"): continue
			minimap.markers.append({pos = Vector3(v.center.x, 0, v.center.y), color = v.map_color,
				kind = "home" if home else "town", label = v.display_name})
		var index := 0
		for b: Dictionary in (_world as IslandWorld).beacon_spots():
			minimap.markers.append({pos = b.pos, color = b.color, kind = "beacon", label = b.name, beacon = index})
			index += 1
		for id: String in RaidSites.ORDER:
			var site := RaidSites.site(id)
			var at: Vector2 = site.at
			minimap.markers.append({pos = Vector3(at.x, 0, at.y), color = site.color, kind = "raid",
				label = "%s  -  raid, %s" % [str(Dungeons.definition(str(site.dungeon)).name), str(site.biome)]})
		var pad := (_world as IslandWorld).launchpad_center()
		if pad.is_finite():
			minimap.markers.append({pos = pad + Vector3(-14, 0, -2), color = Color.WHITE, kind = "rocket"})
	if _world is FellowshipValleyWorld:
		# The plots: your fellowship's house, the others' and the free ones.
		var valley := _world as FellowshipValleyWorld
		var mine := int(FellowshipClient.view.get("id", -1))
		for i in FellowshipValleyWorld.PLOTS.size():
			var at := FellowshipValleyWorld.plot_transform(i).origin
			var house: FellowshipHouse = valley.houses.get(i)
			var wire: Dictionary = house.wire if is_instance_valid(house) else {}
			if wire.is_empty():
				minimap.markers.append({pos = at, color = Color(1, 1, 1, 0.55), kind = "plot", label = "Free plot"})
			elif int(wire.get("fellowship_id", 0)) == mine:
				minimap.markers.append({pos = at, color = UIStyle.ACCENT, kind = "home", label = "[%s]  your house" % str(wire.get("name", ""))})
			else:
				minimap.markers.append({pos = at, color = Color("ffd49a"), kind = "town", label = "[%s]" % str(wire.get("name", ""))})
		if not FellowshipClient.events.plot.is_connected(_on_valley_plot):
			FellowshipClient.events.plot.connect(_on_valley_plot)
	if quest_markers.is_valid():
		for m: Dictionary in quest_markers.call():
			minimap.markers.append(m)
	minimap.queue_redraw()


func _on_valley_plot(_realm: String, _index: int, _wire: Variant) -> void:
	refresh_markers.call_deferred()


## A menu that wants the mouse is open: a full screen (GameScreen), a dialog
## (UIModal) or anything else in the "cursor_ui" group. The camera then
## frees the mouse in first person and over the shoulder.
func _cursor_ui_open() -> bool:
	for node in get_tree().get_nodes_in_group("cursor_ui"):
		if node is CanvasItem and (node as CanvasItem).is_visible_in_tree(): return true
	return false


## A dialog or full-screen view over the HUD (death records, new character).
func add_dialog(dialog: Control) -> void:
	if account_bar.is_open(): account_bar.toggle()
	get_child(0).add_child(dialog)


## A panel in the middle of the screen (an npc's book, a campaign's results).
func add_centered(panel: Control) -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(panel)
	panel.tree_exited.connect(center.queue_free)
	_ui_root.add_child(center)


## A full-screen menu over the HUD (the Chronicler's book).
func add_fullscreen(panel: Control) -> void:
	_ui_root.add_child(panel)
	_ui_root.move_child(_tooltip, -1)


## Where you are (kept for debugging; the top of the screen shows the account bar).
func _update_bars() -> void:
	_ship_parts.visible = bar_override.has("parts")
	if _ship_parts.visible: _ship_parts.set_parts(bar_override.parts)
	if bar_override.is_empty():
		if _bars_restyled:
			_bars_restyled = false
			_hp_bar.restyle(UIStyle.HP, UIStyle.HP_LIGHT, "")
			_mp_bar.restyle(UIStyle.MAGIC, UIStyle.MAGIC_LIGHT, "")
			_hp_bar.set_icon(PackedStringArray(HEART), {"o": UIStyle.OUTLINE, "R": UIStyle.HP, "W": Color(1, 0.8, 0.8)})
			_mp_bar.set_icon(PackedStringArray(STAR), {"o": UIStyle.OUTLINE, "Y": UIStyle.MAGIC, "W": Color(1, 1, 0.85)})
			_bar_icons = ["heart", "star"]
		_hp_bar.set_values(stats.hp, stats.max_hp)
		_mp_bar.set_values(stats.mp, stats.max_mp)
		return
	_bars_restyled = true
	for pair: Array in [[_hp_bar, bar_override.get("hp", [])], [_mp_bar, bar_override.get("mp", [])]]:
		var bar: StatBar = pair[0]
		var spec: Array = pair[1]
		if spec.size()<5: continue
		bar.restyle(spec[3], spec[4], str(spec[2]))
		bar.set_values(float(spec[0]), float(spec[1]))
		# The icon says what the bar is (no words): spec[5] "ship", "flame" or "heart".
		var icon := str(spec[5]) if spec.size()>5 else "heart"
		var slot := 0 if bar==_hp_bar else 1
		if _bar_icons[slot]!=icon:
			_bar_icons[slot] = icon
			var light := (spec[4] as Color)
			match icon:
				"ship": bar.set_icon(PackedStringArray(SHIP), {"o": UIStyle.OUTLINE, "G": spec[3], "W": light})
				"flame": bar.set_icon(PackedStringArray(FLAME), {"o": UIStyle.OUTLINE, "Y": spec[3], "W": light})
				_: bar.set_icon(PackedStringArray(HEART), {"o": UIStyle.OUTLINE, "R": UIStyle.HP, "W": Color(1, 0.8, 0.8)})

func set_location(text: String) -> void:
	_where = text


func _refresh() -> void:
	if stats.home != _home:
		_home = stats.home
		refresh_markers()
	_xp_ring.set_values(stats.level, float(stats.xp) / stats.xp_to_next())
	var class_def := PlayerClasses.get_def(stats.class_id)
	_slots.weapon.slot_name = class_def.weapon
	_slots.armor.slot_name = class_def.armor
	for id in _slots:
		_slots[id].set_item(stats.gear.get(id))
	for i in _quick.size():
		_quick[i].set_item(stats.quick[i])


## An item dragged out onto the world: it drops at the player's feet.
func drop_to_ground(from: Dictionary) -> void:
	GameServer.request_drop(player.player_id, from)


func _process(_delta: float) -> void:
	if not FrameTrace.enabled: _profile_process(_delta); return
	var started := Time.get_ticks_usec()
	_profile_process(_delta)
	FrameTrace.record("ui/hud",started)

func _profile_process(_delta: float) -> void:
	if not is_instance_valid(player.spatial_controller): key_help.set_rows(debug_key_rows if not debug_key_rows.is_empty() else Leisure.hint_rows(player.player_id))
	_keep_world_ui_opaque()
	_fps_readout.visible = AppSettings.video.show_fps
	_fps_timer -= _delta
	if _fps_readout.visible and _fps_timer<=0:
		_fps_timer = .25
		_fps_readout.text = "%d FPS" % Engine.get_frames_per_second()
	var start_x := _bars.position.x+_bars.size.x+16.0
	var corner := _minimap_corner()
	var end_x := corner.x-16.0
	if end_x-start_x<120.0:
		start_x = corner.x+Minimap.ART_PIXELS*PixelArt.SCALE-240.0
		buff_strip.position = Vector2(start_x,corner.y-12.0)
		buff_strip.fit_gap(240.0)
	else:
		buff_strip.position = Vector2(start_x,_ui_root.size.y-MARGIN)
		buff_strip.fit_gap(end_x-start_x)
	_drunk = move_toward(_drunk, minf(stats.buffs.count("drunk"), 6.0)/3.0, _delta*0.4)
	_drunk_overlay.visible = _drunk>0.01
	if _drunk_overlay.visible: (_drunk_overlay.material as ShaderMaterial).set_shader_parameter("strength", _drunk)
	_update_bars()
	# The backpack shows while Tab is held or you stand on a loot bag (with
	# the bag under it), and stays open during a drag.
	var dragging := get_viewport().gui_is_dragging()
	var bag: LootBag = loot.bag_at(player) if loot else null
	if bag != _bag_panel.bag or (bag == null and _bag_panel.visible):
		_bag_panel.show_bag(bag)
	var flight := player.spatial_controller as SpaceTraversal
	var tab := not player.controls_locked() and (flight==null or not flight.blocks_action("inventory")) and (Input.is_action_pressed("inventory") or (_inventory.visible and dragging and bag == null))
	var open := (tab or bag != null or forge.visible or shop.visible or trade.visible) and not dossier.visible and not blessing_panel.visible
	if open != _inventory.visible:
		_inventory.visible = open
		if not open:
			_tooltip.hide()
	# Story slots: with the backpack from Tab or at a chest, never at the smith, a shop or a trader.
	_story.bag = bag
	var story_open := open and not forge.visible and not shop.visible and not trade.visible and _story.wanted() > 0
	if story_open != _story.visible:
		_story.visible = story_open
		if story_open: _story.refresh()
	var prompt_blocked := dossier.visible or blessing_panel.visible or account_bar.is_open() or (open or dragging) and not forge.visible and not shop.visible and not trade.visible
	interaction_prompt.menu = _seat_menu() if not prompt_blocked and not interaction.suppressed and not player.frozen and not player.input_locked else []
	interaction.menu_shown = not interaction_prompt.menu.is_empty()
	interaction.update_prompt(player, prompt_blocked)
	if social_panel and social_panel.visible:
		social_panel.reset_size()
		social_panel.global_position = Vector2(chat.button_row.global_position.x,
				chat.button_row.global_position.y - social_panel.size.y - 4.0)
	player.ui_blocked = tab or interaction.opened or account_bar.is_open() or dossier.visible or blessing_panel.visible \
			or social_panel.visible or _cursor_ui_open()
	player.map_open = dossier.visible or minimap.expanded
	_boss_bar.track_list(Boss.active_near(player.global_position, 2))
	# In a boss fight the boss bars take the account bar's place at the top
	# (unless its drawer is open).
	var fighting := _boss_bar.visible and not account_bar.is_open()
	account_bar.visible = not fighting
	_boss_bar.position.y = MARGIN if fighting else MARGIN + AccountBar.HEADER_HEIGHT + 8
	quest_banner.boss_visible = _boss_bar.visible
	event_banner.offset_top = (_boss_bar.position.y + _boss_bar.size.y + 8.0) if _boss_bar.visible else MARGIN + AccountBar.HEADER_HEIGHT + 8
	toasts.position.y = quest_banner.position.y + quest_banner.size.y + 10.0 if quest_banner.visible else MARGIN + 116
	# Only catch drops while something is being dragged (so clicks still shoot).
	_drop_zone.mouse_filter = Control.MOUSE_FILTER_STOP if dragging else Control.MOUSE_FILTER_IGNORE
	if not player.frozen and not player.controls_locked():
		if Input.is_action_just_pressed("quick_1") and (flight==null or not flight.blocks_action("quick_1")):
			GameServer.request_use(player.player_id, {kind = "quick", key = 0})
		if Input.is_action_just_pressed("quick_2") and (flight==null or not flight.blocks_action("quick_2")):
			GameServer.request_use(player.player_id, {kind = "quick", key = 1})


## Sitting: Stand up, Cigar... in the list beside the player.
func _seat_menu() -> Array:
	var flight := player.spatial_controller as SpaceTraversal
	var menu: Array = flight.seat_menu() if flight else []
	return menu if not menu.is_empty() else Leisure.seat_menu(player)


## Keep the same steady GUI opacity in the Tavern and every other world.
func _keep_world_ui_opaque() -> void:
	var controls: Array[Control] = [account_bar,picker,_equipment_column,_stats_panel,quest_banner,toasts,buff_strip]
	if chat: controls.append(chat)
	if social_panel: controls.append(social_panel)
	for control in controls:
		if is_instance_valid(control) and control.modulate.a!=1.0: control.modulate.a = 1.0


## Debug: opens the backpack as if Tab were held.
func debug_open_inventory() -> void:
	Input.action_press("inventory")


func _input(event: InputEvent) -> void:
	if social_panel and social_panel.visible:
		if social_panel.handle_input(event):
			get_viewport().set_input_as_handled()
			return
		if social_panel.has_text_focus(): return
	if is_instance_valid(dossier) and dossier.visible:
		if event.is_action_pressed("character") or event.is_action_pressed("menu") or event.is_action_pressed("map") and dossier.tab == 2:
			dossier.close()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("map"):
			dossier.show_tab(2)
			get_viewport().set_input_as_handled()
		elif dossier.tab==2 and world_map.handle_key(event):
			get_viewport().set_input_as_handled()
		elif dossier.tab==2 and not dossier.map_takes_wheel() and minimap.visible and minimap.handle_zoom(event):
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(blessing_panel) and blessing_panel.visible:
		if event.is_action_pressed("menu") or event.is_action_pressed("interact"):
			blessing_panel.close()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("character"):
			blessing_panel.close()
			dossier.open()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("character") and not player.frozen and not player.controls_locked():
		dossier.open()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("legacy_dash"):
		legacy_cooldowns.use("dash")
	elif event.is_action_pressed("legacy_ability"):
		legacy_cooldowns.use(str(Legacy.state.get("active", "")))
	if account_bar.is_open():
		_tooltip.hide()
		if event.is_action_pressed("menu") or event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			account_bar.toggle()
			get_viewport().set_input_as_handled()
		elif account_bar.handle_scroll(event):
			get_viewport().set_input_as_handled()
		return
	if account_bar.handle_scroll(event):
		get_viewport().set_input_as_handled()
		return
	if chat and not player.frozen and not player.input_locked and not player.cinematic_locked and chat.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	# The big map is modal: a cursor for beacons and players, no character control.
	if minimap.expanded:
		if event.is_action_pressed("map") or event.is_action_pressed("menu") or event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			toggle_map()
			get_viewport().set_input_as_handled()
		elif minimap.handle_zoom(event):
			get_viewport().set_input_as_handled()
		return
	if player.controls_locked() or player.frozen: return
	if interaction_prompt.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if player.spatial_controller is SpaceTraversal and (player.spatial_controller as SpaceTraversal).consumes_event(event): return
	if Leisure.handle_input(player, event, interaction): return
	if interaction.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	# Wheel events reach _input before Godot scroll containers handle them.
	# Leave UI scrolling alone; only world/minimap wheel input changes zoom.
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		var hovered := get_viewport().gui_get_hovered_control()
		if hovered != null and hovered != minimap and not minimap.is_ancestor_of(hovered):
			return
	if minimap.handle_zoom(event):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("stats"):
		toggle_stats()
	elif event.is_action_pressed("map"):
		toggle_map()

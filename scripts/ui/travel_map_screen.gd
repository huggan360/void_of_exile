class_name TravelMapScreen
extends Control
## The travel map: what the realm gate and the valley's waygate open. The
## character has left its world (TravelMapWorld, realm "map" on the server),
## so this is all there is: a painted view of the world under drifting clouds
## (three layers at different depths that shift with the mouse), the places as
## art cards along the bottom, and the chosen place's page sliding in from the
## left like a tale's page in the Chronicler's book: its picture, what it is,
## and Enter. Party members on the map with you can go together: one asks
## (Enter together), everyone on the map answers Yes or No (Y / N), and when
## all say yes they travel into the same place (TravelMapServer). The party
## and where everyone is show in the lower left. Esc closes the page, then
## goes back where you came from. Offline it opens over the world instead.

const PLACES := [
	{id = "realm_1", name = "The Surface", eyebrow = "THE OPEN WORLD", kind = "Wilds", danger = "Dangerous",
		blurb = "A vast land of biomes, rivers and ruins under the Mother Tree. Monsters roam it, dungeons open in it and bosses wait at its edges. Essences and materials reward the brave."},
	{id = "hall", name = "The Tavern", eyebrow = "THE HEART OF EVERY JOURNEY", kind = "Town", danger = "Safe",
		blurb = "The town on its green island: the market and the forge, the Chronicler's tales, the Fellowship Hall and old friends by the fountain."},
	{id = "fellowship_valley", name = "Fellowship Valley", eyebrow = "HOME", kind = "Houses", danger = "Safe",
		blurb = "A quiet valley ringed by snowy mountains, where fellowships keep their houses, workshops, gardens and pets."},
]
const ART_DIR := "res://assets/ui/travel_map/places/"
const BACKGROUND := "res://assets/ui/travel_map/background.jpg"
const TOP := 150.0
const MARGIN := 32.0
const ON_MAP := "On the map"  # SocialServer._place_name

var main: Node
var came_from := "hall"
## Offline: over the world; Esc closes it and a choice travels as before.
var overlay := false

var _social: SocialClient
var _selected := ""
var _going := false
var _parallax := Vector2.ZERO
var _backdrop := ColorRect.new()
var _backdrop_mat := ShaderMaterial.new()
var _clouds: Array[ShaderMaterial] = []
var _shade := ColorRect.new()
var _shade_mat := ShaderMaterial.new()
var _cards := {}  # place id -> ChronicleCard
var _card_notes := {}  # place id -> Label
var _panel := PanelContainer.new()
var _panel_shown := false
var _panel_x := -600.0
var _party := VBoxContainer.new()
var _back_cap: KeyCap
var _timer_label: Label
var _vote_key := ""  # the vote the page was built for, to rebuild when it changes


static func open(host: Node, from: String, as_overlay := false) -> TravelMapScreen:
	for old: Node in host.get_tree().get_nodes_in_group("travel_map_screen"): old.queue_free()
	var screen := TravelMapScreen.new()
	screen.main = host
	screen.came_from = from if from != "" else "hall"
	screen.overlay = as_overlay
	GameScreen.mount(host, screen, 40)
	return screen


## Travel from anywhere (the Fellowship tab's Travel home).
static func travel_to(destination: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Node = tree.root.get_node_or_null("Main") if tree else null
	if main: main.travel.call_deferred(destination)


static func place(id: String) -> Dictionary:
	for p: Dictionary in PLACES:
		if p.id == id: return p
	return {}


func _ready() -> void:
	add_to_group("cursor_ui")  # frees the mouse in first and third person (Hud)
	add_to_group("travel_map_screen")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIStyle.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	_social = main.get("social") as SocialClient if main else null
	_build_backdrop()
	_build_top()
	_build_cards()
	_panel.add_theme_stylebox_override("panel", UIStyle.flat(Color(UIStyle.BG, .82), Color.TRANSPARENT, 8, 0))
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.clip_contents = true
	_panel.hide()
	add_child(_panel)
	_party.add_theme_constant_override("separation", 6)
	_party.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_party)
	if _social:
		_social.party_changed.connect(_refresh)
		_social.map_vote_changed.connect(_on_vote)
	resized.connect(_layout)
	_refresh()
	_layout()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.35)
	GameAudio.play("travel.map_open", Vector3.INF, {cooldown = 0.2})
	if _social and not _social.map_vote.is_empty(): _on_vote()


func _exit_tree() -> void:
	var hud: Variant = main.get("hud") if is_instance_valid(main) else null
	if hud is CanvasLayer and not bool(main.get("_traveling")): (hud as CanvasLayer).visible = true


# --- The world under the clouds -----------------------------------------------------------------

func _build_backdrop() -> void:
	var art: Texture2D = load(BACKGROUND) if ResourceLoader.exists(BACKGROUND) else null
	if art == null: art = load(ART_DIR + "realm_1.jpg") if ResourceLoader.exists(ART_DIR + "realm_1.jpg") else load("res://assets/ui/tactical/mother_tree_loading.png")
	_backdrop_mat.shader = preload("res://shaders/travel_map_backdrop.gdshader")
	_backdrop_mat.set_shader_parameter("art", art)
	_backdrop_mat.set_shader_parameter("art_size", art.get_size())
	_backdrop.material = _backdrop_mat
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	# Far and middle clouds over the land; the near ones come after the shade.
	_add_clouds(0.1, 0.32, 0.45, 0.5, 1.3)
	_add_clouds(0.45, 0.34, 0.5, 0.22, 7.9)
	_shade_mat.shader = preload("res://shaders/travel_map_shade.gdshader")
	_shade.material = _shade_mat
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_add_clouds(0.95, 0.3, 0.85, 0.0, 3.7)


func _add_clouds(depth: float, cover: float, opacity: float, centre: float, seed_value: float) -> void:
	var layer := ColorRect.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/travel_map_clouds.gdshader")
	mat.set_shader_parameter("depth", depth)
	mat.set_shader_parameter("cover", cover)
	mat.set_shader_parameter("opacity", opacity)
	mat.set_shader_parameter("centre", centre)
	mat.set_shader_parameter("seed", seed_value)
	layer.material = mat
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	_clouds.append(mat)


func _build_top() -> void:
	var top := VBoxContainer.new()
	top.add_theme_constant_override("separation", 0)
	top.position = Vector2(MARGIN + 8, 34)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var eyebrow := UIStyle.label("THE TRAVEL MAP", 18, UIStyle.ACCENT)
	eyebrow.add_theme_font_override("font", UIStyle.bold())
	eyebrow.add_theme_color_override("font_shadow_color", Color(0, 0, 0, .6))
	eyebrow.add_theme_constant_override("shadow_offset_y", 2)
	top.add_child(eyebrow)
	var title := UIStyle.heading("WHERE TO?", 64, UIStyle.TEXT)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, .55))
	title.add_theme_constant_override("shadow_offset_y", 3)
	top.add_child(title)
	add_child(top)
	# Esc, top right: back where you came from.
	var back := HBoxContainer.new()
	back.add_theme_constant_override("separation", 10)
	back.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_back_cap = KeyCap.new("Esc", "press", "", 24.0, "Back to " + str(main.place_name(came_from)) if not overlay else "Close")
	_back_cap.pressed.connect(_escape)
	back.add_child(_back_cap)
	add_child(back)
	back.position = Vector2(-MARGIN - 8, 44)
	back.set_meta("right", true)


func _build_cards() -> void:
	for i in PLACES.size():
		var p: Dictionary = PLACES[i]
		var card := ChronicleCard.new()
		card.art_dir = ART_DIR
		card.set_art(str(p.id), Color(0.3, 0.42, 0.55))
		card.set_look(0.12, 0.42, 0.42, 0.95)
		card.lift_px = 14.0
		card.clicked.connect(_select.bind(str(p.id)))
		card.mouse_entered.connect(func() -> void: GameAudio.play("travel.map_hover", Vector3.INF, {cooldown = 0.06}))
		var over := VBoxContainer.new()
		over.alignment = BoxContainer.ALIGNMENT_END
		over.add_theme_constant_override("separation", 0)
		over.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var number := UIStyle.label(str(i + 1), 15, Color(UIStyle.TEXT, .8))
		number.add_theme_font_override("font", UIStyle.bold())
		over.add_child(number)
		var name := UIStyle.heading(str(p.name).to_upper(), 28, UIStyle.TEXT)
		name.add_theme_color_override("font_shadow_color", Color(0, 0, 0, .6))
		name.add_theme_constant_override("shadow_offset_y", 2)
		over.add_child(name)
		var note := UIStyle.label("", 15, UIStyle.TEXT_DIM)
		over.add_child(note)
		card.content.add_child(over)
		card.resized.connect(func() -> void:
			over.position = Vector2(20, 0)
			over.size = card.size - Vector2(40, 14))
		add_child(card)
		_cards[p.id] = card
		_card_notes[p.id] = note


# --- Layout -------------------------------------------------------------------------------------

func _panel_width() -> float:
	return clampf(size.x * 0.27, 400.0, 500.0)


func _layout() -> void:
	if size.x < 10.0: return
	for child in get_children():
		if child.has_meta("right"): (child as Control).position = Vector2(size.x - (child as Control).get_combined_minimum_size().x - MARGIN - 8, 44)
	# The party, top right under Esc; the page has the whole left side.
	var party_w := _party.get_combined_minimum_size().x
	_party.position = Vector2(size.x - party_w - MARGIN - 8, 100)
	var w := _panel_width()
	_panel.size = Vector2(w, maxf(300.0, size.y - TOP - 28))
	_panel.custom_minimum_size = _panel.size
	_panel.position.y = TOP
	_place_cards(true)


func _place_cards(instant := false) -> void:
	var count := PLACES.size()
	var left := (MARGIN + _panel_width() + 24.0) if _panel_shown else 0.0
	var room := size.x - left - MARGIN
	var gap := 26.0
	var w := clampf((room - gap * (count - 1)) / count, 220.0, 360.0)
	var h := roundf(w * 0.62)
	var row_w := w * count + gap * (count - 1)
	var x0 := left + (room - row_w) * 0.5 + (MARGIN * 0.5 if not _panel_shown else 0.0)
	var y := size.y - h - 44.0
	for i in count:
		var card: ChronicleCard = _cards[PLACES[i].id]
		var goal := Vector2(x0 + i * (w + gap), y)
		card.size = Vector2(w, h)
		if instant: card.position = goal
		else: card.create_tween().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT).tween_property(card, "position", goal, 0.45)


# --- Refresh ------------------------------------------------------------------------------------

func _fellows_here() -> Array[String]:
	var names: Array[String] = []
	if _social == null or _social.party.is_empty() or overlay: return names
	for m: Dictionary in _social.party.get("members", []):
		if str(m.get("name", "")) != _social.my_name and str(m.get("place", "")) == ON_MAP: names.append(str(m.name))
	return names


func _refresh() -> void:
	for p: Dictionary in PLACES:
		var id := str(p.id)
		var bits: Array[String] = []
		if id == came_from or (Campaigns.is_tavern(came_from) and id == "hall") or (FellowshipValleyWorld.is_valley(came_from) and id == "fellowship_valley"):
			bits.append("You came from here")
		var there := 0
		if _social and not _social.party.is_empty():
			for m: Dictionary in _social.party.get("members", []):
				if str(m.get("name", "")) != _social.my_name and _is_at(str(m.get("place", "")), id): there += 1
		if there > 0: bits.append("%d of your party here" % there)
		if bits.is_empty(): bits.append("%s  -  %s" % [p.kind, p.danger])
		(_card_notes[id] as Label).text = "   ".join(bits)
		(_cards[id] as ChronicleCard).selected = id == _selected
	_fill_party()
	if _panel_shown: _show_page(_selected, true)
	_layout.call_deferred()


func _is_at(place_name: String, id: String) -> bool:
	match id:
		"hall": return place_name in ["Tavern", "Campaign Tavern"]
		"fellowship_valley": return place_name == "Fellowship Valley"
		"realm_1": return place_name.begins_with("The Surface") or place_name == "Campaign"
	return false


func _fill_party() -> void:
	for child in _party.get_children(): child.free()
	if overlay or _social == null: return
	var head := UIStyle.label("PARTY", UIStyle.SIZE_SMALL, UIStyle.ACCENT)
	head.add_theme_font_override("font", UIStyle.bold())
	head.size_flags_horizontal = Control.SIZE_SHRINK_END
	_party.add_child(head)
	if _social.party.is_empty():
		var lone := UIStyle.label("You travel alone. Invite friends from the Social panel to travel together.", 15, UIStyle.TEXT_DIM)
		lone.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lone.custom_minimum_size.x = 300
		var lone_glass := _glass(lone)
		lone_glass.size_flags_horizontal = Control.SIZE_SHRINK_END
		_party.add_child(lone_glass)
		return
	for m: Dictionary in _social.party.get("members", []):
		var me := str(m.get("name", "")) == _social.my_name
		var here := str(m.get("place", "")) == ON_MAP
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(9, 9)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.color = SocialClient.PARTY_COLOR if here else Color(UIStyle.TEXT_DIM, .5)
		row.add_child(dot)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", -2)
		var name_line := HBoxContainer.new()
		name_line.add_theme_constant_override("separation", 8)
		var name := UIStyle.label(str(m.get("name", "?")), 17, SocialClient.SELF_COLOR if me else SocialClient.PARTY_COLOR)
		name.add_theme_font_override("font", UIStyle.bold())
		name_line.add_child(name)
		if bool(m.get("leader", false)): name_line.add_child(UIStyle.label("Leader", 13, UIStyle.GOLD))
		column.add_child(name_line)
		var where := "On the map" if here else str(m.get("place", "")) if str(m.get("place", "")) != "" else "Travelling"
		column.add_child(UIStyle.label(where, 14, UIStyle.TEXT if here else UIStyle.TEXT_DIM))
		row.add_child(column)
		var glass := _glass(row)
		glass.custom_minimum_size.x = 240
		glass.size_flags_horizontal = Control.SIZE_SHRINK_END
		_party.add_child(glass)


func _glass(inner: Control) -> PanelContainer:
	var box := PanelContainer.new()
	box.set_meta("ui_glass", true)
	box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var style := UIStyle.flat(Color(UIStyle.BG, .7), Color.TRANSPARENT, 6, 0)
	style.content_margin_left = 12
	style.content_margin_right = 14
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	box.add_theme_stylebox_override("panel", style)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(inner)
	return box


# --- The page -----------------------------------------------------------------------------------

func _select(id: String) -> void:
	if _going: return
	if not _social or _social.map_vote.is_empty():
		_selected = id
	for key: String in _cards: (_cards[key] as ChronicleCard).selected = key == _selected
	_show_page(_selected, false)


func _show_page(id: String, rebuild_only: bool) -> void:
	if id == "": return
	var p := place(id)
	for child in _panel.get_children(): child.free()
	_timer_label = null
	var w := _panel_width()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	_panel.add_child(column)
	# The banner: the place's art with its name over it.
	var banner := ChronicleCard.new()
	banner.interactive = false
	banner.art_dir = ART_DIR
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.custom_minimum_size = Vector2(w, clampf(_panel.size.y * 0.3, 170.0, 270.0))
	banner.set_look(0.0, 0.3, 0.42, 0.97)
	banner.set_art(id, Color(0.3, 0.42, 0.55))
	column.add_child(banner)
	var over := VBoxContainer.new()
	over.alignment = BoxContainer.ALIGNMENT_END
	over.position = Vector2(24, 0)
	over.size = banner.custom_minimum_size - Vector2(48, 18)
	over.add_theme_constant_override("separation", 2)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var eyebrow := UIStyle.label(str(p.eyebrow), UIStyle.SIZE_SMALL, UIStyle.ACCENT)
	eyebrow.add_theme_font_override("font", UIStyle.bold())
	over.add_child(eyebrow)
	over.add_child(UIStyle.heading(str(p.name).to_upper(), 40, UIStyle.TEXT))
	banner.content.add_child(over)
	# The page.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for edge in ["left", "right"]: pad.add_theme_constant_override("margin_" + edge, 24)
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_theme_constant_override("margin_bottom", 10)
	scroll.add_child(pad)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	pad.add_child(page)
	var blurb := str(p.blurb)
	if id == "realm_1" and _social and str(_social.campaign_state().get("status", "")) == "active":
		blurb += " Your party's tale goes on: the gate leads into its own Surface."
	page.add_child(_note(blurb, UIStyle.TEXT, 18))
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 8)
	tiles.add_child(_tile("PLACE", str(p.kind)))
	tiles.add_child(_tile("DANGER", str(p.danger)))
	page.add_child(tiles)
	page.add_child(_mode_box(id))
	# Enter, at the foot.
	var foot := MarginContainer.new()
	for edge in ["left", "right", "bottom"]: foot.add_theme_constant_override("margin_" + edge, 22)
	foot.add_theme_constant_override("margin_top", 10)
	column.add_child(foot)
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	foot.add_child(buttons)
	_fill_actions(id, buttons)
	var close := KeyCap.new("Esc", "press", "", 20.0, "Close")
	close.lit = false
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.pressed.connect(_hide_page)
	buttons.add_child(close)
	if not _panel_shown:
		_panel_shown = true
		_panel.show()
		_panel.position.x = -w - 40.0
		_panel.modulate.a = 0.0
		var t := _panel.create_tween().set_parallel().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		t.tween_property(_panel, "position:x", MARGIN, .45)
		t.tween_property(_panel, "modulate:a", 1.0, .3)
		_place_cards()
	elif not rebuild_only:
		_panel.position.x = MARGIN


func _hide_page() -> void:
	if not _panel_shown or (_social and not _social.map_vote.is_empty()): return
	_panel_shown = false
	_selected = ""
	for key: String in _cards: (_cards[key] as ChronicleCard).selected = false
	var t := _panel.create_tween().set_parallel().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_IN)
	t.tween_property(_panel, "position:x", -_panel.size.x - 40.0, .3)
	t.tween_property(_panel, "modulate:a", 0.0, .25)
	t.chain().tween_callback(func() -> void: if not _panel_shown: _panel.hide())
	_place_cards()
	GameAudio.play("ui.close", Vector3.INF, {cooldown = 0.12})


## The box under the facts: alone, together, or the party's vote.
func _mode_box(id: String) -> Control:
	var vote := _social.map_vote if _social else {}
	var fellows := _fellows_here()
	var color := SocialClient.PARTY_COLOR if not fellows.is_empty() or not vote.is_empty() else UIStyle.ACCENT
	var box := PanelContainer.new()
	box.set_meta("ui_glass", true)
	var style := UIStyle.flat(Color(color.darkened(0.55), .55), Color.TRANSPARENT, 6, 14)
	style.border_width_left = 4
	style.border_color = color
	box.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	box.add_child(column)
	if not vote.is_empty():
		var head := HBoxContainer.new()
		var title := UIStyle.heading("ENTER TOGETHER?", 24, color)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		_timer_label = UIStyle.label("", 16, UIStyle.TEXT)
		head.add_child(_timer_label)
		column.add_child(head)
		column.add_child(_note("%s wants the party on the map to go to %s together. Everyone must say yes." % [str(vote.by), str(place(str(vote.dest)).get("name", "there"))], UIStyle.TEXT, 16))
		for m: Dictionary in vote.get("members", []):
			var row := HBoxContainer.new()
			var name := UIStyle.label(str(m.name), 17, SocialClient.SELF_COLOR if str(m.name) == _social.my_name else SocialClient.PARTY_COLOR)
			name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(name)
			var answer := str(m.get("answer", ""))
			row.add_child(_chip("READY" if answer == "yes" else "DECIDING", UIStyle.ACCENT if answer == "yes" else UIStyle.TEXT_DIM))
			column.add_child(row)
	elif not fellows.is_empty():
		column.add_child(UIStyle.heading("TRAVEL TOGETHER", 24, color))
		column.add_child(_note("%s %s on the map with you. Enter together and everyone here is asked; when all say yes you arrive in the same place." % [
			", ".join(fellows), "is" if fellows.size() == 1 else "are"], UIStyle.TEXT, 16))
	else:
		column.add_child(UIStyle.heading("TRAVEL ALONE", 24, color))
		column.add_child(_note("Party members who step onto the map join you here, and you can enter together." if _social and not _social.party.is_empty() and not overlay
			else "You go on your own. In a party, members on the map with you can enter together.", UIStyle.TEXT_DIM, 16))
	return box


func _fill_actions(id: String, into: VBoxContainer) -> void:
	var vote := _social.map_vote if _social else {}
	if not vote.is_empty():
		var mine := ""
		for m: Dictionary in vote.get("members", []):
			if str(m.name) == _social.my_name: mine = str(m.get("answer", ""))
		if mine == "":
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			row.add_child(_key_button("Y", "Yes, let's go", func() -> void: _answer(true), "primary", true))
			row.add_child(_key_button("N", "No", func() -> void: _answer(false), "stone", false))
			into.add_child(row)
		else:
			var wait := _note("Waiting for the others...", UIStyle.TEXT_DIM, 16)
			wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			into.add_child(wait)
			if str(vote.by) == _social.my_name:
				into.add_child(_key_button("N", "Call it off", func() -> void: _social_action(["cancel"]), "stone", true))
		return
	into.add_child(_key_button("E", "Enter" if _fellows_here().is_empty() else "Enter alone", _enter.bind(id), "primary" if _fellows_here().is_empty() else "stone", true))
	if not _fellows_here().is_empty():
		into.add_child(_key_button("T", "Enter together", func() -> void: _social_action(["together", id]), "primary", true))


func _key_button(key: String, caption: String, action: Callable, skin: String, expand: bool) -> Button:
	var b := UIStyle.button(caption)
	UIStyle.button_styles(b, skin)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 56)
	b.add_theme_font_size_override("font_size", 24 if skin == "primary" else 20)
	if expand: b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else: b.custom_minimum_size.x = 150
	b.pressed.connect(action)
	var cap := KeyCap.new(key, "press", "", 22.0)
	cap.lit = skin == "primary"
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(cap)
	b.resized.connect(func() -> void: cap.position = Vector2(14, (b.size.y - cap.get_combined_minimum_size().y) * 0.5))
	return b


# --- Going --------------------------------------------------------------------------------------

func _enter(id: String) -> void:
	if _going or id == "": return
	_going = true
	GameAudio.play("ui.confirm", Vector3.INF, {cooldown = 0.2})
	if overlay:
		main.travel.call_deferred(id)
		_fade_out()
	else:
		main.travel.call_deferred(id)  # the loading screen comes over this; the map closes with its world


func _escape() -> void:
	if _going: return
	if _panel_shown and (_social == null or _social.map_vote.is_empty()):
		_hide_page()
	elif overlay:
		_fade_out()
	elif _social == null or _social.map_vote.is_empty():
		_enter(came_from if not FellowshipValleyWorld.is_valley(came_from) or came_from == "fellowship_valley" else "fellowship_valley")


func _fade_out() -> void:
	set_process_input(false)
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.18)
	t.tween_callback(queue_free)


func _social_action(args: Array) -> void:
	if Net.is_client(): Net.client.send_action("map", args)


func _answer(yes: bool) -> void:
	GameAudio.play("ui.confirm" if yes else "ui.close", Vector3.INF, {cooldown = 0.12})
	_social_action(["answer", yes])


func _on_vote() -> void:
	var vote := _social.map_vote
	var key := JSON.stringify(vote)
	if key == _vote_key: return
	var started := _vote_key == "" or _vote_key == "{}"
	_vote_key = key
	if not vote.is_empty():
		if started: GameAudio.play("party_invite")
		_selected = str(vote.dest)
		for id: String in _cards: (_cards[id] as ChronicleCard).selected = id == _selected
		_show_page(_selected, _panel_shown)
	elif _panel_shown:
		_show_page(_selected, true)


# --- Input and motion ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _going or not is_visible_in_tree(): return
	if not (event is InputEventKey and event.pressed and not event.echo): return
	var vote := _social.map_vote if _social else {}
	var handled := true
	match (event as InputEventKey).keycode:
		KEY_ESCAPE: _escape()
		KEY_1, KEY_2, KEY_3:
			var i: int = (event as InputEventKey).keycode - KEY_1
			if i < PLACES.size(): _select(str(PLACES[i].id))
		KEY_E:
			if vote.is_empty() and _panel_shown: _enter(_selected)
		KEY_T:
			if vote.is_empty() and _panel_shown and not _fellows_here().is_empty(): _social_action(["together", _selected])
		KEY_Y:
			if not vote.is_empty(): _answer(true)
		KEY_N:
			if not vote.is_empty():
				if str(vote.by) == _social.my_name: _social_action(["cancel"])
				else: _answer(false)
		_: handled = false
	if handled: get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# The HUD stays away while the map is up (arriving shows it again).
	var hud: Variant = main.get("hud") if is_instance_valid(main) else null
	if hud is CanvasLayer and (hud as CanvasLayer).visible and not overlay: (hud as CanvasLayer).visible = false
	var goal := (get_local_mouse_position() / maxf(1.0, size.x) - Vector2(0.5, 0.5 * size.y / maxf(1.0, size.x))) * 2.0
	_parallax = _parallax.lerp(goal.clamp(Vector2(-1, -1), Vector2(1, 1)), 1.0 - exp(-delta * 2.5))
	_backdrop_mat.set_shader_parameter("parallax", _parallax)
	_backdrop_mat.set_shader_parameter("rect_size", size)
	for mat: ShaderMaterial in _clouds:
		mat.set_shader_parameter("parallax", _parallax)
		mat.set_shader_parameter("rect_size", size)
	_shade_mat.set_shader_parameter("panel", lerpf(float(_shade_mat.get_shader_parameter("panel")) if _shade_mat.get_shader_parameter("panel") != null else 0.0,
		1.0 if _panel_shown else 0.0, 1.0 - exp(-delta * 6.0)))
	_shade_mat.set_shader_parameter("panel_w", (_panel_width() + MARGIN * 2.0) / maxf(1.0, size.x))
	if _timer_label and _social and not _social.map_vote.is_empty():
		var left := float(_social.map_vote.get("until", 0.0)) - (Time.get_ticks_msec() / 1000.0 - _social.map_vote_at)
		_timer_label.text = "%d s" % maxi(0, ceili(left))


# --- Bits ---------------------------------------------------------------------------------------

func _chip(text: String, color: Color) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.set_meta("ui_glass", true)
	var box := UIStyle.flat(Color(0.04, 0.05, 0.055, .66), Color.TRANSPARENT, 4, 0)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	chip.add_theme_stylebox_override("panel", box)
	var label := UIStyle.label(text, 14, color)
	label.add_theme_font_override("font", UIStyle.bold())
	chip.add_child(label)
	return chip


func _tile(caption: String, value: String) -> PanelContainer:
	var tile := PanelContainer.new()
	tile.set_meta("ui_glass", true)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.add_theme_stylebox_override("panel", UIStyle.flat(Color(1, 1, 1, .05), Color.TRANSPARENT, 6, 10))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.add_child(UIStyle.label(caption, 14, UIStyle.TEXT_DIM))
	box.add_child(UIStyle.heading(value, 24, UIStyle.TEXT))
	tile.add_child(box)
	return tile


func _note(text: String, color := UIStyle.TEXT_DIM, font_size := UIStyle.SIZE_SMALL) -> Label:
	var label := UIStyle.label(text, font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

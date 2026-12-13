class_name CampaignBrowser
extends Control
## The Chronicler's book of tales, full screen like the dossier (U).
##
## The shelf: every story pack a tall art card, side by side in the middle.
## A pack opens onto its timeline: its tales as cards in order above a line of
## light (lit as far as the party has told it), scrolled sideways with the
## wheel, by dragging, or with the arrow keys. Choosing a tale lifts a small
## grey tab under it (Play / Resume / Start over) and slides the tale's page in
## from the left: its story, stars, times and rewards, and a Play button.
## Esc steps back: tale, then pack, then closes.

## The old book's size, still shared by the fleet panel.
const SIZE := Vector2(600, 520)
const PACK_ORDER := ["hidden_power", "astral_frontier"]
const NUMERALS := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV"]
const PACK_TINTS := {hidden_power = Color("6b4fa8"), astral_frontier = Color("2f6f9a")}
const TOP := 96.0
const MARGIN := 48.0

var social: SocialClient
var _runs := {}
## The chosen tale ("" = none). Setting it and calling _fill() opens its pack.
var _open := ""
## The pack whose timeline is open ("" = the shelf).
var _pack := ""

var _player: Node
var _backdrop := ColorRect.new()
var _backdrop_mat := ShaderMaterial.new()
var _shelf := Control.new()
var _timeline := Control.new()
var _strip := Control.new()
var _spine := ColorRect.new()
var _spine_mat := ShaderMaterial.new()
var _marks: TimelineMarks
var _cards := {}  # tale id -> ChronicleCard
var _order: Array = []  # tale ids along the timeline
var _tab: PanelContainer
var _info: PanelContainer
var _info_shown := false
var _back: Button
var _title := UIStyle.heading("The Chronicler's Tales", 34, UIStyle.TEXT)
var _summary := HBoxContainer.new()
var _hint := UIStyle.label("", UIStyle.SIZE_SMALL, Color(UIStyle.TEXT_DIM, .8))
var _bar := ScrollMeter.new()

# Timeline geometry and scrolling.
var _card_size := Vector2(300, 440)
var _gap := 60.0
var _cards_y := 0.0
var _spine_y := 0.0
var _content_w := 0.0
var _scroll := 0.0
var _target := 0.0
var _inset := MARGIN
var _press_x := 0.0
var _press_scroll := 0.0
var _pressing := false
var _dragged := false
var _velocity := 0.0
var _clicked_card := false
var _built_size := Vector2.ZERO
var _art_mix := 0.0


func _init(p_social: SocialClient) -> void:
	social = p_social


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 30
	var main := get_tree().current_scene
	if main and "player" in main: _player = main.get("player")
	_backdrop_mat.shader = preload("res://shaders/chronicle_backdrop.gdshader")
	_backdrop.material = _backdrop_mat
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(copy)
	for view: Control in [_shelf, _timeline]:
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		view.mouse_filter = Control.MOUSE_FILTER_PASS
		add_child(view)
	_strip.mouse_filter = Control.MOUSE_FILTER_PASS
	_timeline.add_child(_strip)
	_spine_mat.shader = preload("res://shaders/chronicle_spine.gdshader")
	_spine.material = _spine_mat
	_spine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(_spine)
	_marks = TimelineMarks.new()
	_strip.add_child(_marks)
	_bar.browser = self
	_timeline.add_child(_bar)
	_timeline.hide()
	# The tale's page blurs the timeline scrolling under it.
	var copy_cards := BackBufferCopy.new()
	copy_cards.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(copy_cards)
	_info = PanelContainer.new()
	_info.add_theme_stylebox_override("panel", UIStyle.flat(Color(UIStyle.BG, .74), Color.TRANSPARENT, 8, 0))
	_info.mouse_filter = Control.MOUSE_FILTER_STOP
	_info.clip_contents = true
	_info.hide()
	add_child(_info)
	_make_top()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -66
	_hint.offset_bottom = -40
	social.campaigns_listed.connect(func(runs: Dictionary) -> void:
		_runs = runs
		_refresh())
	social.party_changed.connect(_refresh)
	social.campaign(["list"])
	resized.connect(func() -> void:
		if size != _built_size: _refresh())
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, .22)
	GameAudio.play("ui.open", Vector3.INF, {cooldown = .12})
	_fill.call_deferred()


func _make_top() -> void:
	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = MARGIN
	top.offset_right = -MARGIN
	top.offset_top = 26
	top.offset_bottom = 26 + 54
	top.add_theme_constant_override("separation", 18)
	add_child(top)
	_back = UIStyle.button("Back")
	_back.custom_minimum_size = Vector2(130, 54)
	_back.add_theme_font_size_override("font_size", 22)
	_back.focus_mode = Control.FOCUS_NONE
	_back.pressed.connect(_go_back)
	top.add_child(_back)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_summary.add_theme_constant_override("separation", 10)
	_summary.alignment = BoxContainer.ALIGNMENT_END
	top.add_child(_summary)
	var close := UIStyle.button("Close  [Esc]")
	close.custom_minimum_size = Vector2(0, 54)
	close.add_theme_font_size_override("font_size", 22)
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(_close)
	top.add_child(close)


# --- Views ----------------------------------------------------------------------------

## Shows whatever _open / _pack say (the old entry point, kept for the QA tools).
func _fill() -> void:
	if _open != "":
		var pack := str(Campaigns.get_def(_open).get("pack", ""))
		if pack != _pack:
			_pack = pack
			_show_timeline(true)
		else:
			_build_timeline()
		_select(_open, true)
	elif _pack != "":
		_show_timeline(not _timeline.visible)
	else:
		_show_shelf(not _shelf.visible or _shelf.get_child_count() == 0)


## Rebuilds the open view in place (new run data, party changes, a resize).
func _refresh() -> void:
	if not is_node_ready() or _built_size == Vector2.ZERO: return
	if _pack == "":
		_build_shelf(false)
	else:
		_build_timeline()
		if _open != "": _select(_open, true)


func _show_shelf(animate: bool) -> void:
	_pack = ""
	_open = ""
	_hide_info()
	_back.visible = false
	_title.text = "The Chronicler's Tales"
	_hint.text = "Choose a story"
	_bar.hide()
	_crossfade(_timeline, _shelf)
	var tween := create_tween()
	tween.tween_method(_set_art_mix, _art_mix, 0.0, .45)
	_build_shelf(animate)
	_fill_summary()


func _show_timeline(animate: bool) -> void:
	_back.visible = true
	_title.text = str(Campaigns.PACKS.get(_pack, {}).get("title", "Other tales"))
	_hint.text = "Scroll or drag to move along the story  -  Esc to go back"
	var art := ChronicleCard.art_texture("packs/" + _pack)
	_backdrop_mat.set_shader_parameter("has_art", art != null)
	_backdrop_mat.set_shader_parameter("art", art)
	if art: _backdrop_mat.set_shader_parameter("art_size", art.get_size())
	_backdrop_mat.set_shader_parameter("tint", PACK_TINTS.get(_pack, Color(0.3, 0.35, 0.5)))
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_method(_set_art_mix, _art_mix, 1.0, .55)
	_crossfade(_shelf, _timeline)
	_build_timeline()
	_fill_summary()
	# Start where the party is in the story.
	var current := _current_index()
	_target = clampf(_center_scroll(current, MARGIN), 0.0, _max_scroll())
	_scroll = _target + (220.0 if animate else 0.0)
	if animate:
		for i in _order.size():
			var card: ChronicleCard = _cards[_order[i]]
			var goal := card.position
			card.position.x += 140.0
			card.modulate.a = 0.0
			var t := card.create_tween().set_parallel().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
			t.tween_property(card, "position", goal, .6).set_delay(.05 * i)
			t.tween_property(card, "modulate:a", 1.0, .35).set_delay(.05 * i)
		_spine.modulate.a = 0.0
		_marks.modulate.a = 0.0
		var s := create_tween().set_parallel()
		s.tween_property(_spine, "modulate:a", 1.0, .6).set_delay(.15)
		s.tween_property(_marks, "modulate:a", 1.0, .6).set_delay(.25)


func _set_art_mix(value: float) -> void:
	_art_mix = value
	_backdrop_mat.set_shader_parameter("art_mix", value)


func _crossfade(from: Control, to: Control) -> void:
	if from.visible:
		from.pivot_offset = size * 0.5
		var out := from.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		out.tween_property(from, "modulate:a", 0.0, .22)
		out.tween_property(from, "scale", Vector2.ONE * 1.04, .22)
		out.chain().tween_callback(from.hide)
	to.show()
	to.pivot_offset = size * 0.5
	to.scale = Vector2.ONE * 0.97
	to.modulate.a = 0.0
	var into := to.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	into.tween_property(to, "modulate:a", 1.0, .3).set_delay(.08)
	into.tween_property(to, "scale", Vector2.ONE, .35).set_delay(.08)


# --- The shelf ------------------------------------------------------------------------

func _packs() -> Array:
	var packs: Array = []
	for pack: String in PACK_ORDER:
		if Campaigns.PACKS.has(pack): packs.append(pack)
	for pack: String in Campaigns.PACKS:
		if not pack in packs: packs.append(pack)
	return packs


## A pack's tales in story order.
func _tales(pack: String) -> Array:
	var ids: Array = []
	for id: String in Campaigns.PACKS.get(pack, {}).get("campaigns", []):
		if Campaigns.LIST.has(id): ids.append(id)
	for id: String in Campaigns.LIST:
		if str(Campaigns.LIST[id].get("pack", "")) == pack and not id in ids: ids.append(id)
	return ids


func _build_shelf(animate: bool) -> void:
	_built_size = size
	for child in _shelf.get_children(): child.free()
	var packs := _packs()
	var h := clampf(size.y * 0.62, 380.0, 660.0)
	var w := roundf(h * 0.66)
	var gap := clampf(size.x * 0.03, 28.0, 56.0)
	var count := packs.size()
	if count * w + (count - 1) * gap > size.x - MARGIN * 2.0:
		w = floorf((size.x - MARGIN * 2.0 - (count - 1) * gap) / count)
		h = roundf(w / 0.66)
	var x0 := (size.x - (count * w + (count - 1) * gap)) * 0.5
	var y0 := TOP + maxf(0.0, (size.y - TOP - 70.0 - h) * 0.5)
	for i in count:
		var card := _pack_card(packs[i], i, Vector2(w, h))
		card.position = Vector2(x0 + i * (w + gap), y0)
		_shelf.add_child(card)
		if animate:
			var goal := card.position
			card.position.y += 60.0
			card.modulate.a = 0.0
			var t := card.create_tween().set_parallel().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
			t.tween_property(card, "position", goal, .7).set_delay(.1 + .08 * i)
			t.tween_property(card, "modulate:a", 1.0, .4).set_delay(.1 + .08 * i)


func _pack_card(pack: String, index: int, card_size: Vector2) -> ChronicleCard:
	var ids := _tales(pack)
	var def: Dictionary = Campaigns.PACKS.get(pack, {})
	var card := ChronicleCard.new()
	card.size = card_size
	card.lift_px = 16.0
	card.set_art("packs/" + pack, PACK_TINTS.get(pack, Color(0.3, 0.35, 0.5)))
	var told := ids.filter(func(id: String) -> bool: return str(_runs.get(id, {}).get("status", "")) == "done").size()
	var first: String = ids[0] if not ids.is_empty() else ""
	var open := first != "" and Campaigns.unlocked(first, {runs = _runs})
	var playing := social.campaign_playing()
	var playing_here := not playing.is_empty() and str(playing.get("id", "")) in ids
	card.locked = not open
	card.clicked.connect(_open_pack.bind(pack))
	# Chips along the top.
	var chips := HBoxContainer.new()
	chips.position = Vector2(20, 20)
	chips.size = Vector2(card_size.x - 40 - 30, 30)
	chips.add_theme_constant_override("separation", 8)
	chips.add_child(_chip("%d TALES" % ids.size(), UIStyle.TEXT))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chips.add_child(spacer)
	if playing_here: chips.add_child(_chip("PLAYING", UIStyle.BG, UIStyle.ACCENT))
	elif not open: chips.add_child(_chip("LOCKED", UIStyle.TEXT_DIM))
	elif told == ids.size() and told > 0: chips.add_child(_chip("COMPLETE", UIStyle.BG, UIStyle.ACCENT))
	card.content.add_child(chips)
	# Title block at the foot.
	var foot := VBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.position = Vector2(26, 0)
	foot.size = Vector2(card_size.x - 52, card_size.y - 26)
	foot.add_child(UIStyle.label("BOOK " + NUMERALS[mini(index, NUMERALS.size() - 1)], UIStyle.SIZE_SMALL, UIStyle.ACCENT))
	var title := UIStyle.heading(str(def.get("title", pack.capitalize())), clampi(int(card_size.x * 0.12), 30, 46), UIStyle.TEXT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(title)
	var blurb := _note(str(def.get("blurb", "")), Color(UIStyle.TEXT, .78), 17)
	blurb.max_lines_visible = 4
	foot.add_child(blurb)
	if not open and first != "":
		var needs := str(Campaigns.get_def(first).get("requires", ""))
		var after := str(Campaigns.get_def(needs).get("pack", ""))
		var needs_title := str(Campaigns.PACKS.get(after, {}).get("title", Campaigns.get_def(needs).get("title", "")))
		foot.add_child(UIStyle.label("Finish %s to open" % needs_title, UIStyle.SIZE_SMALL, UIStyle.TEXT_DIM))
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	foot.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var meter := Meter.new()
	meter.value = float(told) / maxf(1.0, float(ids.size()))
	meter.custom_minimum_size = Vector2(0, 14)
	meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(meter)
	row.add_child(UIStyle.label("%d/%d told" % [told, ids.size()], UIStyle.SIZE_SMALL, UIStyle.TEXT))
	var stars := _pack_stars(ids)
	if stars.y > 0:
		row.add_child(StarGlyph.new(2.0, UIStyle.ACCENT))
		row.add_child(UIStyle.label("%d/%d" % [stars.x, stars.y], UIStyle.SIZE_SMALL, UIStyle.TEXT))
	for child in row.get_children(): (child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(row)
	card.content.add_child(foot)
	_ignore_mouse(card.content)
	return card


func _pack_stars(ids: Array) -> Vector2i:
	var got := 0
	var most := 0
	for id: String in ids:
		var n: int = Campaigns.get_def(id).get("stars", []).size()
		most += n
		got += mini(n, int(_runs.get(id, {}).get("stars_best", 0)))
	return Vector2i(got, most)


func _fill_summary() -> void:
	for child in _summary.get_children(): child.free()
	var ids: Array = []
	for pack: String in ([_pack] if _pack != "" else _packs()): ids.append_array(_tales(pack))
	var stars := _pack_stars(ids)
	if stars.y <= 0: return
	var glyph := StarGlyph.new(2.6, UIStyle.ACCENT)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_summary.add_child(glyph)
	var count := UIStyle.heading("%d / %d" % [stars.x, stars.y], 24, UIStyle.TEXT)
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_summary.add_child(count)


func _open_pack(pack: String) -> void:
	_pack = pack
	_open = ""
	_show_timeline(true)


func _go_back() -> void:
	if _pack != "": _show_shelf(true)


# --- The timeline ---------------------------------------------------------------------

## Is this tale still a secret (hidden until the one before it is told)?
func _secret(id: String) -> bool:
	var def := Campaigns.get_def(id)
	var before: Dictionary = _runs.get(str(def.get("requires", "")), {})
	return def.get("hidden", false) and str(before.get("status", "")) != "done" and int(before.get("stars_best", 0)) <= 0


## The tale the party is on: playing, half told, or the first untold one.
func _current_index() -> int:
	var playing := social.campaign_playing()
	for i in _order.size():
		var id: String = _order[i]
		if not playing.is_empty() and str(playing.get("id", "")) == id: return i
	for i in _order.size():
		if str(_runs.get(_order[i], {}).get("status", "")) in ["paused", "active"]: return i
	for i in _order.size():
		if str(_runs.get(_order[i], {}).get("status", "")) != "done": return i
	return maxi(0, _order.size() - 1)


func _build_timeline() -> void:
	_built_size = size
	for id: String in _cards: (_cards[id] as Node).free()
	_cards.clear()
	if is_instance_valid(_tab): _tab.free()
	_order = _tales(_pack)
	var avail := size.y - TOP - 64.0
	var h := clampf(avail * 0.64, 280.0, 520.0)
	_card_size = Vector2(roundf(h * 0.68), roundf(h))
	_gap = roundf(_card_size.x * 0.2)
	var block := _card_size.y + 52.0 + 110.0
	_cards_y = TOP + 14.0 + maxf(0.0, (avail - block) * 0.5)
	_spine_y = _cards_y + _card_size.y + 52.0
	var n := _order.size()
	_content_w = n * _card_size.x + maxf(0, n - 1) * _gap
	var marks: Array = []
	var current := _current_index()
	for i in n:
		var id: String = _order[i]
		var card := _tale_card(id, i)
		card.position = Vector2(_node_x(i) - _card_size.x * 0.5, _cards_y)
		_strip.add_child(card)
		_cards[id] = card
		marks.append({x = _node_x(i), numeral = NUMERALS[mini(i, NUMERALS.size() - 1)], state = _mark_state(id, i == current)})
	_strip.move_child(_marks, -1)
	var reach := 260.0
	_spine.position = Vector2(-reach, _spine_y - 24.0)
	_spine.size = Vector2(_content_w + reach * 2.0, 48.0)
	_spine_mat.set_shader_parameter("length_px", _spine.size.x)
	_spine_mat.set_shader_parameter("height_px", 48.0)
	var current_open := n > 0 and Campaigns.unlocked(_order[current], {runs = _runs})
	var told_to := _node_x(current) if current_open else -reach
	if n > 0 and current == n - 1 and str(_runs.get(_order[current], {}).get("status", "")) == "done": told_to = _content_w + reach
	_spine_mat.set_shader_parameter("done_to", told_to + reach)
	var now_open := current_open and str(_runs.get(_order[current], {}).get("status", "")) != "done"
	_spine_mat.set_shader_parameter("now_at", _node_x(current) + reach if now_open else -1.0)
	_marks.position = Vector2.ZERO
	_marks.size = Vector2(_content_w, size.y)
	_marks.selected = _order.find(_open)
	_marks.setup(marks, _cards_y + _card_size.y, _spine_y)
	_backdrop_mat.set_shader_parameter("spine_y", _spine_y / maxf(1.0, size.y))
	_backdrop_mat.set_shader_parameter("screen_size", size)
	_bar.position = Vector2(size.x * 0.5 - 180.0, size.y - 34.0)
	_bar.size = Vector2(360.0, 10.0)
	_target = clampf(_target, 0.0, _max_scroll())
	_scroll = clampf(_scroll, -400.0, _max_scroll() + 400.0)


func _node_x(i: int) -> float:
	return i * (_card_size.x + _gap) + _card_size.x * 0.5


func _mark_state(id: String, current: bool) -> String:
	if _secret(id): return "secret"
	var status := _status(id)
	if not status[2]: return "locked"
	if str(_runs.get(id, {}).get("status", "")) == "done": return "done"
	return "current" if current else "open"


## A tale on the timeline: chapter, level, art, then status, title and stars.
func _tale_card(id: String, index: int) -> ChronicleCard:
	var def := Campaigns.get_def(id)
	var status := _status(id)
	var secret := _secret(id)
	var card := ChronicleCard.new()
	card.size = _card_size
	card.set_art("tales/" + id if not secret else "", PACK_TINTS.get(_pack, Color(0.3, 0.35, 0.5)).darkened(.5 if secret else 0.0),
		"" if secret else "packs/" + _pack)
	card.locked = not status[2] or secret
	card.can_click = func() -> bool: return not _dragged
	card.clicked.connect(func() -> void:
		_clicked_card = true
		if _open == id: _deselect()
		else: _select(id))
	var chips := HBoxContainer.new()
	chips.position = Vector2(16, 16)
	chips.size = Vector2(_card_size.x - 32 - 22, 28)
	chips.add_theme_constant_override("separation", 6)
	chips.add_child(_chip("CHAPTER " + NUMERALS[mini(index, NUMERALS.size() - 1)], UIStyle.TEXT))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chips.add_child(spacer)
	if not secret: chips.add_child(_chip("LV %d" % int(def.get("level", 1)), UIStyle.TEXT_DIM))
	card.content.add_child(chips)
	if secret:
		var mark := UIStyle.heading("?", int(_card_size.x * 0.42), Color(UIStyle.TEXT, .5))
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mark.size = Vector2(_card_size.x, _card_size.y * 0.62)
		card.content.add_child(mark)
	var foot := VBoxContainer.new()
	foot.add_theme_constant_override("separation", 4)
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.position = Vector2(18, 0)
	foot.size = Vector2(_card_size.x - 36, _card_size.y - 18)
	var state := "Untold" if secret else str(status[0])
	foot.add_child(UIStyle.label(state.to_upper(), UIStyle.SIZE_SMALL, UIStyle.TEXT_DIM if secret else status[1]))
	var title := UIStyle.heading("A tale yet untold" if secret else str(def.title), clampi(int(_card_size.x * 0.1), 22, 32), UIStyle.TEXT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.max_lines_visible = 3
	foot.add_child(title)
	var defs: Array = def.get("stars", [])
	if not defs.is_empty() and not secret:
		var stars := StarRow.new(2.0)
		var best := int(_runs.get(id, {}).get("stars_best", 0))
		stars.set_stars(range(defs.size()).map(func(i: int) -> bool: return i < best))
		foot.add_child(stars)
	card.content.add_child(foot)
	_ignore_mouse(card.content)
	return card


func _max_scroll() -> float:
	var room := size.x - _inset_goal() - MARGIN
	return maxf(0.0, _content_w - room)


func _inset_goal() -> float:
	return (_info_width() + 32.0 + 56.0) if _info_shown else MARGIN + 40.0


## Scroll that puts tale i in the middle of the room right of `inset`.
func _center_scroll(i: int, inset: float) -> float:
	if _order.is_empty(): return 0.0
	var room := size.x - inset - MARGIN
	return _node_x(i) - room * 0.5


func _process(delta: float) -> void:
	if is_instance_valid(_player) and "map_open" in _player: _player.set("map_open", true)
	if not _timeline.visible: return
	if not _pressing:
		_target = clampf(_target + _velocity * delta, 0.0, _max_scroll())
		_velocity *= exp(-delta * 5.0)
		if absf(_velocity) < 5.0: _velocity = 0.0
	_scroll = lerpf(_scroll, _target, 1.0 - exp(-delta * (22.0 if _pressing else 9.0)))
	_inset = lerpf(_inset, _inset_goal(), 1.0 - exp(-delta * 9.0))
	_strip.position.x = roundf(_inset - _scroll)
	_backdrop_mat.set_shader_parameter("parallax", _scroll / maxf(1.0, _content_w))
	_bar.visible = _max_scroll() > 1.0
	if _bar.visible:
		var room := size.x - _inset_goal() - MARGIN
		_bar.set_view(clampf(_scroll / maxf(1.0, _content_w), 0.0, 1.0), clampf(room / maxf(1.0, _content_w), 0.05, 1.0))


func scroll_to_fraction(fraction: float) -> void:
	_target = clampf(fraction * _content_w, 0.0, _max_scroll())


# --- Choosing a tale --------------------------------------------------------------------

func _select(id: String, instant := false) -> void:
	if not _cards.has(id): return
	_open = id
	for other: String in _cards:
		var card: ChronicleCard = _cards[other]
		card.selected = other == id
		card.dimmed = true
	_marks.selected = _order.find(id)
	_marks.queue_redraw()
	_show_tab(id)
	_show_info(id, instant)
	var goal := _center_scroll(_order.find(id), _inset_goal())
	_target = clampf(goal, 0.0, _max_scroll())
	_velocity = 0.0


func _deselect() -> void:
	_open = ""
	for other: String in _cards:
		(_cards[other] as ChronicleCard).selected = false
		(_cards[other] as ChronicleCard).dimmed = false
	_marks.selected = -1
	_marks.queue_redraw()
	if is_instance_valid(_tab):
		var tab := _tab
		_tab = null
		var t := tab.create_tween().set_parallel()
		t.tween_property(tab, "modulate:a", 0.0, .12)
		t.chain().tween_callback(tab.queue_free)
	_hide_info()


## The small grey tab under a chosen tale.
func _show_tab(id: String) -> void:
	if is_instance_valid(_tab): _tab.free()
	_tab = PanelContainer.new()
	var box := UIStyle.flat(Color(UIStyle.CONTROL_SURFACE.lightened(.04), .9), Color.TRANSPARENT, 6, 8)
	_tab.add_theme_stylebox_override("panel", box)
	_tab.mouse_filter = Control.MOUSE_FILTER_STOP
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_tab.add_child(row)
	var actions := _actions(id)
	if actions.is_empty():
		var why := UIStyle.label(_why_not(id), UIStyle.SIZE_SMALL, UIStyle.TEXT_DIM)
		why.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		why.custom_minimum_size.y = 40
		row.add_child(why)
	for action: Array in actions:
		var b := _button(action[0], action[1], "primary" if action[2] else "stone")
		b.custom_minimum_size = Vector2(0, 40)
		row.add_child(b)
	var shut := _button("X", _deselect)
	shut.custom_minimum_size = Vector2(40, 40)
	shut.tooltip_text = "Close"
	row.add_child(shut)
	var tab := _tab
	tab.draw.connect(func() -> void:
		var mid := tab.size.x * 0.5
		tab.draw_colored_polygon(PackedVector2Array([Vector2(mid - 9, 0), Vector2(mid, -9), Vector2(mid + 9, 0)]), box.bg_color))
	_strip.add_child(_tab)
	_tab.reset_size()
	var w := _tab.get_combined_minimum_size().x
	var x := _node_x(_order.find(id)) - w * 0.5
	_tab.position = Vector2(x, _spine_y + 70.0)
	_tab.modulate.a = 0.0
	var t := _tab.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_tab, "modulate:a", 1.0, .18)
	t.tween_property(_tab, "position:y", _spine_y + 58.0, .3)


func _info_width() -> float:
	return clampf(size.x * 0.28, 380.0, 520.0)


## The tale's page, sliding in from the left.
func _show_info(id: String, instant: bool) -> void:
	for child in _info.get_children(): child.free()
	var w := _info_width()
	_info.size = Vector2(w, size.y - TOP - 24.0)
	_info.custom_minimum_size = _info.size
	_info.position.y = TOP
	var def := Campaigns.get_def(id)
	var secret := _secret(id)
	var status := _status(id)
	var run: Dictionary = _runs.get(id, {})
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	_info.add_child(column)
	# The banner: the tale's art with its chapter and title over it.
	var banner := ChronicleCard.new()
	banner.interactive = false
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.custom_minimum_size = Vector2(w, clampf(_info.size.y * 0.3, 170.0, 280.0))
	banner.set_look(0.0, 0.3, 0.42, 0.97)
	banner.set_art("tales/" + id if not secret else "", PACK_TINTS.get(_pack, Color(0.3, 0.35, 0.5)).darkened(.5 if secret else 0.0),
		"" if secret else "packs/" + _pack)
	banner.locked = secret
	banner.resized.connect(func() -> void:
		for child in banner.content.get_children():
			if child is VBoxContainer: child.size = banner.size - Vector2(48, 18))
	column.add_child(banner)
	var over := VBoxContainer.new()
	over.alignment = BoxContainer.ALIGNMENT_END
	over.position = Vector2(24, 0)
	over.size = banner.custom_minimum_size - Vector2(48, 18)
	over.add_theme_constant_override("separation", 2)
	var index := _order.find(id)
	over.add_child(UIStyle.label("CHAPTER %s  -  %s" % [NUMERALS[mini(index, NUMERALS.size() - 1)],
		str(Campaigns.PACKS.get(_pack, {}).get("title", "")).to_upper()], UIStyle.SIZE_SMALL, UIStyle.ACCENT))
	var title := UIStyle.heading("A tale yet untold" if secret else str(def.title), 36, UIStyle.TEXT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	over.add_child(title)
	banner.content.add_child(over)
	_ignore_mouse(banner.content)
	# The page.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for edge in ["left", "right"]: pad.add_theme_constant_override("margin_" + edge, 24)
	pad.add_theme_constant_override("margin_top", 14)
	pad.add_theme_constant_override("margin_bottom", 10)
	scroll.add_child(pad)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	pad.add_child(page)
	page.add_child(UIStyle.label(("Untold" if secret else str(status[0])).to_upper(), UIStyle.SIZE_SMALL, UIStyle.TEXT_DIM if secret else status[1]))
	if secret:
		page.add_child(_note("This chapter is hidden until %s is told." % str(Campaigns.get_def(str(def.get("requires", ""))).get("title", "the tale before it")), UIStyle.TEXT, 18))
	else:
		page.add_child(_note(str(def.get("blurb", "")), UIStyle.TEXT, 18))
		var tiles := HBoxContainer.new()
		tiles.add_theme_constant_override("separation", 8)
		tiles.add_child(_tile("LEVEL", str(int(def.get("level", 1)))))
		tiles.add_child(_tile("LENGTH", _length_text(def)))
		tiles.add_child(_tile("REWARD", "%s XP" % _thousands(int(def.get("xp", 0)))))
		page.add_child(tiles)
		var defs: Array = def.get("stars", [])
		if not defs.is_empty():
			var best := mini(int(run.get("stars_best", 0)), defs.size())
			page.add_child(_section("STARS", "Best %d/%d" % [best, defs.size()]))
			var stars := StarRow.new(3.0)
			stars.set_stars(range(defs.size()).map(func(i: int) -> bool: return i < best))
			page.add_child(stars)
			for star: Dictionary in defs:
				var line := HBoxContainer.new()
				line.add_theme_constant_override("separation", 10)
				var glyph := StarGlyph.new(1.6, Color(UIStyle.TEXT_DIM, .7))
				glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				line.add_child(glyph)
				var text := _note(str(star.text), UIStyle.TEXT_DIM, UIStyle.SIZE_SMALL)
				text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				line.add_child(text)
				page.add_child(line)
		var times := _time_lines(id, def)
		if not times.is_empty():
			page.add_child(_section("TIME", ""))
			for pair: Array in times:
				var line := HBoxContainer.new()
				var key := UIStyle.label(pair[0], UIStyle.SIZE_SMALL, UIStyle.TEXT_DIM)
				key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				line.add_child(key)
				line.add_child(UIStyle.label(pair[1], UIStyle.SIZE_SMALL, UIStyle.TEXT))
				page.add_child(line)
	# Play, at the foot.
	var foot := MarginContainer.new()
	for edge in ["left", "right", "bottom"]: foot.add_theme_constant_override("margin_" + edge, 22)
	foot.add_theme_constant_override("margin_top", 8)
	column.add_child(foot)
	var foot_box := VBoxContainer.new()
	foot_box.add_theme_constant_override("separation", 8)
	foot.add_child(foot_box)
	var actions := _actions(id)
	if actions.is_empty():
		var why := _note(_why_not(id), UIStyle.TEXT_DIM, UIStyle.SIZE_SMALL)
		why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		foot_box.add_child(why)
	else:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		for action: Array in actions:
			var b := _button(action[0], action[1], "primary" if action[2] else "stone")
			b.custom_minimum_size = Vector2(0, 58)
			b.add_theme_font_size_override("font_size", 26 if action[2] else 20)
			if action[2]: b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(b)
		foot_box.add_child(row)
	if not _info_shown or not _info.visible:
		_info_shown = true
		_info.show()
		_info.position.x = -w - 40.0
		_info.modulate.a = 0.0
		var t := _info.create_tween().set_parallel().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		t.tween_property(_info, "position:x", 32.0, .01 if instant else .45)
		t.tween_property(_info, "modulate:a", 1.0, .01 if instant else .3)
	else:
		_info.position.x = 32.0


func _hide_info() -> void:
	if not _info_shown: return
	_info_shown = false
	var t := _info.create_tween().set_parallel().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_IN)
	t.tween_property(_info, "position:x", -_info.size.x - 40.0, .3)
	t.tween_property(_info, "modulate:a", 0.0, .25)
	t.chain().tween_callback(func() -> void: if not _info_shown: _info.hide())


## What the party can do with a tale: [caption, action, primary].
func _actions(id: String) -> Array:
	if _secret(id): return []
	var status := _status(id)
	var playing := social.campaign_playing()
	if not status[2] or not social.is_leader(): return []
	if not playing.is_empty() and str(playing.get("id", "")) == id: return []
	var run: Dictionary = _runs.get(id, {})
	var half_told: bool = str(run.get("status", "")) in ["paused", "active"]
	var done := str(run.get("status", "")) == "done"
	var start := func(over: bool) -> void:
		social.campaign(["start", id, true] if over else ["start", id])
		_close()
	if half_told:
		return [["Resume", start.bind(false), true], ["Start over", start.bind(true), false]]
	return [["Play again" if done else "Play", start.bind(false), true]]


func _why_not(id: String) -> String:
	var def := Campaigns.get_def(id)
	var needs := str(Campaigns.get_def(str(def.get("requires", ""))).get("title", ""))
	if _secret(id): return "Hidden until %s is told" % (needs if needs != "" else "the tale before it")
	var status := _status(id)
	var playing := social.campaign_playing()
	if not playing.is_empty() and str(playing.get("id", "")) == id: return "Your party is telling this tale"
	if def.get("coming_soon", false): return "Coming soon"
	if not status[2]: return "Finish %s first" % needs if needs != "" else "Locked"
	if not social.is_leader(): return "Only your party's leader can begin a tale"
	return ""


func _length_text(def: Dictionary) -> String:
	var limits: Array = []
	for star: Dictionary in def.get("stars", []):
		if star.get("id", "") == "time": limits.append(roundi(float(star.get("seconds", 0)) / 60.0))
	if limits.size() >= 2: return "%d-%d min" % [limits.min(), limits.max()]
	if limits.size() == 1: return "~%d min" % limits[0]
	return "~%d min" % maxi(10, roundi(def.get("steps", []).size() * 3.0 / 5.0) * 5)


## [label, value] lines for the TIME section.
func _time_lines(id: String, def: Dictionary) -> Array:
	var lines: Array = []
	var limits: Array = []
	for star: Dictionary in def.get("stars", []):
		if star.get("id", "") == "time": limits.append(int(star.get("seconds", 0)))
	limits.sort()
	limits.reverse()
	for i in limits.size():
		lines.append(["Star time" if limits.size() == 1 else ("Star time" if i == 0 else "Swift star time"), "under %d min" % roundi(limits[i] / 60.0)])
	var elapsed := float(_runs.get(id, {}).get("elapsed", 0.0))
	var playing := social.campaign_playing()
	if not playing.is_empty() and str(playing.get("id", "")) == id: elapsed = social.campaign_elapsed()
	if elapsed > 1.0 and str(_runs.get(id, {}).get("status", "")) != "done":
		lines.append(["Played so far", "%d:%02d" % [floori(elapsed / 60.0), int(elapsed) % 60]])
	return lines


static func _thousands(value: int) -> String:
	var text := str(value)
	var out := ""
	while text.length() > 3:
		out = " " + text.substr(text.length() - 3) + out
		text = text.substr(0, text.length() - 3)
	return text + out


## A run's state in words, its colour, and whether the tale can be played.
func _status(id: String) -> Array:
	var def := Campaigns.get_def(id)
	var run: Dictionary = _runs.get(id, {})
	var playing := social.campaign_playing()
	if not playing.is_empty() and playing.id == id:
		return ["Playing", UIStyle.GOOD, true]
	if not Campaigns.unlocked(id, {runs = _runs}):
		if def.get("coming_soon", false):
			return ["Coming soon", UIStyle.TEXT_DIM, false]
		return ["Locked", UIStyle.TEXT_DIM, false]
	match str(run.get("status", "")):
		"paused", "active":
			return ["Half told  %d/%d" % [int(run.step) + 1, def.steps.size()], UIStyle.ACCENT, true]
		"done":
			return ["Completed", UIStyle.GOLD, true]
	return ["New", UIStyle.TEXT, true]


# --- Input ----------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if event.is_action_pressed("menu") or event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if _open != "": _deselect()
		elif _pack != "": _go_back()
		else: _close()
		get_viewport().set_input_as_handled()
	elif _pack != "" and event is InputEventKey and event.pressed:
		var step := 0
		match event.keycode:
			KEY_LEFT: step = -1
			KEY_RIGHT: step = 1
			KEY_ENTER, KEY_KP_ENTER:
				if _open != "":
					var actions := _actions(_open)
					if not actions.is_empty(): (actions[0][1] as Callable).call()
				get_viewport().set_input_as_handled()
				return
		if step != 0 and not _order.is_empty():
			var at := _order.find(_open)
			_select(_order[clampi(_current_index() if at < 0 else at + step, 0, _order.size() - 1)])
			get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if _pack == "": return
	if event is InputEventMouseButton:
		var wheel := 0.0
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT: wheel = -1.0
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT: wheel = 1.0
		if wheel != 0.0:
			if event.pressed:
				_velocity = 0.0
				_target = clampf(_target + wheel * (_card_size.x + _gap) * 0.75 * maxf(event.factor, 1.0), 0.0, _max_scroll())
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressing = true
				_dragged = false
				_clicked_card = false
				_velocity = 0.0
				_press_x = event.position.x
				_press_scroll = _target
			else:
				_pressing = false
				if not _dragged and not _clicked_card and _open != "": _deselect()
				_clicked_card = false
			accept_event()
	elif event is InputEventMouseMotion and _pressing:
		var dx: float = event.position.x - _press_x
		if absf(dx) > 6.0: _dragged = true
		if _dragged:
			_target = clampf(_press_scroll - dx, -60.0, _max_scroll() + 60.0)
			var dt := maxf(get_process_delta_time(), 1.0 / 240.0)
			_velocity = lerpf(_velocity, -event.relative.x / dt, 0.35)
		accept_event()


func _close() -> void:
	GameAudio.play("ui.close", Vector3.INF, {cooldown = .12})
	set_process_input(false)
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, .15)
	t.tween_callback(queue_free)


func _exit_tree() -> void:
	if is_instance_valid(_player) and "map_open" in _player: _player.set("map_open", false)


# --- Bits -----------------------------------------------------------------------------

func _chip(text: String, color: Color, fill := Color(0.04, 0.05, 0.055, .66)) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.set_meta("ui_glass", true)  # sits on art: no screen blur under it
	var box := UIStyle.flat(fill, Color.TRANSPARENT, 4, 0)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	chip.add_theme_stylebox_override("panel", box)
	var label := UIStyle.label(text, 15, color)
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


func _section(caption: String, right: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var left := UIStyle.label(caption, UIStyle.SIZE_SMALL, UIStyle.ACCENT)
	left.add_theme_font_override("font", UIStyle.bold())
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	if right != "": row.add_child(UIStyle.label(right, UIStyle.SIZE_SMALL, UIStyle.TEXT))
	return row


func _note(text: String, color := UIStyle.TEXT_DIM, font_size := UIStyle.SIZE_SMALL) -> Label:
	var label := UIStyle.label(text, font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(caption: String, action: Callable, skin := "stone") -> Button:
	var b := UIStyle.button(caption)
	UIStyle.button_styles(b, skin)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	return b


static func _ignore_mouse(root: Node) -> void:
	for child in root.find_children("*", "Control", true, false):
		(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE


## Diamonds on the spine, the lines up to each card, and the chapter numerals.
class TimelineMarks extends Control:
	var marks: Array = []
	var card_bottom := 0.0
	var spine_y := 0.0
	var selected := -1

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func setup(p_marks: Array, p_card_bottom: float, p_spine_y: float) -> void:
		marks = p_marks
		card_bottom = p_card_bottom
		spine_y = p_spine_y
		queue_redraw()

	func _process(_delta: float) -> void:
		for mark: Dictionary in marks:
			if mark.state == "current":
				queue_redraw()
				return

	func _draw() -> void:
		var font := UIStyle.heading_font()
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 2.4)
		for i in marks.size():
			var mark: Dictionary = marks[i]
			var c := Vector2(mark.x, spine_y)
			var chosen := i == selected
			var lit: bool = mark.state in ["done", "current"]
			var tone := UIStyle.ACCENT if lit or chosen else Color(UIStyle.TEXT, .55 if mark.state == "open" else .3)
			draw_line(Vector2(c.x, card_bottom + 10.0), c - Vector2(0, 16), Color(tone, .55 if chosen else .25), 1.5 if chosen else 1.0, true)
			var r := 11.0 if chosen or mark.state == "current" else 8.0
			var diamond := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
			if mark.state == "current":
				var halo := r + 5.0 + pulse * 4.0
				draw_polyline(PackedVector2Array([c + Vector2(0, -halo), c + Vector2(halo, 0), c + Vector2(0, halo), c + Vector2(-halo, 0), c + Vector2(0, -halo)]),
					Color(UIStyle.ACCENT, .35 * (1.0 - pulse) + .1), 1.5, true)
			draw_colored_polygon(diamond, UIStyle.BG.darkened(.3))
			if mark.state == "done" or chosen:
				draw_colored_polygon(diamond, Color(tone, .95))
			var outline := diamond.duplicate()
			outline.append(diamond[0])
			draw_polyline(outline, tone, 2.0, true)
			if mark.state == "current" and not chosen:
				var inner := r * 0.45
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -inner), c + Vector2(inner, 0), c + Vector2(0, inner), c + Vector2(-inner, 0)]), Color(UIStyle.ACCENT, .6 + .4 * pulse))
			var text: String = "?" if mark.state == "secret" else str(mark.numeral)
			draw_string(font, Vector2(c.x - 60.0, c.y + r + 26.0), text, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 20,
				UIStyle.ACCENT if chosen else Color(UIStyle.TEXT, .7 if lit else .4))


## A thin bar under a pack card: how much of it is told.
class Meter extends Control:
	var value := 0.0

	func _draw() -> void:
		var y := size.y * 0.5
		draw_rect(Rect2(0, y - 2, size.x, 4), Color(1, 1, 1, .16))
		if value <= 0.0: return
		draw_rect(Rect2(0, y - 4, size.x * value, 8), Color(UIStyle.ACCENT, .18))
		draw_rect(Rect2(0, y - 2, size.x * value, 4), UIStyle.ACCENT)


## One pixel star like StarRow's.
class StarGlyph extends Control:
	var px := 2.0
	var color := UIStyle.ACCENT

	func _init(p_px := 2.0, p_color := UIStyle.ACCENT) -> void:
		px = p_px
		color = p_color
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(7, 7) * px

	func _draw() -> void:
		for y in StarRow.STAR.size():
			for x in StarRow.STAR[y].length():
				if StarRow.STAR[y][x] == "#": draw_rect(Rect2(Vector2(x, y) * px, Vector2.ONE * px), color)


## Where the view sits along the story; click or drag it to move.
class ScrollMeter extends Control:
	var browser: CampaignBrowser
	var _at := 0.0
	var _span := 1.0
	var _held := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func set_view(at: float, span: float) -> void:
		if not is_equal_approx(at, _at) or not is_equal_approx(span, _span):
			_at = at
			_span = span
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_held = event.pressed
			if _held: _jump(event.position.x)
			accept_event()
		elif event is InputEventMouseMotion and _held:
			_jump(event.position.x)
			accept_event()

	func _jump(x: float) -> void:
		browser.scroll_to_fraction(clampf(x / size.x - _span * 0.5, 0.0, 1.0))

	func _draw() -> void:
		draw_rect(Rect2(0, size.y * 0.5 - 1.5, size.x, 3), Color(1, 1, 1, .14))
		var x := _at * size.x
		draw_rect(Rect2(x, size.y * 0.5 - 2.5, maxf(24.0, _span * size.x), 5), Color(UIStyle.ACCENT, .85))

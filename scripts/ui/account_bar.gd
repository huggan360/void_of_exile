class_name AccountBar
extends Control
## Compact account XP meter and an icon-led, horizontally scrollable journey.

const BAR_ART_SIZE := Vector2(700, 110)
const BAR_SCALE := 0.9
const BAR_SIZE := BAR_ART_SIZE * BAR_SCALE
const HEADER_HEIGHT := BAR_SIZE.y
const DRAWER_WIDTH := 900.0
const DRAWER_HEIGHT := 380.0
const TRACK_INSET := DRAWER_WIDTH * 0.5
const CELL := 190.0
const TRACK_HEIGHT := 190.0
const YELLOW := UIStyle.ACCENT
const RED := UIStyle.ACCENT
const INK := Color("10131f")
const MUTED_GOLD := Color("62705d")

var dots := DotsCounter.new()
var _bar := Control.new()
var _plate := Panel.new()
const ROOTS := preload("res://assets/ui/tactical/silver_roots_xp_lime.png")
var _level_pulse := 0.0
var _drawer := PanelContainer.new()
var _clip := Control.new()
var _scroll := ScrollContainer.new()
var _backdrop := ColorRect.new()
var _scroll_tween: Tween
var _scroll_target := 0.0
var _track := Control.new()
var _progress := Label.new()
var _open := false
var _fill := 0.0
var _shown_fill := 0.0
var _shown_level := -1
var _fill_tween: Tween
var _drawer_tween: Tween
var _text := ""
var _hovered := false
var _reward_key := ""
var _markers: Array[LevelDiamond] = []
var _tiles: Array[RewardTile] = []


## The few non-item rewards get pictograms rather than explanatory text.
class RewardIcon extends Control:
	var reward := {}
	var item: Item
	var _art := ItemIcon.new()
	func _ready() -> void:
		# Keep the texture's owner alive for retained CanvasItem draw commands.
		item = AccountBar.reward_item(reward)
		_art.outline_color = Color(0.85,0.92,1.0,0.8)
		add_child(_art)
	func _draw() -> void:
		var c := size * 0.5
		var art_scale := 6 if size.y >= 76 else 4
		if item:
			var extent := Vector2.ONE * (72 if size.y >= 88 else 48)
			var at := c - extent * 0.5
			_art.position = at
			_art.size = extent
			_art.show_item(item)
		elif str(reward.get("type", "")) == "legacy":
			draw_texture_rect(LegacyArt.points_icon(), Rect2(c - Vector2.ONE * 25, Vector2.ONE * 50), false)
		elif str(reward.get("type", "")) == "chest":
			PixelArt.draw_rows(self, c - Vector2(6, 5.5) * art_scale, PackedStringArray([
				"..oooooooo..", ".oggggggggo.", "ogYgYYgYYggo", "ogYgYYgYYggo",
				"ogYggggggggo", "oooooooooooo", "ogYggooggYgo", "ogYggYYggYgo",
				"ogYggYYggYgo", "ogYggggggYgo", ".oooooooooo."]),
				{"o": Color("17131d"), "g": Color("935528"), "Y": YELLOW}, art_scale)
		else:
			PixelArt.draw_rows(self, c - Vector2(6, 5.5) * art_scale, PackedStringArray([
				"...oooo.....", "..ogYYYg....", "..oYYYYg....", "...oYYg.....",
				"....oo......", "..oggggo..Y.", ".ogYYYYgoYYY", "ogYYYYYYogY.",
				"ogYYYYYYgo..", "ogYYYYYYgo..", ".oooooooo..."]),
				{"o": Color("17131d"), "g": Color("935528"), "Y": YELLOW}, art_scale)



class RewardTile extends PanelContainer:
	var reward := {}
	var unlocked := false
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_HELP
		tooltip_text = str(reward.get("text", "Reward"))
		add_theme_stylebox_override("panel", UIStyle.panel_outlined(UIStyle.ACCENT) if unlocked else UIStyle.panel())
		var icon := RewardIcon.new()
		icon.reward = reward
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.modulate.a = 1.0 if unlocked else 0.65
		add_child(icon)
		if int(reward.get("count", 1)) > 1:
			var count := UIStyle.label("×%d" % int(reward.count), 16, YELLOW)
			count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			count.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			count.grow_vertical = Control.GROW_DIRECTION_BEGIN
			count.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(count)
	func _make_custom_tooltip(_for_text: String) -> Object:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UIStyle.popup_panel())
		# Give wrapping text a real width before it computes its height. A Label
		# first laid out at zero width can otherwise make this popup screen-high.
		panel.custom_minimum_size.x = 356
		panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var col := VBoxContainer.new()
		col.custom_minimum_size.x = 308
		col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		col.add_theme_constant_override("separation", 8)
		panel.add_child(col)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		col.add_child(row)
		var icon := RewardIcon.new()
		icon.reward = reward
		icon.custom_minimum_size = Vector2(64, 64)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.add_child(icon)
		var title := UIStyle.rich("[b]"+TextMarkup.color(AccountBar.reward_title(reward), UIStyle.GOLD)+"[/b]", 21)
		title.custom_minimum_size.x = 232
		title.size = Vector2(232, 0)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(title)
		var detail := UIStyle.rich(TextMarkup.escape(str(reward.get("text", ""))), 17)
		detail.custom_minimum_size.x = 308
		detail.size = Vector2(308, 0)
		col.add_child(detail)
		var caption := "Unlocked" if unlocked else "Unlocks at account level %d" % int(reward.level)
		var status := UIStyle.rich(TextMarkup.color(caption, UIStyle.GOOD if unlocked else UIStyle.TEXT_DIM), 15)
		status.custom_minimum_size.x = 308
		status.size = Vector2(308, 0)
		col.add_child(status)
		return panel


static func reward_item(reward: Dictionary) -> Item:
	match str(reward.get("type", "")):
		"start_item":
			return Items.make(str(reward.id)) if Items.exists(str(reward.get("id", ""))) else null
		"start_tier":
			var class_id := str(Account.character().get("class", "archer"))
			return PlayerClasses.gear_item(class_id, str(reward.get("slot", "weapon")), int(reward.get("tier", 1)))
	return null


static func reward_title(reward: Dictionary) -> String:
	match str(reward.get("type", "")):
		"legacy": return "Legacy Point"
		"chest": return "New vault chest"
		"slot": return "Character slot"
		"start_tier": return "Starting %s - Grade %d" % [str(reward.get("slot", "gear")), int(reward.get("tier", 1))]
		"start_item":
			var item := reward_item(reward)
			return item.item_name if item else "Starting supplies"
		"start": return "Your journey begins"
	return "Account reward"


func _ready() -> void:
	custom_minimum_size = BAR_SIZE
	# HUD normally hosts this counter. Standalone previews still own its nodes.
	if dots.get_parent()==null:
		add_child(dots)
		dots.hide()
	_bar.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	z_index = 10
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.size = BAR_SIZE
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_bar.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_bar.tooltip_text = "Account journey"
	_plate.position=Vector2(78,26)*BAR_SCALE
	_plate.size=Vector2(544,48)*BAR_SCALE
	_plate.show_behind_parent=true
	_plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var surface := UIStyle.flat(UIStyle.SURFACE,Color.TRANSPARENT,4,0)
	surface.skew=Vector2(-.14,0)
	_plate.add_theme_stylebox_override("panel",surface)
	_bar.add_child(_plate)
	_bar.draw.connect(_draw_bar)
	_bar.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			toggle()
			_bar.accept_event())
	_bar.mouse_entered.connect(_set_hovered.bind(true))
	_bar.mouse_exited.connect(_set_hovered.bind(false))
	add_child(_bar)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.025, 0.04, 0.16)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.z_index = 49
	_backdrop.hide()
	get_parent().add_child(_backdrop)
	_backdrop.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if _open: toggle()
		_backdrop.accept_event())
	_clip.position = Vector2((BAR_SIZE.x - DRAWER_WIDTH) * 0.5, HEADER_HEIGHT + 8)
	_clip.size = Vector2(DRAWER_WIDTH, 0)
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_clip)
	_drawer.size = Vector2(DRAWER_WIDTH, DRAWER_HEIGHT)
	_drawer.mouse_filter = Control.MOUSE_FILTER_STOP
	_drawer.add_theme_stylebox_override("panel", UIStyle.ornament_panel())
	_clip.add_child(_drawer)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_drawer.add_child(col)
	var header := HBoxContainer.new()
	var title := UIStyle.heading("Account journey", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	UIStyle.text(_progress, 18, YELLOW)
	header.add_child(_progress)
	var close := UIStyle.button("×")
	close.tooltip_text = "Close rewards"
	close.pressed.connect(toggle)
	header.add_child(close)
	col.add_child(header)
	_scroll.custom_minimum_size = Vector2(0, TRACK_HEIGHT + 18)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.mouse_force_pass_scroll_events = false
	_scroll.gui_input.connect(_scroll_input)
	_scroll.get_h_scroll_bar().gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and _scroll_tween:
			_scroll_tween.kill())
	_track.custom_minimum_size = Vector2(TRACK_INSET * 2 + (AccountLevels.MAX_LEVEL - 1) * CELL, TRACK_HEIGHT)
	_track.mouse_filter = Control.MOUSE_FILTER_PASS
	_track.gui_input.connect(_scroll_input)
	_track.draw.connect(_draw_track)
	_scroll.add_child(_track)
	col.add_child(_scroll)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	var previous := UIStyle.button("‹")
	previous.tooltip_text = "Previous rewards"
	previous.pressed.connect(func() -> void: _pan_scroll(-CELL * 2))
	footer.add_child(previous)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(spacer)
	var current := UIStyle.button("Your level")
	current.pressed.connect(func() -> void: _center_current(true))
	footer.add_child(current)
	var next := UIStyle.button("›")
	next.tooltip_text = "Next rewards"
	next.pressed.connect(func() -> void: _pan_scroll(CELL * 2))
	footer.add_child(next)
	col.add_child(footer)
	_drawer.position.y = -DRAWER_HEIGHT
	Account.changed.connect(_refresh)
	_refresh()


func _scroll_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		_pan_scroll(CELL * 0.65 * event.factor * (1 if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT] else -1))
		_scroll.accept_event()
	elif event is InputEventPanGesture:
		_pan_scroll((event.delta.x + event.delta.y) * 24.0)
		_scroll.accept_event()


func _scroll_to(value: float, smooth: bool) -> void:
	if _scroll_tween: _scroll_tween.kill()
	var bar := _scroll.get_h_scroll_bar()
	_scroll_target = clampf(value, bar.min_value, maxf(bar.min_value, bar.max_value - bar.page))
	if smooth:
		_scroll_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_scroll_tween.tween_property(_scroll, "scroll_horizontal", roundi(_scroll_target), 0.22).from(_scroll.scroll_horizontal)
	else:
		_scroll.scroll_horizontal = roundi(_scroll_target)


func _pan_scroll(amount: float) -> void:
	var start := _scroll_target if _scroll_tween and _scroll_tween.is_running() else float(_scroll.scroll_horizontal)
	_scroll_to(start + amount, true)


func handle_scroll(event: InputEvent) -> bool:
	if not _open or not _clip.get_global_rect().has_point(_clip.get_global_mouse_position()): return false
	if event is InputEventPanGesture or event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		_scroll_input(event)
		return true
	return false


func _set_hovered(value: bool) -> void:
	_hovered = value
	_bar.queue_redraw()


func toggle() -> void:
	_open = not _open
	if _drawer_tween: _drawer_tween.kill()
	if _open:
		# GUI picking follows tree order, independently of visual z_index.
		_backdrop.move_to_front()
		move_to_front()
		_backdrop.show()
		z_index = 50
		_fill_track()
		_center_current.call_deferred()
	else:
		if _scroll_tween: _scroll_tween.kill()
	_drawer_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_drawer_tween.tween_property(_clip, "size:y", DRAWER_HEIGHT if _open else 0.0, 0.25)
	_drawer_tween.tween_property(_drawer, "position:y", 0.0 if _open else -DRAWER_HEIGHT, 0.25)
	if not _open:
		_drawer_tween.chain().tween_callback(func() -> void:
			_backdrop.hide()
			z_index = 10)


func is_open() -> bool:
	return _open


func progress_position() -> float:
	var level := int(Account.progress().level)
	return minf(level_position(level) + _fill * CELL, level_position(AccountLevels.MAX_LEVEL))


static func level_position(level: int) -> float:
	return TRACK_INSET + (level - 1) * CELL


func _center_current(smooth := false) -> void:
	_scroll_to(progress_position() - _scroll.size.x * 0.5, smooth)


func _refresh() -> void:
	var p := Account.progress()
	var level := int(p.level)
	var previous_fill := _fill
	var previous_level := _shown_level
	_fill = 1.0 if level >= AccountLevels.MAX_LEVEL else clampf(float(p.into) / maxf(1.0, float(p.needed)), 0.0, 1.0)
	_text = "MAX ACCOUNT LEVEL" if level >= AccountLevels.MAX_LEVEL else "%s / %s  Account XP" % [_grouped(int(p.into)), _grouped(int(p.needed))]
	_progress.text = "Level %d    %d%% XP" % [level, roundi(_fill * 100)]
	if _shown_level < 0:
		_shown_fill = _fill
	elif previous_level != level or not is_equal_approx(previous_fill, _fill):
		if _fill_tween: _fill_tween.kill()
		_fill_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_fill_tween.tween_property(self, "_shown_fill", _fill, 0.3).from(_shown_fill)
	if previous_level>0 and level>previous_level: _level_pulse=1.0
	_shown_level = level
	_bar.queue_redraw()
	_track.queue_redraw()
	if _open: _fill_track()


func _fill_track() -> void:
	var key := JSON.stringify([Account.rewards(), Account.character().get("class", "archer"), int(Account.progress().level)])
	if key == _reward_key: return
	_reward_key = key
	for child in _track.get_children():
		_track.remove_child(child)
		child.queue_free()
	_markers.clear()
	_tiles.clear()
	var by_level := {1: [{type = "start", level = 1, text = "Create your characters and explore the realms."}]}
	for reward: Dictionary in Account.rewards():
		var l := int(reward.level)
		if not by_level.has(l): by_level[l] = []
		by_level[l].append(reward)
	for milestone: float in LegacyDefs.data().milestones:
		var l := int(milestone)
		if not by_level.has(l): by_level[l] = []
		by_level[l].append({type = "legacy", level = l, text = "+1 Legacy Point. Spend it in your Legacy tree (U)."})
	var current := int(Account.progress().level)
	for level in range(1, AccountLevels.MAX_LEVEL + 1):
		var marker := LevelDiamond.new(46.0)
		marker.position = Vector2(level_position(level) - 23, 29)
		marker.size = Vector2(46, 46)
		marker.level = level
		marker.unlocked = level <= current
		marker.tooltip_text = "Account level %d" % level
		_track.add_child(marker)
		_markers.append(marker)
		var rewards: Array = by_level.get(level, [])
		for i in rewards.size():
			var tile := RewardTile.new()
			tile.reward = rewards[i]
			tile.unlocked = level <= current
			tile.position = Vector2(level_position(level) - rewards.size() * 44 + i * 88, 104)
			tile.size = Vector2(80, 80)
			_track.add_child(tile)
			_tiles.append(tile)
	_track.queue_redraw()


func _process(delta: float) -> void:
	if _level_pulse>0:
		_level_pulse=maxf(0,_level_pulse-delta*1.5)
		_bar.queue_redraw()
	if _fill_tween and _fill_tween.is_running(): _bar.queue_redraw()


func _draw_track() -> void:
	var start := Vector2(level_position(1), 52)
	var end := Vector2(level_position(AccountLevels.MAX_LEVEL), 52)
	_track.draw_line(start, end, Color("34323b"), 10, true)
	_track.draw_line(start + Vector2(0, -4), end + Vector2(0, -4), MUTED_GOLD, 1, true)
	_track.draw_line(start, Vector2(progress_position(), 52), YELLOW, 6, true)
	for tile in _tiles:
		var x := level_position(int(tile.reward.level))
		_track.draw_line(Vector2(x, 77), Vector2(x, 100), MUTED_GOLD, 1, true)
	var x := progress_position()
	_track.draw_circle(Vector2(x, 52), 8, Color(1, 0.85, 0.45, 0.16))
	_track.draw_circle(Vector2(x, 52), 4, Color("fff1bc"))
	var caption := "MAX" if int(Account.progress().level) == AccountLevels.MAX_LEVEL else "YOU"
	_track.draw_string(UIStyle.bold(), Vector2(x - 15, 17), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, YELLOW)


func _draw_bar() -> void:
	_bar.draw_set_transform(Vector2.ZERO,0,Vector2.ONE*BAR_SCALE)
	var content_left := 104.0
	var content_right := 526.0
	var track := Rect2(content_left,60,content_right-content_left,8)
	_bar.draw_style_box(UIStyle.flat(Color(UIStyle.BG,.7),Color.TRANSPARENT,4,0),track)
	var width := track.size.x*clampf(_shown_fill,0,1)
	if width>.1:
		_bar.draw_style_box(UIStyle.flat(UIStyle.ACCENT,Color.TRANSPARENT,mini(4,roundi(width*.5)),0),Rect2(track.position,Vector2(width,track.size.y)))
	# Authored silver rootwork frames the live values without a rectangular rim.
	var art_color := Color(1,1,1,.88+_level_pulse*.12)
	var source_height := float(ROOTS.get_height())
	_bar.draw_texture_rect_region(ROOTS,Rect2(18,-7,112,112),Rect2(0,0,source_height,source_height),art_color)
	_bar.draw_texture_rect_region(ROOTS,Rect2(568,-3,108,108),Rect2(ROOTS.get_width()-source_height,0,source_height,source_height),art_color)
	_bar.draw_string(UIStyle.heading_font(),Vector2(content_left,46),"ACCOUNT",HORIZONTAL_ALIGNMENT_LEFT,170,23,UIStyle.TEXT)
	var readout := "MAX LEVEL" if _shown_level>=AccountLevels.MAX_LEVEL else _text.trim_suffix("  Account XP")
	var readout_width := UIStyle.bold().get_string_size(readout,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
	_bar.draw_string(UIStyle.bold(),Vector2(content_right-readout_width,46),readout,HORIZONTAL_ALIGNMENT_LEFT,-1,18,UIStyle.TEXT)
	var number := str(maxi(1,_shown_level))
	var font := UIStyle.heading_font()
	var level_area := Rect2(548,26,66,48)
	var font_size := 38
	while font_size>20 and (font.get_height(font_size)>level_area.size.y-4 or font.get_string_size(number,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x>level_area.size.x-12):
		font_size-=1
	var number_width := font.get_string_size(number,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	var number_center := level_area.get_center()
	var baseline := number_center.y+font.get_ascent(font_size)-font.get_height(font_size)*.5
	_bar.draw_string(font,Vector2(number_center.x-number_width*.5,baseline),number,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,UIStyle.TEXT)

static func _slanted(rect: Rect2, cut: float) -> PackedVector2Array:
	return PackedVector2Array([rect.position+Vector2(cut,0),Vector2(rect.end.x,rect.position.y),rect.end-Vector2(cut,0),Vector2(rect.position.x,rect.end.y)])


static func _grouped(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out


func _exit_tree() -> void:
	if is_instance_valid(dots) and dots.get_parent()==null: dots.free()
	if is_instance_valid(_backdrop): _backdrop.queue_free()

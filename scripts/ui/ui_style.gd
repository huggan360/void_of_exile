class_name UIStyle
## Shared tactical interface: graphite glass, lime accents and crisp typography.

const BG := Color("252a2d")
const BG_LIGHT := Color("34393b")
const SURFACE_OPACITY := 0.68
const SURFACE := Color("34393b", SURFACE_OPACITY)
const CONTROL_SURFACE := Color("3c4244", SURFACE_OPACITY)
const BUTTON_RADIUS := 5
const MINIMAP_RIM_ART_PIXELS := 2.5
const LEGACY := Color("dfbd83")
const OUTLINE := Color("0b1011")
const BEVEL_LIGHT := Color("58645d")
const BEVEL_DARK := Color("101617")
const TEXT := Color("eff3ea")
const TEXT_DIM := Color("a5b0aa")
const ACCENT := Color("c6f566")
const GOLD := Color("c6f566")
const GOOD := ACCENT
## Semantic colors shared by labels and BBCode.
const STAT := Color(0.45, 0.78, 1.0)
const DAMAGE := TEXT
const PROJECTILE := Color(0.45, 0.88, 0.88)
const EFFECT := Color(1.0, 0.7, 0.4)
const BAD := Color(1.0, 0.5, 0.5)
const DOTS := ACCENT
const SOULBOUND := Color(0.78, 0.65, 1.0)
const MP := Color(1.0, 0.75, 0.15)
const HP := Color("f06776")
const HP_LIGHT := Color("ffa0a7")
const MAGIC := MP
const MAGIC_LIGHT := Color(1.0, 0.95, 0.6)
const XP := ACCENT
## Name/badge color per grade G1...G8, and for Divine items.
const GRADE_COLORS := [Color(0.82, 0.82, 0.86), Color(0.7, 0.9, 0.6), Color(0.45, 0.92, 0.5),
		Color(0.45, 0.78, 1.0), Color(0.62, 0.55, 1.0), Color(0.86, 0.5, 1.0), Color(1.0, 0.62, 0.35),
		Color(1.0, 0.85, 0.35)]
const DIVINE_COLOR := Color(1.0, 0.55, 0.8)
const LEGENDARY_COLOR := Color("4ba9ff")
const ARTIFACT_COLOR := Color("65ef89")
## Everything that belongs to your fellowship (its screens, pressed tabs and
## buttons, fellow members' names) is red, so it never reads as your character.
const FELLOWSHIP := Color("ff5a5f")
const FELLOWSHIP_DEEP := Color("9e2a33")


static func grade_color(item: Item) -> Color:
	if item.is_artifact():
		return ARTIFACT_COLOR
	if item.is_legendary():
		return LEGENDARY_COLOR
	if item.is_divine():
		return DIVINE_COLOR
	return GRADE_COLORS[clampi(item.tier - 1, 0, GRADE_COLORS.size() - 1)]


static func stat_color(stat: String) -> Color:
	return HP_LIGHT if stat == "hp" else MP if stat == "mp" else STAT


static func stat_name(stat: String) -> String:
	return {"speed": "SPD", "attack": "ATK", "dexterity": "DEX", "defense": "DEF",
		"magic": "MAG", "regeneration": "REG", "hp": "HP", "mp": "MP"}.get(stat, stat.to_upper())


static func stat_text(stat: String, value: int, signed := true) -> String:
	return TextMarkup.color("%s %s" % [("%+d" % value) if signed else str(value), stat_name(stat)],
		BAD if value < 0 else stat_color(stat))


static func rich(text: String, font_size := SIZE_NORMAL) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.theme = theme()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("normal_font_size", font_size)
	label.add_theme_font_size_override("bold_font_size", font_size)
	label.text = text
	return label

## Stable control sizes preserve the existing HUD layout.
const SIZE_SMALL := 16
const SIZE_NORMAL := 18
const SIZE_LARGE := 24
static var _font: Font
static var _bold: Font
static var _italic: FontVariation
static var _theme: Theme
static var _boxes := {}
static var _heading_font: Font

static func font() -> Font:
	if _font == null: _font = load("res://fonts/Rajdhani-Medium.ttf")
	return _font

static func bold() -> Font:
	if _bold == null: _bold = load("res://fonts/Rajdhani-SemiBold.ttf")
	return _bold

static func italic() -> Font:
	if _italic == null:
		_italic = FontVariation.new()
		_italic.base_font = font()
		_italic.variation_transform = Transform2D(Vector2(1, 0), Vector2(-0.2, 1), Vector2.ZERO)
	return _italic


static func heading_font() -> Font:
	if _heading_font == null: _heading_font = load("res://fonts/BarlowCondensed-BoldItalic.ttf")
	return _heading_font


## Shared smooth font theme for both screen UI and world labels.
static func theme() -> Theme:
	if _theme != null: return _theme
	_theme = Theme.new()
	_theme.default_font = font()
	_theme.default_font_size = SIZE_NORMAL
	var tree := Engine.get_main_loop() as SceneTree
	if tree and not tree.node_added.is_connected(_shadow_added): tree.node_added.connect(_shadow_added)
	for type in ["Button", "OptionButton", "MenuButton"]:
		_theme.set_font("font", type, bold())
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var face := button_box(state)
			_theme.set_stylebox(state, type, face)
			_theme.set_stylebox(state + "_mirrored", type, face)
		_theme.set_stylebox("focus", type, focus_box())
		_theme.set_color("font_color", type, TEXT)
		_theme.set_color("font_hover_color", type, BG)
		_theme.set_color("font_pressed_color", type, BG)
		_theme.set_color("font_hover_pressed_color", type, BG)
		_theme.set_color("font_disabled_color", type, Color(TEXT_DIM, 0.45))
	for type in ["Label", "CheckButton", "CheckBox", "OptionButton"]:
		_theme.set_color("font_color", type, TEXT)
	_theme.set_font("bold_font", "RichTextLabel", bold())
	_theme.set_font("normal_font", "RichTextLabel", font())
	_theme.set_font("italics_font", "RichTextLabel", italic())
	_theme.set_color("default_color", "RichTextLabel", TEXT)
	for type in ["TabContainer", "TabBar"]:
		_theme.set_stylebox("tab_selected", type, panel_outlined(ACCENT))
		for state in ["tab_hovered", "tab_unselected", "tab_disabled"]: _theme.set_stylebox(state, type, panel())
		_theme.set_color("font_selected_color", type, ACCENT)
		_theme.set_color("font_unselected_color", type, TEXT_DIM)
	_theme.set_stylebox("panel", "TabContainer", content_panel())
	_theme.set_stylebox("panel", "ScrollContainer", content_panel(0))
	_theme.set_stylebox("panel", "PanelContainer", panel())
	_theme.set_stylebox("panel", "Panel", panel())
	for type in ["PopupMenu", "TooltipPanel"]: _theme.set_stylebox("panel", type, popup_panel())
	_theme.set_stylebox("hover", "PopupMenu", button_box("hover"))
	_theme.set_color("font_color", "PopupMenu", TEXT)
	_theme.set_color("font_hover_color", "PopupMenu", BG)
	for type in ["LineEdit", "TextEdit"]:
		_theme.set_stylebox("normal", type, field_box(false))
		_theme.set_stylebox("focus", type, field_box(true))
		_theme.set_stylebox("read_only", type, field_box(false))
		_theme.set_color("font_color", type, TEXT)
		_theme.set_color("font_placeholder_color", type, TEXT_DIM)
		_theme.set_color("caret_color", type, ACCENT)
		_theme.set_color("selection_color", type, Color(ACCENT, 0.22))
	for type in ["HScrollBar", "VScrollBar", "HSlider", "VSlider"]:
		_theme.set_stylebox("scroll" if type.ends_with("ScrollBar") else "slider", type, flat(Color("0b1112", .75), Color.TRANSPARENT, 3, 0))
		for state in ["grabber", "grabber_highlight", "grabber_pressed", "grabber_area", "grabber_area_highlight"]:
			var grab := flat(Color(ACCENT, .85 if state.contains("highlight") else .55), Color.TRANSPARENT, 3, 0)
			grab.content_margin_left = 5
			grab.content_margin_top = 5
			_theme.set_stylebox(state, type, grab)
		_theme.set_color("grabber", type, ACCENT)
	for type in ["HSeparator", "VSeparator"]:
		var line := StyleBoxLine.new()
		line.color = Color(TEXT_DIM, .18)
		line.vertical = type == "VSeparator"
		_theme.set_stylebox("separator", type, line)
	_theme.set_stylebox("background", "ProgressBar", flat(Color("0b1112"), Color.TRANSPARENT, 2, 0))
	_theme.set_stylebox("fill", "ProgressBar", flat(ACCENT, Color.TRANSPARENT, 2, 0))
	for type in ["CheckButton", "CheckBox"]:
		for name_value in ["checked", "checked_disabled", "unchecked", "unchecked_disabled"]:
			_theme.set_icon(name_value, type, _check_icon(name_value.begins_with("checked"), name_value.ends_with("disabled")))
	for type in ["HSlider", "VSlider"]:
		for state in ["grabber", "grabber_highlight", "grabber_disabled"]: _theme.set_icon(state, type, _check_icon(true, state.ends_with("disabled"), true))
	return _theme

static func _check_icon(on: bool, disabled := false, thumb := false) -> Texture2D:
	var image := Image.create(18 if thumb else 42, 18 if thumb else 24, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	var tint := Color(ACCENT, .35 if disabled else 1.0) if on else Color("56615d")
	for y in range(2, image.get_height()-2):
		for x in range(2, image.get_width()-2):
			image.set_pixel(x, y, tint if thumb else Color("34413b"))
	if not thumb:
		for y in range(5,19):
			for x in range(25 if on else 5,37 if on else 17): image.set_pixel(x,y,tint)
	return ImageTexture.create_from_image(image)

static func _shadow_added(node: Node) -> void:
	if node is Button:
		_attach_motion.call_deferred(node)
	if node is PanelContainer or node is Panel or node is Button or node is LineEdit or node is TextEdit:
		_attach_glass.call_deferred(node)

static func _attach_motion(target: Variant) -> void:
	if not is_instance_valid(target) or target.is_queued_for_deletion() or target.has_meta("ui_motion"): return
	target.set_meta("ui_motion", true)
	target.add_child(preload("res://scripts/ui/ui_motion.gd").new(), false, Node.INTERNAL_MODE_FRONT)

static func _attach_glass(target: Variant) -> void:
	if not is_instance_valid(target) or target.is_queued_for_deletion() or target.has_meta("ui_glass"): return
	var style := surface_style(target)
	if not style is StyleBoxFlat: return
	target.set_meta("ui_glass",true)
	target.add_child(preload("res://scripts/ui/ui_glass.gd").new(),false,Node.INTERNAL_MODE_FRONT)

static func surface_style(target: Control) -> StyleBox:
	if target.has_meta("ui_glass_style"): return target.get_meta("ui_glass_style")
	if target is Button:
		if target.flat: return null
		var state := "disabled" if target.disabled else "pressed" if target.is_pressed() else "hover" if target.is_hovered() else "normal"
		return target.get_theme_stylebox(state)
	if target is PanelContainer or target is Panel: return target.get_theme_stylebox("panel")
	if target is LineEdit or target is TextEdit: return target.get_theme_stylebox("focus" if target.has_focus() else "normal")
	return null

static func add_glass(target: Control, style: StyleBox = null) -> void:
	if style: target.set_meta("ui_glass_style",style)
	_attach_glass.call_deferred(target)

static func add_shadow(target: Variant, _rounded := false) -> void:
	# Broad nested drop shadows muddy glass. Large cards have a single soft shadow.
	if is_instance_valid(target) and target is Button: _attach_motion(target)

static func flat(fill: Color, _border := Color.TRANSPARENT, radius := 8, margin := 12.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = Color.TRANSPARENT
	box.set_border_width_all(0)
	box.set_corner_radius_all(radius)
	box.corner_detail = 8
	box.set_content_margin_all(margin)
	return box

static func panel() -> UIFrameBox:
	if not _boxes.has("panel"): _boxes.panel = framed(14)
	return _boxes.panel

static func panel_outlined(_color: Color) -> UIFrameBox:
	# Compatibility name: cards use fill, art and labels instead of outlines.
	if not _boxes.has("card"): _boxes.card = framed(12)
	return _boxes.card

static func framed(margin: float, _edge := 8) -> UIFrameBox:
	var box := UIFrameBox.new()
	box.set_content_margin_all(margin)
	return box

static func panel_fill() -> StyleBoxFlat:
	return flat(SURFACE, Color.TRANSPARENT, 5, 0)

static func ornament_panel() -> UIFrameBox:
	if not _boxes.has("window"):
		var box := framed(28)
		box.shadow_color = Color(0,0,0,.12)
		box.shadow_size = 12
		box.shadow_offset = Vector2(0,4)
		_boxes.window = box
	return _boxes.window

static func popup_panel() -> UIFrameBox:
	if not _boxes.has("popup"): _boxes.popup = framed(24)
	return _boxes.popup

static func content_panel(margin := 14.0) -> StyleBoxEmpty:
	var box := StyleBoxEmpty.new()
	box.set_content_margin_all(margin)
	return box

static func field_box(focused: bool) -> StyleBoxFlat:
	return flat(Color(BG_LIGHT.lightened(.1) if focused else BG_LIGHT,SURFACE_OPACITY),Color.TRANSPARENT,6,10)

static func slot(hovered := false) -> StyleBoxFlat:
	var key := "slot_"+str(hovered)
	if not _boxes.has(key): _boxes[key] = flat(Color(BG_LIGHT.lightened(.18) if hovered else BG_LIGHT,SURFACE_OPACITY),Color.TRANSPARENT,6,0)
	return _boxes[key]

static func focus_box() -> StyleBoxFlat:
	# Focus is a full button fill, never an outline around a gray face.
	return flat(Color.TRANSPARENT,Color.TRANSPARENT,0,0)

static func button_box(state: String, skin := "stone") -> StyleBoxFlat:
	var key := "button_"+state+skin
	if _boxes.has(key): return _boxes[key]
	var primary := skin in ["primary","green","fellowship"]
	var active := primary or state in ["hover","pressed","hover_pressed"]
	var fill := CONTROL_SURFACE
	if active: fill = BAD if skin=="red" else FELLOWSHIP if skin.begins_with("fellowship") else ACCENT
	if state in ["pressed","hover_pressed"]: fill = fill.darkened(.07)
	if state=="disabled": fill = CONTROL_SURFACE
	if skin=="selector":
		fill=CONTROL_SURFACE
		if state=="hover": fill=Color(CONTROL_SURFACE.lightened(.10),SURFACE_OPACITY)
		elif state in ["pressed","hover_pressed"]: fill=Color(CONTROL_SURFACE.darkened(.06),SURFACE_OPACITY)
	var box := flat(fill,Color.TRANSPARENT,BUTTON_RADIUS,8)
	box.content_margin_left=18
	box.content_margin_right=18
	if skin=="selector":
		if state in ["pressed","hover_pressed"]:
			box.set_border_width_all(2)
			box.border_color=ACCENT
	elif primary or active or skin in ["tab","fellowship_tab"]:
		box.skew=Vector2(-.18,0)
	_boxes[key]=box
	return box

## Existing skin names map to semantic actions, so shops and forge stay consistent.
static func button_styles(target: Button, skin := "stone") -> void:
	target.set_meta("ui_button_skin",skin)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var box := button_box(state, skin)
		target.add_theme_stylebox_override(state, box)
		target.add_theme_stylebox_override(state + "_mirrored", box)
	target.add_theme_stylebox_override("focus", focus_box())
	var primary := skin in ["primary", "green", "fellowship"]
	target.add_theme_color_override("font_color",BG if primary else TEXT)
	for state in ["font_hover_color","font_pressed_color","font_hover_pressed_color"]: target.add_theme_color_override(state,TEXT if skin=="selector" else BG)
	target.set_meta("ui_style_revision",int(target.get_meta("ui_style_revision",0))+1)
	target.add_theme_color_override("font_disabled_color", Color(TEXT_DIM, .42))
	target.add_theme_font_override("font", bold())
	target.add_theme_font_size_override("font_size", SIZE_NORMAL)
	target.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if target.has_meta("ui_motion_driver"):
		var driver: Variant=target.get_meta("ui_motion_driver")
		if is_instance_valid(driver): driver.refresh_styles()

## Applies the standard text look to a control.
static func text(target: Control, size := SIZE_NORMAL, color := TEXT) -> void:
	target.add_theme_font_override("font", heading_font() if size >= SIZE_LARGE else font())
	target.add_theme_font_size_override("font_size", size)
	target.add_theme_color_override("font_color", color)
	if target is Button:
		target.add_theme_color_override("font_hover_color",BG)
		target.add_theme_color_override("font_pressed_color",BG)
	target.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.3))
	target.add_theme_constant_override("shadow_offset_x", 0)
	target.add_theme_constant_override("shadow_offset_y", 1)


## Conversations share the same quiet glass card as the rest of the interface.
static func dialogue_panel() -> UIFrameBox:
	return framed(24)


static func dialogue_separator() -> HSeparator:
	var separator := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = GOLD
	line.thickness = 1
	separator.add_theme_stylebox_override("separator", line)
	separator.add_theme_constant_override("separation", 12)
	separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return separator


static func dialogue_text(target: RichTextLabel) -> void:
	target.add_theme_font_size_override("normal_font_size", 24)
	target.add_theme_font_size_override("bold_font_size", 24)
	target.add_theme_font_override("italics_font", italic())
	target.add_theme_font_size_override("italics_font_size", 24)
	target.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	target.add_theme_constant_override("shadow_offset_x", 0)
	target.add_theme_constant_override("shadow_offset_y", 1)
	target.add_theme_constant_override("outline_size", 0)
	target.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))


static func label(content: String, size := SIZE_NORMAL, color := TEXT) -> Label:
	var l := Label.new()
	l.text = content
	text(l, size, color)
	return l


## Bold heading label.
static func heading(content: String, size := SIZE_LARGE, color := GOLD) -> Label:
	var l := label(content, size, color)
	l.add_theme_font_override("font", heading_font())
	return l


## A reusable pixel button with stable text and geometry.
static func button(caption: String) -> Button:
	var b := Button.new()
	b.text = caption
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button_styles(b)
	return b

## Fade only at explicit screen-open boundaries, never from draw or refresh loops.
static func reveal(target: Control) -> void:
	if not target.is_inside_tree(): return
	var previous: Tween = target.get_meta("ui_reveal") if target.has_meta("ui_reveal") else null
	if is_instance_valid(previous): previous.kill()
	target.modulate.a = 0.0
	var tween := target.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	target.set_meta("ui_reveal",tween)
	tween.tween_property(target,"modulate:a",1.0,.18)
	GameAudio.play("ui.open",Vector3.INF,{cooldown=.12})

class_name GameAlerts
extends VBoxContainer
## Alerts the developers post on the website's admin panel (News & alerts), shown
## as cards at the top right of the HUD, left of the gear column. The account
## service answers GET /public/notices?for=game; this asks once a minute.
##   info      blue    closes with the x
##   warning   yellow  closes with the x
##   critical  red     stays until the developers end it
## A closed alert is remembered by id and rev (user://notices.cfg), so an edited
## alert shows again. Same look as the launcher's bars (void_of_exile_launcher
## scripts/notices.gd) and the admin page's preview.

const RECHECK := 60.0
const FILE := "user://notices.cfg"
const WIDTH := 340.0
const COLORS := {info = Color("73c7ff"), warning = Color("ffcc33"), critical = Color("ff5a5f")}
const NAMES := {info = "Information", warning = "Warning", critical = "Critical"}

var _alerts: Array = []
var _shown := ""
var _wait := 3.0
var _fetching := false


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	custom_minimum_size.x = WIDTH
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0 and not _fetching:
		_wait = RECHECK
		_fetch()


func _fetch() -> void:
	if Account.api.base_url == "": return
	_fetching = true
	var r := await Account.api.call_api("GET", "/public/notices?for=game")
	_fetching = false
	if not is_inside_tree() or not r.ok: return
	_alerts = r.data.get("alerts", [])
	_show_cards()


static func _closed() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(FILE)
	return cfg.get_value("notices", "closed", {})


func _close(n: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.load(FILE)
	var all: Dictionary = cfg.get_value("notices", "closed", {})
	all[str(n.get("id", 0))] = int(n.get("rev", 1))
	cfg.set_value("notices", "closed", all)
	cfg.save(FILE)
	_show_cards()


func _show_cards() -> void:
	var shut := _closed()
	var show: Array = _alerts.filter(func(n: Dictionary) -> bool:
		return not n.get("closable", true) or int(shut.get(str(n.get("id", 0)), 0)) != int(n.get("rev", 1)))
	var key := JSON.stringify(show)
	if key == _shown: return
	var before := {}
	for c in get_children(): before[c.get_meta("key", "")] = true
	_shown = key
	for c in get_children(): c.queue_free()
	for n: Dictionary in show:
		var card := _card(n)
		add_child(card)
		if not before.has(card.get_meta("key")):  # new ones fade in
			card.modulate.a = 0.0
			card.create_tween().tween_property(card, "modulate:a", 1.0, 0.35)


func _card(n: Dictionary) -> Control:
	var level := str(n.get("level", "info"))
	var tint: Color = COLORS.get(level, COLORS.info)
	var card := PanelContainer.new()
	card.set_meta("key", "%s:%s" % [n.get("id", 0), n.get("rev", 1)])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := UIStyle.flat(Color(UIStyle.BG, 0.9), Color.TRANSPARENT, 6, 0)
	style.border_width_top = 3
	style.border_color = tint
	style.content_margin_left = 14
	style.content_margin_right = 10
	style.content_margin_top = 9
	style.content_margin_bottom = 11
	card.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	card.add_child(col)
	var top := HBoxContainer.new()
	var kind := Label.new()
	kind.text = str(NAMES.get(level, "Information")).to_upper()
	UIStyle.text(kind, 13, tint)
	kind.add_theme_font_override("font", UIStyle.bold())
	kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(kind)
	if n.get("closable", true):
		top.add_child(_close_button(n))
	col.add_child(top)
	var title := Label.new()
	title.text = str(n.get("title", ""))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UIStyle.text(title, 22, UIStyle.TEXT)
	title.add_theme_font_override("font", UIStyle.heading_font())
	col.add_child(title)
	var body := str(n.get("body", ""))
	if body != "":
		var line := Label.new()
		line.text = body
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UIStyle.text(line, 16, Color(UIStyle.TEXT, 0.88))
		col.add_child(line)
	var link := str(n.get("link", ""))
	if link != "":
		var more := UIStyle.button("Read more")
		more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		more.pressed.connect(OS.shell_open.bind(link))
		col.add_child(more)
	return card


## A small x drawn with lines (the game fonts have no cross glyph).
func _close_button(n: Dictionary) -> Button:
	var b := Button.new()
	b.flat = true
	b.custom_minimum_size = Vector2(22, 22)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = "Close"
	for s in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	b.draw.connect(func() -> void:
		var c := b.size * 0.5
		var col := UIStyle.TEXT if b.is_hovered() else UIStyle.TEXT_DIM
		b.draw_line(c + Vector2(-5, -5), c + Vector2(5, 5), col, 2.0, true)
		b.draw_line(c + Vector2(5, -5), c + Vector2(-5, 5), col, 2.0, true))
	b.mouse_entered.connect(b.queue_redraw)
	b.mouse_exited.connect(b.queue_redraw)
	b.pressed.connect(_close.bind(n))
	return b

class_name EventBanner
extends PanelContainer
## A big framed notice at the top of the screen, under the boss bar: the realm
## closing (with its countdown), the castle's March (bands left, how many reached
## the castle), and other world-wide moments. One notice at a time; the newest
## wins. Anyone can reach it through EventBanner.instance.

static var instance: EventBanner

var _title := Label.new()
var _line := Label.new()
var _clock := Label.new()
var _key := ""
var _ends_at := -1.0  # local Time ticks (s); < 0 = no countdown
var _hide_at := -1.0


func _ready() -> void:
	instance = self
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UIStyle.panel_outlined(UIStyle.GOLD))
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 2)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	for label: Label in [_title, _line, _clock]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(label)
	UIStyle.text(_title, 26, UIStyle.GOLD)
	_title.add_theme_font_override("font", UIStyle.heading_font())
	UIStyle.text(_line, UIStyle.SIZE_NORMAL, UIStyle.TEXT)
	UIStyle.text(_clock, 30, UIStyle.HP_LIGHT)
	_clock.add_theme_font_override("font", UIStyle.heading_font())
	hide()


func _exit_tree() -> void:
	if instance == self: instance = null


## Shows a notice. `seconds` >= 0 adds a countdown; `hold` > 0 hides it after that long.
func show_event(key: String, title: String, line: String, color := UIStyle.GOLD, seconds := -1.0, hold := -1.0) -> void:
	_key = key
	_title.text = title
	_title.add_theme_color_override("font_color", color)
	_line.text = line
	_line.visible = line != ""
	_ends_at = _now() + seconds if seconds >= 0.0 else -1.0
	_clock.visible = seconds >= 0.0
	_hide_at = _now() + hold if hold > 0.0 else -1.0
	_tick()
	show()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)


## Changes the line under the title of the notice `key`, if it is showing.
func set_line(key: String, line: String) -> void:
	if _key != key or not visible: return
	_line.text = line
	_line.visible = line != ""


func clear(key: String) -> void:
	if _key == key: hide()


func showing(key: String) -> bool:
	return visible and _key == key


func _process(_delta: float) -> void:
	if visible: _tick()


func _tick() -> void:
	if _hide_at > 0.0 and _now() >= _hide_at:
		hide()
		return
	if _ends_at >= 0.0:
		var left := maxi(0, ceili(_ends_at - _now()))
		_clock.text = "%d:%02d" % [left / 60, left % 60]


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

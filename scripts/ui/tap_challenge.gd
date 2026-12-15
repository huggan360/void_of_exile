class_name TapChallenge
extends PanelContainer
## Tap a key again and again: each tap fills the keycap's track, which runs
## out at a steady pace, so only a steady rhythm fills it all the way. For
## boss fights and tale moments (pull free, hold a door, haul a rope):
##   hud.tap_challenge.start("Pull free", "interact", func(won: bool) -> void: ...)
## It reads the key itself and does not swallow it.
signal finished(won: bool)
var action := "interact"
## The track's fill, 0 to 1.
var fill := 0.0
var _taps := 10
var _drain := 0.3
var _time_limit := 0.0
var _clock := 0.0
var _running := false
var _done: Callable
var _cap := KeyCap.new("E", "tap", "", 40.0)
var _label := UIStyle.label("", 24, UIStyle.TEXT)
var _hint := UIStyle.label("Tap", 16, UIStyle.TEXT_DIM)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_top = -230
	offset_bottom = -230
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UIStyle.flat(UIStyle.SURFACE, Color.TRANSPARENT, UIStyle.BUTTON_RADIUS, 0)
	box.content_margin_left = 12
	box.content_margin_right = 20
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	add_theme_stylebox_override("panel", box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	row.add_child(_cap)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -4)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(_label)
	words.add_child(_hint)
	row.add_child(words)
	hide()


## Begins a challenge: `taps` quick taps fill it, it empties in 1/`drain`
## seconds, and with a `time_limit` it is lost when the time runs out.
func start(text: String, p_action := "interact", done := Callable(), taps := 10, drain := 0.3, time_limit := 0.0) -> void:
	action = p_action
	_done = done
	_taps = maxi(taps, 1)
	_drain = drain
	_time_limit = time_limit
	_clock = 0.0
	fill = 0.0
	_running = true
	_label.text = text
	_cap.text = KeyHelp.key_name("@" + action)
	_cap.lit = true
	_cap.progress = 0.0
	modulate = Color.WHITE
	show()
	UIStyle.reveal(self)


## Ends it early without a result (the moment passed).
func stop() -> void:
	_running = false
	hide()


func _process(delta: float) -> void:
	if not _running: return
	_clock += delta
	if Input.is_action_just_pressed(action):
		fill += 1.0/_taps
		_cap.kick()
	fill = maxf(fill - _drain*delta, 0.0)
	_cap.progress = fill
	if fill >= 1.0: _finish(true)
	elif _time_limit > 0.0 and _clock >= _time_limit: _finish(false)


func _finish(won: bool) -> void:
	_running = false
	_cap.progress = 1.0 if won else fill
	if not won: _cap.lit = false
	var tween := create_tween()
	tween.tween_interval(0.35)
	tween.tween_property(self, "modulate:a", 0.0, 0.2)
	tween.tween_callback(hide)
	finished.emit(won)
	if _done.is_valid(): _done.call(won)

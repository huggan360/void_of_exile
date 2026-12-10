class_name Transition
extends ResponsiveUILayer
## Every destination uses the same quick fade through an authored loading screen.
const FADE_TIME := 0.18
const REVEAL_TIME := 0.3
var _loading := preload("res://scripts/ui/ink_loading_screen.gd").new()
var _busy := false
## Plain black for small moves (getting in and out of a ship).
var _black := ColorRect.new()
var _black_tween: Tween

func _ready() -> void:
	layer = 90
	var root := make_ui_root()
	root.add_child(_loading)
	_loading.hide()
	_black.color = Color.BLACK
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.modulate.a = 0.0
	_black.hide()
	root.add_child(_black)

## Fades the screen to black over `time` (awaitable).
func fade_to_black(time := 0.25) -> void:
	if is_instance_valid(_black_tween): _black_tween.kill()
	_black.show()
	_black_tween = create_tween()
	_black_tween.tween_property(_black, "modulate:a", 1.0, time*(1.0-_black.modulate.a))
	await _black_tween.finished

## Fades back up from black over `time`.
func fade_from_black(time := 0.45) -> void:
	if not _black.visible: return
	if is_instance_valid(_black_tween): _black_tween.kill()
	_black_tween = create_tween()
	_black_tween.tween_property(_black, "modulate:a", 0.0, time)
	_black_tween.tween_callback(_black.hide)
	await _black_tween.finished

## The loading screen now covers everything: a black fade from before the
## trip (the rocket's departure) must not outlive it into the new world.
func _clear_black() -> void:
	if is_instance_valid(_black_tween): _black_tween.kill()
	_black.modulate.a = 0.0
	_black.hide()

func is_black() -> bool:
	return _black.visible and _black.modulate.a>0.5

func is_loading() -> bool:
	return _loading.visible

func is_animating() -> bool:
	return _busy

func set_progress(value: float) -> void:
	_loading.set_progress(value)

func set_destination_name(place_name: String) -> void:
	_loading.set_destination_name(place_name)

func fade_in(place_name: String) -> void:
	if _busy: return
	_busy = true
	_loading.set_destination(place_name)
	_loading.modulate.a = 0.0
	_loading.show()
	var tween := create_tween()
	tween.tween_property(_loading,"modulate:a",1.0,FADE_TIME)
	await tween.finished
	_clear_black()
	_busy = false

func reveal() -> void:
	if _busy or not _loading.visible: return
	_busy = true
	_loading.set_progress(1.0)
	var tween := create_tween()
	tween.tween_property(_loading, "modulate:a", 0.0, REVEAL_TIME)
	await tween.finished
	_loading.hide()
	_busy = false

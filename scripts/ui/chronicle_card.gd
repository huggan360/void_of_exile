class_name ChronicleCard
extends Control
## A tall story card for the Chronicler's book: art in a chamfered glass card
## (shaders/chronicle_card.gdshader) that lifts, leans toward the mouse and
## sweeps a sheen when hovered, glows lime while selected, greys out locked.
## Labels go in `content`, which lifts and scales with the card.

signal clicked

const PAD := 28.0
const ART_DIR := "res://assets/ui/chronicler/"

var interactive := true
var selected := false
var locked := false
var dimmed := false
## Return false to swallow a click (the timeline was dragged).
var can_click := func() -> bool: return true
var content := Control.new()
var lift_px := 10.0
## Where set_art finds "<key>.jpg" (the travel map's cards use their own folder).
var art_dir := ART_DIR

var _body := Control.new()
var _art := ColorRect.new()
var _mat := ShaderMaterial.new()
var _hover := 0.0
var _hovered := false
var _sel := 0.0
var _lock := 0.0
var _dim := 0.0
var _tilt := Vector2.ZERO
var _tilt_goal := Vector2.ZERO
var _sheen: Tween
var _pressed_here := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_mat.shader = preload("res://shaders/chronicle_card.gdshader")
	_mat.set_shader_parameter("pad", PAD)
	_art.material = _mat
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_art)
	_body.add_child(content)
	add_child(_body)
	resized.connect(_fit)
	mouse_entered.connect(_enter)
	mouse_exited.connect(func() -> void:
		_hovered = false
		_tilt_goal = Vector2.ZERO)


## The art for a pack ("packs/<id>") or tale ("tales/<id>"); falls back to
## `fallback` and then to a nebula in `tint`.
func set_art(key: String, tint := Color(0.32, 0.36, 0.62), fallback := "") -> void:
	var texture := _art_in(art_dir, key)
	if texture == null and fallback != "": texture = _art_in(art_dir, fallback)
	_mat.set_shader_parameter("has_art", texture != null)
	_mat.set_shader_parameter("art", texture)
	if texture: _mat.set_shader_parameter("art_size", texture.get_size())
	_mat.set_shader_parameter("tint", tint)
	_mat.set_shader_parameter("seed", float(hash(key) % 997) / 97.0)


static func art_texture(key: String) -> Texture2D:
	return _art_in(ART_DIR, key)


static func _art_in(dir: String, key: String) -> Texture2D:
	var path := dir + key + ".jpg"
	return load(path) as Texture2D if key != "" and ResourceLoader.exists(path) else null


## Shader dials for banners that are not cards (wider, less shade).
func set_look(chamfer: float, shade_start: float, focus_y := 0.38, shade_strength := 0.94) -> void:
	_mat.set_shader_parameter("chamfer", chamfer)
	_mat.set_shader_parameter("shade_start", shade_start)
	_mat.set_shader_parameter("art_focus_y", focus_y)
	_mat.set_shader_parameter("shade_strength", shade_strength)


func _ready() -> void:
	_fit()


func _fit() -> void:
	_body.size = size
	_body.pivot_offset = size * 0.5
	content.size = size
	_art.position = -Vector2.ONE * PAD
	_art.size = size + Vector2.ONE * PAD * 2.0
	_mat.set_shader_parameter("card_size", size)


func _enter() -> void:
	if not interactive: return
	_hovered = true
	GameAudio.play("ui.hover", Vector3.INF, {cooldown = .05})
	if _sheen: _sheen.kill()
	_sheen = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_sheen.tween_method(func(v: float) -> void: _mat.set_shader_parameter("sheen", v), -0.4, 1.9, 0.75)


func _gui_input(event: InputEvent) -> void:
	if not interactive: return
	if event is InputEventMouseMotion:
		_tilt_goal = (event.position / size - Vector2.ONE * 0.5) * 2.0
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed_here = true
		elif _pressed_here:
			_pressed_here = false
			if Rect2(Vector2.ZERO, size).has_point(event.position) and can_click.call():
				GameAudio.play("ui.click", Vector3.INF, {cooldown = .05})
				clicked.emit()


func _process(delta: float) -> void:
	var k := 1.0 - exp(-delta * 12.0)
	var hover_goal := 1.0 if _hovered and interactive else 0.0
	_hover = lerpf(_hover, hover_goal, k)
	_sel = lerpf(_sel, 1.0 if selected else 0.0, k)
	_lock = lerpf(_lock, 1.0 if locked else 0.0, k)
	_dim = lerpf(_dim, 1.0 if dimmed and not selected else 0.0, k)
	_tilt = _tilt.lerp(_tilt_goal, 1.0 - exp(-delta * 8.0))
	_mat.set_shader_parameter("hover", _hover)
	_mat.set_shader_parameter("selected", _sel)
	_mat.set_shader_parameter("locked", _lock)
	_mat.set_shader_parameter("dim", _dim)
	_mat.set_shader_parameter("tilt", _tilt)
	var grow := 1.0 + 0.03 * _hover + 0.035 * _sel
	_body.scale = Vector2.ONE * grow
	_body.position = Vector2(0, -lift_px * maxf(_hover, _sel))
	content.modulate = Color(1, 1, 1, 1.0 - 0.35 * _dim)

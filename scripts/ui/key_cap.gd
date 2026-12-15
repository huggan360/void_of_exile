class_name KeyCap
extends Control
## A key in the interface's look: a straight lime square (never angled) with
## the key's name on it and a darker lip under it. With a `label` it is a
## button: the key sits in a small dark square on the lime face and the
## label follows ("[X] Sit"); clickable ones answer the mouse as well (pressed).
## How it is pressed shows around it:
##   press  the cap alone
##   hold   a gray square track; held down it fills white along the edge,
##          and flashes lime once the hold completes (HoldPress)
##   tap    quiet square ripples leave the cap: tap it again and again; a
##          TapChallenge fills the track as its meter
## A gray cap (lit = false) is a quiet one: options not picked, minor keys.
signal pressed
const LIP := 2.0
const RING := 4.0  # room around the cap for the track and its ripples

var text := "E":
	set(value):
		text = value
		_fit()
## What the button does, after the key; "" for a bare keycap.
var label := "":
	set(value):
		label = value
		_fit()
## press, hold or tap.
var mode := "press":
	set(value):
		mode = value
		_fit()
## An input action: a hold cap fills while it is held.
var action := ""
## The track's fill, 0 to 1, when someone else drives it (TapChallenge); below 0 reads the hold.
var progress := -1.0
var cap_size := 26.0:
	set(value):
		cap_size = value
		_fit()
var lit := true:
	set(value):
		lit = value
		queue_redraw()
## Clicks press it (a pointing hand over it).
var clickable := false:
	set(value):
		clickable = value
		mouse_filter = Control.MOUSE_FILTER_STOP if value else Control.MOUSE_FILTER_IGNORE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if value else Control.CURSOR_ARROW
var _shown := 0.0
var _flash := 0.0
var _kick := 0.0
var _clock := 0.0
var _hover := false


func _init(p_text := "E", p_mode := "press", p_action := "", p_size := 26.0, p_label := "") -> void:
	text = p_text
	mode = p_mode
	action = p_action
	cap_size = p_size
	label = p_label
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))


func _set_hover(value: bool) -> void:
	_hover = value
	if value and clickable: GameAudio.play("ui.hover", Vector3.INF, {cooldown = .075})
	queue_redraw()


## A cap for a key help entry: "@action" shows the key bound to that action.
static func for_entry(entry: String, p_mode := "press", p_size := 26.0) -> KeyCap:
	return KeyCap.new(KeyHelp.key_name(entry), p_mode, entry.substr(1) if entry.begins_with("@") else "", p_size)


## A little jolt, as when a tap lands.
func kick() -> void:
	_kick = 1.0


func _gui_input(event: InputEvent) -> void:
	if clickable and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		kick()
		accept_event()
		GameAudio.play("ui.click", Vector3.INF, {cooldown = .04})
		pressed.emit()


func _fit() -> void:
	var margin := RING if mode!="press" else 0.0
	custom_minimum_size = Vector2(_face_width(), cap_size+LIP)+Vector2.ONE*margin*2.0
	update_minimum_size()
	queue_redraw()


func _face_width() -> float:
	var font := UIStyle.bold()
	if label=="": return maxf(cap_size, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _key_size()).x+cap_size*0.5)
	return _key_box()+cap_size*(0.75 if text!="" else 0.8)+font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, _label_size()).x


## The small dark square holding the key on a button (none without a key).
func _key_box() -> float:
	if text=="": return 0.0
	var font := UIStyle.bold()
	return maxf(cap_size-8.0, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _key_size()).x+8.0)


func _key_size() -> int:
	if label!="": return roundi(cap_size*0.45)
	return roundi(cap_size*(0.62 if text.length()<=2 else 0.5))


func _label_size() -> int:
	return roundi(cap_size*0.66)


func _process(delta: float) -> void:
	_clock += delta
	var target := progress
	if target<0.0: target = HoldPress.progress(action) if mode=="hold" and action!="" else 0.0
	if target>=1.0 and _shown<1.0: _flash = 1.0
	_shown = target if target>=_shown else move_toward(_shown, target, delta*5.0)
	_flash = move_toward(_flash, 0.0, delta*2.6)
	_kick = move_toward(_kick, 0.0, delta*7.0)
	if mode!="press" or _flash>0.0 or _kick>0.0 or _shown>0.0: queue_redraw()


func _draw() -> void:
	var margin := RING if mode!="press" else 0.0
	var width := size.x-margin*2.0
	var sink := LIP if _shown>0.0 and _shown<1.0 else LIP*_kick
	var face := Rect2(Vector2(margin, margin+sink), Vector2(width, cap_size))
	var fill := UIStyle.ACCENT if lit else Color("5a6461")
	if _hover and clickable: fill = fill.lightened(0.12)
	if mode!="press":
		var track := Rect2(Vector2(margin, margin), Vector2(width, cap_size+LIP)).grow(3.0)
		if mode=="tap":
			for wave in 2:
				var t := fmod(_clock*1.3+wave*0.5, 1.0)
				draw_rect(track.grow(t*6.0), Color(UIStyle.TEXT, (1.0-t)*0.35), false, 1.5)
		draw_rect(track, Color(UIStyle.TEXT_DIM, 0.4), false, 2.0)
		if _shown>0.0:
			draw_polyline(_edge(track, _shown), UIStyle.ACCENT if _shown>=1.0 else UIStyle.TEXT, 2.0)
		if _flash>0.0:
			draw_rect(track.grow((1.0-_flash)*8.0), Color(UIStyle.ACCENT, _flash*0.8), false, 2.0)
	# Lip, then the face pressed down onto it while held.
	_rounded(Rect2(Vector2(margin, margin+LIP), Vector2(width, cap_size)), fill.darkened(0.45))
	_rounded(face, fill.lightened(0.15) if _flash>0.0 else fill)
	var font := UIStyle.bold()
	var ink := UIStyle.BG if lit else UIStyle.TEXT
	if label=="":
		_centered(font, face, text, _key_size(), ink)
		return
	var after := face.position.x+cap_size*0.4
	if text!="":
		var key_face := Rect2(face.position+Vector2(4.0, 4.0), Vector2(_key_box(), cap_size-8.0))
		_rounded(key_face, Color(UIStyle.BG, 0.85))
		_centered(font, key_face, text, _key_size(), fill if lit else UIStyle.TEXT)
		after = key_face.end.x+cap_size*0.3
	var size_label := _label_size()
	var baseline := face.position.y+(cap_size+font.get_ascent(size_label)-font.get_descent(size_label))*0.5
	draw_string(font, Vector2(after, baseline), label, HORIZONTAL_ALIGNMENT_LEFT, -1, size_label, ink)


func _centered(font: Font, rect: Rect2, value: String, font_size: int, color: Color) -> void:
	var baseline := rect.position.y+(rect.size.y+font.get_ascent(font_size)-font.get_descent(font_size))*0.5
	draw_string(font, Vector2(rect.position.x, baseline), value, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, color)


static var _box: StyleBoxFlat

func _rounded(rect: Rect2, color: Color) -> void:
	if _box==null:
		_box = StyleBoxFlat.new()
		_box.set_corner_radius_all(4)
		_box.anti_aliasing = true
	_box.bg_color = color
	draw_style_box(_box, rect)


## The edge of `rect` from its top middle, clockwise, `amount` of the way round.
static func _edge(rect: Rect2, amount: float) -> PackedVector2Array:
	var corners := [rect.position+Vector2(rect.size.x*0.5, 0.0), rect.position+Vector2(rect.size.x, 0.0), rect.end,
		rect.position+Vector2(0.0, rect.size.y), rect.position, rect.position+Vector2(rect.size.x*0.5, 0.0)]
	var total := (rect.size.x+rect.size.y)*2.0
	var left := clampf(amount, 0.0, 1.0)*total
	var points := PackedVector2Array([corners[0]])
	for index in range(1, corners.size()):
		var step: float = (corners[index]-corners[index-1]).length()
		if left>=step:
			points.append(corners[index])
			left -= step
		else:
			points.append(corners[index-1].lerp(corners[index], left/step))
			break
	return points

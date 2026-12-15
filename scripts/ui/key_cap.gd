class_name KeyCap
extends Control
## A key in the interface's look: a straight lime square (never angled) with
## the key's name on it and a darker lip under it. How it is pressed shows
## around it:
##   press  the cap alone
##   hold   a gray square track; held down it fills white along the edge,
##          and flashes lime once the hold completes (HoldPress)
##   tap    quiet square ripples leave the cap: tap it again and again; a
##          TapChallenge fills the track as its meter
## A gray cap (lit = false) is a quiet one, for keys that are not the main action.
const LIP := 2.0
const RING := 5.0  # room around the cap for the track and its ripples

var text := "E":
	set(value):
		text = value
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
var _shown := 0.0
var _flash := 0.0
var _kick := 0.0
var _clock := 0.0


func _init(p_text := "E", p_mode := "press", p_action := "", p_size := 26.0) -> void:
	text = p_text
	mode = p_mode
	action = p_action
	cap_size = p_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


## A cap for a key help entry: "@action" shows the key bound to that action.
static func for_entry(entry: String, p_mode := "press", p_size := 26.0) -> KeyCap:
	return KeyCap.new(KeyHelp.key_name(entry), p_mode, entry.substr(1) if entry.begins_with("@") else "", p_size)


## A little jolt, as when a tap lands.
func kick() -> void:
	_kick = 1.0


func _fit() -> void:
	var font := UIStyle.bold()
	var width := maxf(cap_size, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size()).x+cap_size*0.5)
	var margin := RING if mode!="press" else 0.0
	custom_minimum_size = Vector2(width, cap_size+LIP)+Vector2.ONE*margin*2.0
	update_minimum_size()
	queue_redraw()


func _font_size() -> int:
	return roundi(cap_size*(0.62 if text.length()<=2 else 0.5))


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
	if mode!="press":
		var track := Rect2(Vector2(margin, margin), Vector2(width, cap_size+LIP)).grow(3.0)
		if mode=="tap":
			for wave in 2:
				var t := fmod(_clock*1.3+wave*0.5, 1.0)
				draw_rect(track.grow(t*6.0), Color(UIStyle.TEXT, (1.0-t)*0.35), false, 1.5)
		draw_rect(track, Color(UIStyle.TEXT_DIM, 0.4), false, 2.0)
		if _shown>0.0:
			var done := _shown>=1.0
			draw_polyline(_edge(track, _shown), UIStyle.ACCENT if done else UIStyle.TEXT, 2.0)
		if _flash>0.0:
			draw_rect(track.grow((1.0-_flash)*8.0), Color(UIStyle.ACCENT, _flash*0.8), false, 2.0)
	# Lip, then the face pressed down onto it while held.
	_rounded(Rect2(Vector2(margin, margin+LIP), Vector2(width, cap_size)), fill.darkened(0.45))
	_rounded(face, fill.lightened(0.15) if _flash>0.0 else fill)
	var font := UIStyle.bold()
	var font_size := _font_size()
	var baseline := face.position.y+(cap_size+font.get_ascent(font_size)-font.get_descent(font_size))*0.5
	draw_string(font, Vector2(face.position.x, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, UIStyle.BG if lit else UIStyle.TEXT)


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

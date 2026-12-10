class_name LevelDiamond
extends Control
## Rounded account-level diamond: lime when earned, graphite when locked.

var level := 1:
	set(value):
		level = value
		queue_redraw()
var unlocked := true:
	set(value):
		unlocked=value
		queue_redraw()
var _face := UIStyle.flat(UIStyle.ACCENT,Color.TRANSPARENT,UIStyle.BUTTON_RADIUS,0)


func _init(size_px := 48.0) -> void:
	custom_minimum_size = Vector2(size_px, size_px)
	mouse_filter = Control.MOUSE_FILTER_PASS


func _draw() -> void:
	var c := size * 0.5
	var diameter := minf(size.x,size.y)
	var side := (diameter-2.0)/sqrt(2.0)
	_face.bg_color=UIStyle.ACCENT if unlocked else Color("4a5052")
	draw_set_transform(c,PI*.25)
	draw_style_box(_face,Rect2(Vector2.ONE*(-side*.5),Vector2.ONE*side))
	draw_set_transform(Vector2.ZERO)
	var text := str(level)
	var font := UIStyle.heading_font()
	var fs := int(diameter * (0.42 if text.length() < 3 else 0.34))
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	# Center the numeric readout in the badge.
	var baseline := font.get_ascent(fs)-font.get_height(fs)*.5
	draw_string(font, c + Vector2(-w * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIStyle.BG if unlocked else UIStyle.TEXT_DIM)

class_name UIFrameBox
extends StyleBoxFlat
## Resolution-independent graphite card. Geometry never depends on an atlas.

func _init() -> void:
	bg_color = Color("34393b", 0.68)
	border_color = Color.TRANSPARENT
	set_border_width_all(0)
	set_corner_radius_all(8)
	corner_detail = 8
	anti_aliasing = true

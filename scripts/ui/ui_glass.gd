extends Node2D
## Borderless screen blur under every translucent surface, using its own silhouette.
var _owner: Control

func _ready() -> void:
	_owner=get_parent() as Control
	show_behind_parent=true
	var glass := ShaderMaterial.new()
	glass.shader=preload("res://shaders/ui_glass.gdshader")
	material=glass
	_owner.resized.connect(queue_redraw)

func _process(_delta: float) -> void:
	if is_visible_in_tree(): queue_redraw()

func _draw() -> void:
	if not is_instance_valid(_owner): return
	var style := UIStyle.surface_style(_owner) as StyleBoxFlat
	if style==null or style.bg_color.a>=.995 or style.bg_color.a<=.01: return
	var extent := _owner.size
	var shear := -style.skew.x*extent.y*.5
	var points := PackedVector2Array([Vector2(-shear,0),Vector2(extent.x-shear,0),Vector2(extent.x+shear,extent.y),Vector2(shear,extent.y)])
	var glass := material as ShaderMaterial
	glass.set_shader_parameter("panel_size",extent)
	glass.set_shader_parameter("corner_radius",float(style.corner_radius_top_left))
	glass.set_shader_parameter("colored_fields",bool(_owner.get_meta("ui_field_background",false)))
	draw_polygon(points,PackedColorArray([Color.WHITE]),PackedVector2Array([Vector2.ZERO,Vector2(1,0),Vector2.ONE,Vector2(0,1)]))

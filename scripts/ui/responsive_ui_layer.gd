class_name ResponsiveUILayer
extends CanvasLayer
## Scale only screen UI; the 3D viewport/camera keep native window coordinates.
var _ui_root: Control
## Full screens of small print (GameScreen): never smaller than their
## designed size while the window is wide enough for it (1500 px).
var readable := false
func make_ui_root() -> Control:
	_ui_root = Control.new()
	_ui_root.name = "ResponsiveUI"
	_ui_root.theme = UIStyle.theme()
	_ui_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui_root)
	AppSettings.gui_changed.connect(_resize_ui)
	get_viewport().size_changed.connect(_resize_ui)
	_resize_ui()
	return _ui_root
func _resize_ui() -> void:
	if not is_instance_valid(_ui_root): return
	var factor := AppSettings.ui_factor()
	if readable: factor = maxf(factor, minf(1.0, get_viewport().get_visible_rect().size.x / 1500.0))
	scale = Vector2.ONE*factor
	_ui_root.size = get_viewport().get_visible_rect().size/factor

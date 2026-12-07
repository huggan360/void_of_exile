@tool
extends EditorPlugin
## Sends the 3D view's mouse to the world editor's terrain brush while a brush
## is picked (WorldEditor.brush != "off"): left drag sculpts or paints, the
## right button still turns the camera. Select the WorldEditor node to use it.

var _editor: Node


func _handles(object: Object) -> bool:
	return object is Node and object.has_method(&"brush_press")


func _edit(object: Object) -> void:
	_editor = object as Node


func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if _editor == null or not is_instance_valid(_editor) or str(_editor.get(&"brush")) == "off":
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event is InputEventMouse:
		var at: Vector2 = (event as InputEventMouse).position
		var origin := camera.project_ray_origin(at)
		var direction := camera.project_ray_normal(at)
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if (event as InputEventMouseButton).pressed: _editor.call(&"brush_press", origin, direction)
			else: _editor.call(&"brush_release")
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event is InputEventMouseMotion:
			if (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
				_editor.call(&"brush_drag", origin, direction)
				return EditorPlugin.AFTER_GUI_INPUT_STOP
			_editor.call(&"brush_hover", origin, direction)
	return EditorPlugin.AFTER_GUI_INPUT_PASS

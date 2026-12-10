extends Node
## Animate the whole face and its shear. Text and hit targets keep their size.
var _owner: Button
var _face: StyleBoxFlat
var _normal: StyleBoxFlat
var _hover: StyleBoxFlat
var _pressed: StyleBoxFlat
var _disabled: StyleBoxFlat
var _state := ""
var _radius := float(UIStyle.BUTTON_RADIUS)

func _ready() -> void:
	_owner=get_parent() as Button
	if not _owner or _owner.flat: set_process(false); return
	_owner.set_meta("ui_motion_driver",self)
	for signal_value in [_owner.mouse_entered,_owner.mouse_exited,_owner.focus_entered,_owner.focus_exited,_owner.button_down,_owner.button_up]:
		signal_value.connect(_wake)
	_owner.toggled.connect(func(_value: bool) -> void: _wake())
	_owner.draw.connect(_check_state)
	refresh_styles()

func refresh_styles() -> void:
	if not is_instance_valid(_owner) or not _owner.get_theme_stylebox("normal") is StyleBoxFlat: return
	_normal=_owner.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	_hover=_owner.get_theme_stylebox("hover").duplicate() as StyleBoxFlat
	_pressed=_owner.get_theme_stylebox("pressed").duplicate() as StyleBoxFlat
	_disabled=_owner.get_theme_stylebox("disabled").duplicate() as StyleBoxFlat
	if _hover==null: _hover=_normal
	if _pressed==null: _pressed=_hover
	if _disabled==null: _disabled=_normal
	if _shared_row():
		for style in [_normal,_hover,_pressed,_disabled]:
			style.skew=Vector2(-.18,0)
			style.set_corner_radius_all(UIStyle.BUTTON_RADIUS)
	if _face==null: _face=_normal.duplicate() as StyleBoxFlat
	else:
		for edge in ["left","right","top","bottom"]: _face.set("content_margin_"+edge,_normal.get("content_margin_"+edge))
	for state in ["normal","hover","pressed","hover_pressed","disabled"]:
		_owner.add_theme_stylebox_override(state,_face)
		_owner.add_theme_stylebox_override(state+"_mirrored",_face)
	_wake()

func _wake() -> void: set_process(true)

func _shared_row() -> bool:
	if bool(_owner.get_meta("ui_keep_rectangular",false)): return false
	if _owner.get_meta("ui_button_skin","")=="selector": return false
	var parent := _owner.get_parent()
	if not (parent is HBoxContainer or parent is HFlowContainer): return false
	var buttons := 0
	for child in parent.get_children():
		if child is Button and not child.flat: buttons+=1
	return buttons>1

func _state_key() -> String:
	return str([_owner.disabled,_owner.is_pressed(),_owner.is_hovered(),_owner.has_focus()])

func _check_state() -> void:
	if _owner.flat: return
	if _owner.get_theme_stylebox("normal")!=_face: refresh_styles()
	elif _state_key()!=_state: _wake()

func _process(delta: float) -> void:
	if _face==null or not is_instance_valid(_owner): set_process(false); return
	_state=_state_key()
	var goal: StyleBoxFlat=_disabled if _owner.disabled else _pressed if _owner.is_pressed() else _hover if _owner.is_hovered() or _owner.has_focus() else _normal
	if _owner.has_meta("title_nav") and not _owner.disabled and not _owner.is_pressed(): goal=_normal
	var weight := 1.0-exp(-delta*22.0)
	_face.bg_color=_face.bg_color.lerp(goal.bg_color,weight)
	_face.border_color=_face.border_color.lerp(goal.border_color,weight)
	_face.set_border_width_all(goal.border_width_left)
	_face.skew=_face.skew.lerp(goal.skew,weight)
	_radius=lerpf(_radius,float(goal.corner_radius_top_left),weight)
	_face.set_corner_radius_all(roundi(_radius))
	var active := _face.bg_color.a>.84 and maxf(_face.bg_color.r,_face.bg_color.g)>.5
	var ink := UIStyle.BG if active else UIStyle.TEXT
	for key in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color"]: _owner.add_theme_color_override(key,ink)
	_owner.add_theme_color_override("font_disabled_color",Color(UIStyle.TEXT_DIM,.45))
	if _face.bg_color.is_equal_approx(goal.bg_color) and _face.skew.is_equal_approx(goal.skew) and _face.border_color.is_equal_approx(goal.border_color): set_process(false)

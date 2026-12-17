class_name ProjectRow
extends PanelContainer
## One fellowship project: its title, a live bar (gathering, then the build
## timer) and its state. Optional buttons come from the owner (`actions`).

var key := ""
var project := {}
var actions := HBoxContainer.new()
var _title := UIStyle.label("", 18, UIStyle.TEXT)
var _status := UIStyle.label("", 15, UIStyle.TEXT_DIM)
var _bar := FellowshipUI.Bar.new(8.0)
var _tick := 0.0


func _init(p_key: String, p_project: Dictionary) -> void:
	key = p_key
	project = p_project
	add_theme_stylebox_override("panel", UIStyle.framed(12))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	top.add_child(_title)
	top.add_child(_status)
	column.add_child(top)
	column.add_child(_bar)
	actions.add_theme_constant_override("separation", 6)
	actions.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(actions)
	_title.text = FellowshipUI.project_title(key, project)
	_refresh()


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0: return
	_tick = 0.5
	_refresh()


func _refresh() -> void:
	var s: Array = FellowshipUI.project_status(project)
	_status.text = s[0]
	_status.add_theme_color_override("font_color", s[1])
	_bar.set_value(FellowshipUI.project_progress(project), s[1] if FellowshipClient.project_state(project) != "funding" else UIStyle.ACCENT)
	actions.visible = actions.get_child_count() > 0

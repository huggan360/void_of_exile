class_name FellowshipCelebration
extends Control
## A moment worth marking (a fellowship founded, a house tier reached, a
## construction finished, an infusion): a small card at the top centre of the
## screen with the title and one line under it. It slides in, stays a moment
## and fades on its own. It never covers the middle of an open menu, and a
## newer one replaces the one showing.

const LIFE := 3.6

var title := ""
var subtitle := ""
var color := UIStyle.FELLOWSHIP
var sound := "ui.level_up"
var _card := PanelContainer.new()
var _t := 0.0


static func play(host: Node, p_title: String, p_subtitle := "", p_color := UIStyle.FELLOWSHIP, p_sound := "ui.level_up") -> void:
	if host == null: return
	for old: Node in host.get_tree().get_nodes_in_group("fellowship_celebration"): old.queue_free()
	var c := FellowshipCelebration.new()
	c.title = p_title
	c.subtitle = p_subtitle
	c.color = p_color
	c.sound = p_sound
	GameScreen.mount(host, c, 60)


func _ready() -> void:
	add_to_group("fellowship_celebration")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UIStyle.theme()
	var box := UIStyle.flat(Color(UIStyle.BG_LIGHT, 0.97), Color.TRANSPARENT, 10, 18)
	box.content_margin_left = 30
	box.content_margin_right = 30
	box.border_width_top = 4
	box.border_color = color
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 14
	_card.add_theme_stylebox_override("panel", box)
	_card.set_meta("ui_glass", true)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.offset_top = 22
	add_child(_card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	_card.add_child(column)
	var head := UIStyle.heading(title, 32, color)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(head)
	if subtitle != "":
		var line := UIStyle.label(subtitle, 17, UIStyle.TEXT)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(line)
	modulate.a = 0.0
	if sound != "": GameAudio.play(sound, Vector3.INF, {cooldown = 0.5})


func _process(delta: float) -> void:
	_t += delta
	if _t > LIFE:
		queue_free()
		return
	var into := 1.0 - pow(1.0 - clampf(_t / 0.3, 0.0, 1.0), 3.0)
	modulate.a = into * clampf((LIFE - _t) / 0.5, 0.0, 1.0)
	_card.offset_top = 22.0 - 16.0 * (1.0 - into)
	_card.offset_bottom = _card.offset_top

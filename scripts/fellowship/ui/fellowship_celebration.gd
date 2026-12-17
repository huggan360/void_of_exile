class_name FellowshipCelebration
extends Control
## A moment worth marking (a fellowship founded, a house tier reached, a
## construction finished, an infusion): a big title in the middle of the
## screen with rays of light and rising sparks, then it fades on its own.

var title := ""
var subtitle := ""
var color := UIStyle.ACCENT
var _t := 0.0
var _sparks: Array = []

const LIFE := 3.6


static func play(host: Node, p_title: String, p_subtitle := "", p_color := UIStyle.ACCENT) -> void:
	if host == null: return
	var c := FellowshipCelebration.new()
	c.title = p_title
	c.subtitle = p_subtitle
	c.color = p_color
	var layer := CanvasLayer.new()
	layer.layer = 60
	layer.add_child(c)
	host.add_child(layer)
	c.tree_exited.connect(layer.queue_free)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in 46:
		_sparks.append([rng.randf_range(-1, 1), rng.randf_range(0.2, 1.0), rng.randf_range(0.0, 0.8), rng.randf_range(2.0, 5.0)])
	GameAudio.play("ui.level_up", Vector3.INF, {cooldown = 0.5})


func _process(delta: float) -> void:
	_t += delta
	if _t > LIFE: queue_free()
	queue_redraw()


func _draw() -> void:
	var c := size * Vector2(0.5, 0.38)
	var fade := clampf(_t / 0.25, 0.0, 1.0) * clampf((LIFE - _t) / 0.6, 0.0, 1.0)
	var grow := 1.0 - pow(1.0 - clampf(_t / 0.5, 0.0, 1.0), 3.0)
	# A soft band behind the text.
	draw_rect(Rect2(Vector2(0, c.y - 90), Vector2(size.x, 170)), Color(0.02, 0.04, 0.04, 0.55 * fade))
	# Rays turning slowly.
	for i in 14:
		var a := TAU * i / 14.0 + _t * 0.25
		var dir := Vector2(cos(a), sin(a))
		var pts := PackedVector2Array([c, c + dir.rotated(0.05) * 520.0 * grow, c + dir.rotated(-0.05) * 520.0 * grow])
		draw_colored_polygon(pts, Color(color, 0.07 * fade))
	# Sparks rising.
	for s: Array in _sparks:
		var life := fmod(_t * 0.6 + float(s[2]), 1.0)
		var p := c + Vector2(float(s[0]) * 360.0, 70.0 - life * 260.0 * float(s[1]))
		draw_circle(p, float(s[3]) * (1.0 - life), Color(color, (1.0 - life) * fade))
	var font := UIStyle.heading_font()
	var big := int(64 * (0.85 + 0.15 * grow))
	var w := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	draw_string_outline(font, c + Vector2(-w * 0.5, 10), title, HORIZONTAL_ALIGNMENT_LEFT, -1, big, 10, Color(0.02, 0.04, 0.04, 0.9 * fade))
	draw_string(font, c + Vector2(-w * 0.5, 10), title, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color(color, fade))
	if subtitle != "":
		var small := UIStyle.font()
		var sw := small.get_string_size(subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		draw_string_outline(small, c + Vector2(-sw * 0.5, 54), subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, Color(0.02, 0.04, 0.04, 0.85 * fade))
		draw_string(small, c + Vector2(-sw * 0.5, 54), subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 1, 1, fade))

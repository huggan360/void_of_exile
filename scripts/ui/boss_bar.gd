class_name BossBar
extends Control
## One boss's health bar (BossBars shows one large or two compact side by side):
## a chamfered plate edged in the boss's own colour (BossDef.burst_color), its
## name over it, a gradient health fill with a shimmer running across it, a pale
## trail of the damage just taken, ticks every tenth, diamond markers where its
## phases change, health in numbers and a percentage, and a chamfered frame with
## a live little 3D render of the boss. Protected (guards, immune): blue and
## striped, and the bar says why. Sealed: its shell's health in stone grey.
## Its intro fills the bar. Objectives (guards, conduits...) are pips under it.

const BAR_SIZE := Vector2(600, 26)
const COMPACT_SIZE := Vector2(300, 18)
const PORTRAIT := 96
const COMPACT_PORTRAIT := 62
const TRAIL_SPEED := 0.35  # share of the bar per second the damage trail catches up
const HP_COLOR := Color(0.86, 0.15, 0.24)
const HP_DEEP := Color(0.42, 0.04, 0.1)
const SHIELD_COLOR := Color(0.45, 0.7, 1.0)
const SHELL_COLOR := Color(0.62, 0.6, 0.58)
const PLATE := Color(0.05, 0.045, 0.08, 0.92)

var boss: Boss
var compact := false
var _name := Label.new()
var _numbers := Label.new()
var _status := Label.new()
var _shown := 1.0
var _trail := 1.0
var _flash := 0.0  # a white pulse on the bar when the boss takes a big hit
var _last_hp := -1
var _viewport := SubViewport.new()
var _portrait_model: CreatureModel
var _portrait_pivot := Node3D.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.add_theme_font_override("font", UIStyle.bold())
	_name.add_theme_constant_override("outline_size", 6)
	_name.add_theme_color_override("font_outline_color", UIStyle.OUTLINE)
	add_child(_name)
	_numbers.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_numbers.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_numbers.add_theme_constant_override("outline_size", 5)
	_numbers.add_theme_color_override("font_outline_color", UIStyle.OUTLINE)
	add_child(_numbers)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.add_theme_constant_override("outline_size", 4)
	_status.add_theme_color_override("font_outline_color", UIStyle.OUTLINE)
	add_child(_status)
	_build_portrait()
	set_compact(false)
	hide()


func bar_size() -> Vector2:
	return COMPACT_SIZE if compact else BAR_SIZE


func portrait_size() -> int:
	return COMPACT_PORTRAIT if compact else PORTRAIT


func width() -> float:
	return bar_size().x + portrait_size() + 16.0


func set_compact(on: bool) -> void:
	compact = on
	var bar := bar_size()
	custom_minimum_size = Vector2(width(), portrait_size() + 4)
	size = custom_minimum_size
	UIStyle.text(_name, UIStyle.SIZE_NORMAL if compact else UIStyle.SIZE_LARGE, Color(0.95, 0.92, 0.86))
	UIStyle.text(_numbers, 13 if compact else UIStyle.SIZE_SMALL)
	UIStyle.text(_status, 13 if compact else UIStyle.SIZE_SMALL, SHIELD_COLOR)
	_name.position = Vector2(4, 0)
	_numbers.size = bar
	_status.size = Vector2(bar.x, 20)
	_viewport.size = Vector2i.ONE * (portrait_size() - 10) * 2


## Shows a boss's bar (null hides it).
func track(p_boss: Boss) -> void:
	if p_boss == null or not is_instance_valid(p_boss):
		boss = null
		hide()
		return
	if p_boss == boss and visible:
		return
	boss = p_boss
	show()
	_name.text = boss.def.enemy_name
	_shown = 0.0
	_trail = 0.0
	_last_hp = -1
	_set_portrait_model(boss.def.model)


func _process(delta: float) -> void:
	if boss == null or not is_instance_valid(boss):
		track(null)
		return
	var target := float(boss.hp) / maxf(1.0, boss.max_hp) * boss.intro_progress()
	if boss.is_sealed():
		target = float(boss.shell_hp) / maxf(1.0, boss.shell_max)
	if _last_hp >= 0 and _last_hp - boss.hp > boss.max_hp * 0.01: _flash = 1.0
	_last_hp = boss.hp
	_flash = maxf(0.0, _flash - delta * 4.0)
	_shown = move_toward(_shown, target, delta * 3.0) if target > _shown else target
	_trail = maxf(_shown, _trail - delta * TRAIL_SPEED) if _trail > _shown else _shown
	if boss.is_sealed():
		_numbers.text = "SEALED  %s / %s" % [_grouped(boss.shell_hp), _grouped(boss.shell_max)]
		_status.text = "Break the shell"
	elif boss.state == Enemy.State.INTRO:
		_numbers.text = "AWAKENING..."
		_status.text = ""
	else:
		var pct := roundi(100.0 * boss.hp / maxf(1.0, boss.max_hp))
		_numbers.text = ("%d%%" % pct) if compact else "%s / %s   %d%%" % [_grouped(boss.hp), _grouped(boss.max_hp), pct]
		_status.text = boss.bar_status()
	_numbers.position = _bar_origin()
	_status.position = _bar_origin() + Vector2(0, bar_size().y + 6)
	_portrait_pivot.rotation.y += delta * 0.4
	queue_redraw()


func _bar_origin() -> Vector2:
	return Vector2(10, 26 if compact else 36)


## A rectangle with its corners cut at 45 degrees.
static func _chamfer(r: Rect2, cut: float) -> PackedVector2Array:
	return PackedVector2Array([r.position + Vector2(cut, 0), Vector2(r.end.x - cut, r.position.y), Vector2(r.end.x, r.position.y + cut),
		Vector2(r.end.x, r.end.y - cut), Vector2(r.end.x - cut, r.end.y), Vector2(r.position.x + cut, r.end.y),
		Vector2(r.position.x, r.end.y - cut), Vector2(r.position.x, r.position.y + cut)])


func _draw() -> void:
	if boss == null:
		return
	var o := _bar_origin()
	var bar_dims := bar_size()
	var bar := Rect2(o, bar_dims)
	var accent: Color = boss.boss_def.burst_color
	accent = accent.lerp(Color(1.0, 0.85, 0.55), 0.25)
	var cut := bar_dims.y * 0.45
	# The plate: an outline, the accent rim, a dark trough.
	draw_colored_polygon(_chamfer(bar.grow(7), cut + 5), UIStyle.OUTLINE)
	draw_colored_polygon(_chamfer(bar.grow(5), cut + 4), accent.darkened(0.45))
	draw_polyline(_closed(_chamfer(bar.grow(5), cut + 4)), accent.lightened(0.15), 1.5, true)
	draw_colored_polygon(_chamfer(bar.grow(2), cut + 1), UIStyle.OUTLINE)
	draw_colored_polygon(_chamfer(bar, cut), PLATE)
	# Damage trail, then health: a gradient from bright top to deep bottom.
	var guarded := boss.shielded or boss.immune
	var base := SHELL_COLOR if boss.is_sealed() else SHIELD_COLOR if guarded else HP_COLOR
	var deep := base.darkened(0.6) if base != HP_COLOR else HP_DEEP
	if _trail > _shown + 0.001:
		_fill(o, bar_dims, cut, _shown, _trail, Color(1.0, 0.92, 0.8, 0.9), Color(1.0, 0.75, 0.6, 0.7))
	var top := base.lightened(0.35 + _flash * 0.4)
	_fill(o, bar_dims, cut, 0.0, _shown, top, deep.lerp(Color.WHITE, _flash * 0.3))
	# A soft shimmer running along the health.
	var t := fmod(Time.get_ticks_msec() / 1000.0, 3.2) / 3.2
	var sx := lerpf(-0.15, 1.15, t)
	if sx < _shown and not boss.is_sealed():
		var a := maxf(0.0, sx - 0.05)
		var b := minf(_shown, sx + 0.05)
		if b > a: _fill(o, bar_dims, cut, a, b, Color(1, 1, 1, 0.28), Color(1, 1, 1, 0.05))
	if guarded:
		var tt := Time.get_ticks_msec() / 60.0
		var w := bar_dims.x * _shown
		for i in range(-4, int(bar_dims.x / 16.0) + 4):
			var x := o.x + i * 16 + fmod(tt, 16.0)
			var pts := PackedVector2Array([Vector2(x, o.y + bar_dims.y), Vector2(x + 6, o.y + bar_dims.y),
					Vector2(x + 6 + bar_dims.y * 0.5, o.y), Vector2(x + bar_dims.y * 0.5, o.y)])
			for k in pts.size(): pts[k].x = clampf(pts[k].x, o.x + cut * 0.5, o.x + w)
			if pts[1].x - pts[0].x > 0.5 and pts[2].x - pts[3].x > 0.5:
				draw_colored_polygon(pts, Color(1, 1, 1, 0.16))
	# Ticks every tenth, faint.
	for k in range(1, 10):
		var x := o.x + bar_dims.x * k / 10.0
		draw_line(Vector2(x, o.y + bar_dims.y * 0.62), Vector2(x, o.y + bar_dims.y), Color(0, 0, 0, 0.35), 1.0)
	# Diamond markers where the phases change.
	for p: Dictionary in boss.boss_def.phases:
		var until: float = p.get("until", 0.0)
		if until <= 0.0: continue
		var x := o.x + bar_dims.x * until
		var passed := _shown < until
		var d := 5.0 if compact else 7.0
		var c := Vector2(x, o.y - 2)
		var diamond := PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)])
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d - 2), c + Vector2(d + 2, 0), c + Vector2(0, d + 2), c + Vector2(-d - 2, 0)]), UIStyle.OUTLINE)
		draw_colored_polygon(diamond, accent.darkened(0.5) if passed else accent.lightened(0.2))
		draw_line(Vector2(x, o.y + 2), Vector2(x, o.y + bar_dims.y), Color(0, 0, 0, 0.55), 2.0)
	# Objective pips under the bar.
	var pips: Array = boss.bar_pips() if not boss.is_sealed() else []
	for i in pips.size():
		var r := Rect2(o + Vector2(i * 20, bar_dims.y + 8), Vector2(14, 14))
		draw_colored_polygon(_chamfer(r.grow(2), 5), UIStyle.OUTLINE)
		var pc: Color = pips[i].color
		draw_colored_polygon(_chamfer(r, 4), pc if pips[i].alive else pc.darkened(0.75))
	# The portrait in its chamfered frame, joined to the bar's end.
	var ps := float(portrait_size())
	var frame := Rect2(Vector2(o.x + bar_dims.x + 12, 0), Vector2(ps, ps))
	draw_rect(Rect2(Vector2(o.x + bar_dims.x + 4, o.y + bar_dims.y * 0.3), Vector2(10, bar_dims.y * 0.4)), accent.darkened(0.45))
	draw_colored_polygon(_chamfer(frame.grow(3), 14), UIStyle.OUTLINE)
	draw_colored_polygon(_chamfer(frame, 12), accent.darkened(0.45))
	draw_polyline(_closed(_chamfer(frame, 12)), accent.lightened(0.15), 1.5, true)
	var inner := frame.grow(-5)
	draw_colored_polygon(_chamfer(inner, 9), Color(0.05, 0.05, 0.1))
	draw_texture_rect(_viewport.get_texture(), inner.grow(-2), false)


func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var out := points.duplicate()
	out.append(points[0])
	return out


## The bar's chamfered shape between shares a and b of its length, with a
## vertical gradient (top colour to bottom colour).
func _fill(o: Vector2, dims: Vector2, cut: float, a: float, b: float, top: Color, bottom: Color) -> void:
	var x0 := o.x + dims.x * a
	var x1 := o.x + dims.x * b
	if x1 - x0 < 0.5: return
	var y0 := o.y
	var y1 := o.y + dims.y
	var ym := o.y + dims.y * 0.5
	# The left and right ends follow the chamfer where they reach it.
	var left_in := maxf(0.0, cut - (x0 - o.x))
	var right_in := maxf(0.0, cut - (o.x + dims.x - x1))
	if x0 + left_in >= x1 - right_in - 0.5:
		# Too short for both chamfers: a plain sliver.
		draw_rect(Rect2(x0 + left_in * 0.5, y0 + 2, maxf(0.5, x1 - x0 - (left_in + right_in) * 0.5), dims.y - 4), top.lerp(bottom, 0.4))
		return
	var pts := PackedVector2Array([
		Vector2(x0 + left_in, y0), Vector2(x1 - right_in, y0), Vector2(x1, ym), Vector2(x1 - right_in, y1),
		Vector2(x0 + left_in, y1), Vector2(x0, ym)])
	var mid := top.lerp(bottom, 0.45)
	draw_polygon(pts, PackedColorArray([top, top, mid, bottom, bottom, mid]))


## A small world of its own with the boss model, a light and a camera.
func _build_portrait() -> void:
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.65, 0.8)
	env.environment.glow_enabled = true
	_viewport.add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 35, 0)
	_viewport.add_child(light)
	_viewport.add_child(_portrait_pivot)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.9, 3.2)
	cam.fov = 40
	_viewport.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(0, 0.1, 0))


func _set_portrait_model(creature: String) -> void:
	if _portrait_model:
		_portrait_model.queue_free()
	_portrait_model = CreatureModel.new(creature)
	_portrait_pivot.add_child(_portrait_model)
	var bounds := AABB()
	var first := true
	for mi: MeshInstance3D in _portrait_model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var box := _portrait_model.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	var fit := 2.4 / maxf(0.01, maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z)))
	_portrait_model.scale = Vector3.ONE * fit
	_portrait_model.position = -bounds.get_center() * fit
	_portrait_model.rotation.y = 0.6


static func _grouped(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out

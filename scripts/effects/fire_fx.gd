@tool
class_name FireFX
extends Node3D
## The game's fire, everywhere: campfires and braziers (VoxelFire), burning
## trees and characters, fireballs and their explosions, and coloured magic
## fire (ghost green, frost, void, holy, venom). Built from the fire shader
## family (shaders/fire*.gdshader):
##   flame sheets  - teardrop tongues of domain-warped rising noise that turn
##                   to the camera (shaders/fire.gdshader)
##   fire puffs    - billowing particles that cool from white to red
##   embers        - sparks drifting up on turbulent air
##   smoke, heat haze, glowing coals and a flickering light
## Nothing here hurts anyone; a headless server builds none of it.

## [edge, fire, core] colours per palette.
const PALETTES := {
	"fire": [Color(0.85, 0.1, 0.02), Color(1.0, 0.42, 0.06), Color(1.0, 0.85, 0.42)],
	"ghost": [Color(0.05, 0.45, 0.2), Color(0.2, 1.0, 0.5), Color(0.75, 1.0, 0.85)],
	"frost": [Color(0.1, 0.25, 0.85), Color(0.3, 0.7, 1.0), Color(0.8, 0.95, 1.0)],
	"void": [Color(0.3, 0.02, 0.5), Color(0.62, 0.15, 1.0), Color(0.95, 0.75, 1.0)],
	"holy": [Color(0.85, 0.5, 0.05), Color(1.0, 0.82, 0.3), Color(1.0, 0.98, 0.85)],
	"venom": [Color(0.2, 0.45, 0.02), Color(0.55, 1.0, 0.1), Color(0.9, 1.0, 0.6)],
	"blood": [Color(0.4, 0.0, 0.02), Color(0.95, 0.08, 0.1), Color(1.0, 0.6, 0.5)],
}
const SHEET := preload("res://shaders/fire.gdshader")
const BALL := preload("res://shaders/fire_ball.gdshader")
const PUFF := preload("res://shaders/fire_puff.gdshader")
const SMOKE := preload("res://shaders/smoke_puff.gdshader")
const HAZE := preload("res://shaders/heat_haze.gdshader")
const COALS := preload("res://shaders/fire_coals.gdshader")
const SPARK := preload("res://shaders/hazard_spark.gdshader")
const SHOCKWAVE := preload("res://shaders/hazard_shockwave.gdshader")
const LIGHTS_MAX := 6

static var _flash_lights := 0

var palette := "fire"
var size := 1.0
var light: OmniLight3D
var _light_energy := 0.0
var _time := randf() * 10.0
var _sheets: Array[ShaderMaterial] = []
var _tail: MeshInstance3D
var _tail_mat: ShaderMaterial
var _last := Vector3.INF
var _speed_seen := 0.0


static func shows() -> bool:
	# In the Godot editor (the world editor, tools/world_editor) there is no Net: always draw.
	return Engine.is_editor_hint() or (not Net.is_server() and DisplayServer.get_name() != "headless")


static func colors(name: String) -> Array:
	return PALETTES.get(name, PALETTES.fire)


## A standing fire `size` across (1 = a campfire). opts: palette, smoke (true),
## haze (true), coals (true), light (true), embers (true), height (1).
static func flame(p_size := 1.0, opts := {}) -> FireFX:
	var fx := FireFX.new()
	fx.size = p_size
	fx.palette = str(opts.get("palette", "fire"))
	if not shows(): return fx
	var height := float(opts.get("height", 1.0))
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	# A tall main tongue and smaller ones round it, at different depths for body.
	var sheets := [[Vector3.ZERO, 1.0, 1.0], [Vector3(-0.22, 0, 0.12), 0.75, 0.7], [Vector3(0.24, 0, -0.1), 0.7, 0.8],
		[Vector3(0.05, 0, 0.2), 0.55, 0.55]]
	for s: Array in sheets:
		var w: float = 1.15 * p_size * float(s[1])
		var h: float = 1.9 * p_size * float(s[2]) * height
		fx._sheet(s[0] * p_size, Vector2(w, h), rng.randf() * 100.0, 0.9 + rng.randf() * 0.35)
	var puffs := fx._puffs(int(10 * p_size) + 6, 0.8, p_size)
	puffs.emitting = true
	if opts.get("embers", true): fx._embers(int(14 * p_size) + 4, p_size).emitting = true
	if opts.get("smoke", true) and p_size >= 0.8: fx._smoke(p_size).emitting = true
	if opts.get("coals", true): fx._coals(p_size)
	if opts.get("haze", true) and p_size >= 0.9: fx._haze(p_size)
	if opts.get("light", true): fx._make_light(5.0 * p_size, 2.2 * p_size, Vector3.UP * 0.7 * p_size)
	return fx


## A ball of fire for a projectile: a churning core, a softer corona, a comet
## tail of flame streaming back along its flight, a trail of embers and a light.
## Add it to the projectile; it reads its own speed.
static func fireball(radius := 0.35, p_palette := "fire") -> FireFX:
	var fx := FireFX.new()
	fx.size = radius
	fx.palette = p_palette
	if not shows(): return fx
	fx._ball(radius, 1.0)
	fx._ball(radius * 1.55, 0.45)
	var quad := QuadMesh.new()
	quad.size = Vector2(radius * 2.6, radius * 7.0)
	quad.center_offset = Vector3(0, radius * 3.2, 0)  # the base sits on the ball
	fx._tail_mat = fx._sheet_material(randf() * 100.0, 1.6)
	fx._tail_mat.set_shader_parameter("width", 0.75)
	fx._tail = MeshInstance3D.new()
	fx._tail.mesh = quad
	fx._tail.material_override = fx._tail_mat
	fx._tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(fx._tail)
	var trail := fx._embers(int(24 + radius * 30.0), radius * 1.2)
	trail.local_coords = false
	(trail.process_material as ParticleProcessMaterial).initial_velocity_max = 1.2
	(trail.process_material as ParticleProcessMaterial).gravity = Vector3(0, 0.6, 0)
	trail.emitting = true
	var smoke := fx._puffs(int(16 + radius * 20.0), 0.45, radius * 1.4)
	smoke.local_coords = false
	smoke.emitting = true
	fx._make_light(4.0 + radius * 6.0, 2.4, Vector3.ZERO)
	return fx


## Fire bursts at `pos`: a swelling fireball that burns away, billowing fire,
## a shockwave, sparks, smoke and a flash of light.
static func explode(parent: Node, pos: Vector3, radius := 1.5, p_palette := "fire") -> void:
	if not shows() or not is_instance_valid(parent) or not parent.is_inside_tree(): return
	var fx := FireFX.new()
	fx.palette = p_palette
	fx.size = radius
	parent.add_child(fx)
	fx.global_position = pos
	SpaceWarp.shockwave(parent, pos, radius * 1.6, 0.45, false, 0.4)  # the blast bends the air
	var ball := fx._ball(radius * 0.5, 1.6)
	var tween := fx.create_tween().set_parallel()
	tween.tween_property(ball, "scale", Vector3.ONE * 2.6, 0.55).from(Vector3.ONE * 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	var mat: ShaderMaterial = ball.material_override
	tween.tween_method(func(v: float) -> void: mat.set_shader_parameter("burst", v), 0.0, 1.0, 0.7).set_ease(Tween.EASE_IN)
	var billow := fx._puffs(int(18 + radius * 10.0), 0.9, radius)
	billow.one_shot = true
	billow.explosiveness = 0.9
	var pm := billow.process_material as ParticleProcessMaterial
	pm.emission_sphere_radius = radius * 0.4
	pm.spread = 180.0
	pm.initial_velocity_min = radius * 1.5
	pm.initial_velocity_max = radius * 3.5
	pm.damping_min = radius * 2.0
	pm.damping_max = radius * 4.0
	billow.emitting = true
	var sparks := fx._embers(int(30 + radius * 12.0), radius)
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	var spm := sparks.process_material as ParticleProcessMaterial
	spm.spread = 70.0
	spm.initial_velocity_min = 4.0 + radius * 2.0
	spm.initial_velocity_max = 9.0 + radius * 3.0
	spm.gravity = Vector3(0, -9.0, 0)
	sparks.emitting = true
	var smoke := fx._smoke(radius * 1.3)
	smoke.one_shot = true
	smoke.explosiveness = 0.6
	smoke.emitting = true
	var ring_mat := ShaderMaterial.new()
	ring_mat.shader = SHOCKWAVE
	ring_mat.set_shader_parameter("tint", colors(p_palette)[1])
	ring_mat.set_shader_parameter("thickness", 0.06)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 3.0
	var ring := MeshInstance3D.new()
	ring.mesh = plane
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.06 - pos.y + _ground_y(parent, pos)
	fx.add_child(ring)
	tween.tween_method(func(v: float) -> void: ring_mat.set_shader_parameter("wave", v), 0.3, 0.85, 0.45).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(v: float) -> void: ring_mat.set_shader_parameter("intensity", v), 1.3, 0.0, 0.45)
	fx._flash(radius * 4.0 + 3.0, 0.35, 6.0)
	fx.get_tree().create_timer(2.6).timeout.connect(fx.queue_free)


static func _ground_y(parent: Node, pos: Vector3) -> float:
	var node := parent
	while node != null and not node is GameWorld: node = node.get_parent()
	return (node as GameWorld).ground_height(pos.x, pos.z) if node is GameWorld else pos.y


func _process(delta: float) -> void:
	_time += delta
	if is_instance_valid(light) and _light_energy > 0.0:
		var flicker := 0.15 * sin(_time * 11.0) + 0.1 * sin(_time * 17.3 + 1.1) + 0.08 * sin(_time * 29.0)
		light.light_energy = _light_energy * (1.0 + flicker)
	if _tail_mat:
		# The comet tail streams back along the flight, longer the faster it goes.
		var here := global_position
		if _last.is_finite() and delta > 0.0:
			var move := here - _last
			var speed := move.length() / delta
			_speed_seen = lerpf(_speed_seen, speed, minf(1.0, delta * 10.0))
			if move.length() > 0.0001: _tail_mat.set_shader_parameter("axis", -move.normalized())
		_last = here
		var stretch := clampf(0.4 + _speed_seen * 0.06, 0.4, 1.4)
		_tail.scale = Vector3(1.0, stretch, 1.0)
		_tail.visible = _speed_seen > 0.5


func _sheet_material(sheet_seed: float, speed: float) -> ShaderMaterial:
	var c := colors(palette)
	var m := ShaderMaterial.new()
	m.shader = SHEET
	m.set_shader_parameter("edge_color", c[0])
	m.set_shader_parameter("fire_color", c[1])
	m.set_shader_parameter("core_color", c[2])
	m.set_shader_parameter("seed", sheet_seed)
	m.set_shader_parameter("speed", speed)
	_sheets.append(m)
	return m


func _sheet(at: Vector3, dims: Vector2, sheet_seed: float, speed: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = dims
	quad.center_offset = Vector3(0, dims.y * 0.5 - dims.y * 0.06, 0)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = _sheet_material(sheet_seed, speed)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.sorting_offset = 0.2
	add_child(mi)
	return mi


func _ball(radius: float, strength: float) -> MeshInstance3D:
	var c := colors(palette)
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	var m := ShaderMaterial.new()
	m.shader = BALL
	m.set_shader_parameter("edge_color", c[0])
	m.set_shader_parameter("fire_color", c[1])
	m.set_shader_parameter("core_color", c[2])
	m.set_shader_parameter("intensity", strength)
	m.set_shader_parameter("seed", randf() * 50.0)
	var mi := MeshInstance3D.new()
	mi.mesh = sphere
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _ramp(stops: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, stops[0])
	g.set_color(1, stops[-1])
	for k in range(1, stops.size() - 1):
		g.add_point(float(k) / (stops.size() - 1), stops[k])
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex


func _particles(amount: int, life: float, quad_size: float, material: ShaderMaterial) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(1, amount)
	p.lifetime = life
	p.local_coords = true
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-3, -1, -3) * maxf(size, 1.0), Vector3(6, 7, 6) * maxf(size, 1.0))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * quad_size
	quad.material = material
	p.draw_pass_1 = quad
	add_child(p)
	return p


func _puffs(amount: int, life: float, s: float) -> GPUParticles3D:
	var c := colors(palette)
	var m := ShaderMaterial.new()
	m.shader = PUFF
	m.set_shader_parameter("edge_color", c[0])
	m.set_shader_parameter("fire_color", c[1])
	m.set_shader_parameter("core_color", c[2])
	var p := _particles(amount, life, 0.7 * s, m)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.22 * s
	pm.direction = Vector3.UP
	pm.spread = 18.0
	pm.initial_velocity_min = 0.9 * s
	pm.initial_velocity_max = 1.8 * s
	pm.gravity = Vector3(0, 1.2 * s, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 0.7))
	shrink.add_point(Vector2(0.3, 1.0))
	shrink.add_point(Vector2(1, 0.15))
	var shrink_tex := CurveTexture.new()
	shrink_tex.curve = shrink
	pm.scale_curve = shrink_tex
	pm.color_ramp = _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	p.process_material = pm
	return p


func _embers(amount: int, s: float) -> GPUParticles3D:
	var m := ShaderMaterial.new()
	m.shader = SPARK
	m.set_shader_parameter("tint", colors(palette)[1])
	m.set_shader_parameter("hot", 3.0)
	var p := _particles(amount, 1.6, 0.09, m)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.3 * s
	pm.direction = Vector3.UP
	pm.spread = 25.0
	pm.initial_velocity_min = 1.0 * s
	pm.initial_velocity_max = 2.6 * s
	pm.gravity = Vector3(0, 0.5, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.5
	pm.turbulence_noise_scale = 2.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.15
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	pm.color_ramp = _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	p.process_material = pm
	return p


func _smoke(s: float) -> GPUParticles3D:
	var m := ShaderMaterial.new()
	m.shader = SMOKE
	m.set_shader_parameter("density", 0.45)
	var p := _particles(int(6 + s * 4.0), 3.0, 1.1 * s, m)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.25 * s
	pm.direction = Vector3.UP
	pm.spread = 15.0
	pm.initial_velocity_min = 0.7 * s
	pm.initial_velocity_max = 1.2 * s
	pm.gravity = Vector3(0.15, 0.3, 0)
	pm.scale_min = 0.8
	pm.scale_max = 1.4
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 1.6))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	pm.color_ramp = _ramp([Color(1, 1, 1, 0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	p.process_material = pm
	p.position.y = 1.4 * s
	p.sorting_offset = -1.0
	return p


func _coals(s: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = COALS
	m.set_shader_parameter("fire_color", colors(palette)[1])
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 2.4 * s
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.04
	add_child(mi)


func _haze(s: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = HAZE
	var quad := QuadMesh.new()
	quad.size = Vector2(1.4, 2.6) * s
	quad.center_offset = Vector3(0, 1.3 * s + 0.8 * s, 0)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 40.0
	add_child(mi)


func _make_light(reach: float, energy: float, at: Vector3) -> void:
	light = OmniLight3D.new()
	light.light_color = colors(palette)[1].lightened(0.15)
	light.omni_range = reach
	light.light_energy = energy
	light.light_volumetric_fog_energy = 1.5
	light.position = at
	light.distance_fade_enabled = true
	light.distance_fade_begin = 50.0
	light.distance_fade_length = 15.0
	_light_energy = energy
	add_child(light)


func _flash(reach: float, seconds: float, energy: float) -> void:
	if _flash_lights >= LIGHTS_MAX: return
	_flash_lights += 1
	var l := OmniLight3D.new()
	l.light_color = colors(palette)[1].lightened(0.2)
	l.omni_range = reach
	l.light_energy = energy
	l.position.y = 1.0
	add_child(l)
	var tween := create_tween()
	tween.tween_property(l, "light_energy", 0.0, seconds).set_ease(Tween.EASE_OUT)
	tween.finished.connect(func() -> void:
		_flash_lights -= 1
		l.queue_free())


## Fires stop drawing far away (no flame should render from across the world).
const DRAW := 160.0


func _ready() -> void:
	for g in find_children("*", "GeometryInstance3D", true, false):
		var geo := g as GeometryInstance3D
		if geo.visibility_range_end == 0.0: geo.visibility_range_end = DRAW


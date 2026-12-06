class_name MagicEffects
extends RefCounted
## Reusable, self-cleaning magic visuals. Positions are in world space.

const BEAM := preload("res://shaders/magic_beam.gdshader")
const SIGIL := preload("res://shaders/magic_sigil.gdshader")

static func beam(parent: Node3D, from: Vector3, to: Vector3, color: Color, duration := 1.0, radius := 0.24) -> void:
	if from.distance_to(to) < 0.01: return
	var node := MagicBeam.new()
	parent.add_child(node)
	node.configure(color, radius * 2.5)
	node.set_endpoints(from, to)
	var tw := node.create_tween()
	tw.tween_method(node.set_intensity, 0.0, 1.0, 0.12)
	tw.tween_interval(maxf(0.0, duration - 0.3))
	tw.tween_method(node.set_intensity, 1.0, 0.0, 0.18)
	tw.tween_callback(node.queue_free)

static func sigil(parent: Node3D, at: Vector3, color: Color, duration := 2.0, radius := 2.0, style := 0.0) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	var mat := ShaderMaterial.new()
	mat.shader = SIGIL
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("style", style)
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	node.global_position = at + Vector3.UP * 0.07
	var tw := node.create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("phase", v), 0.0, 1.0, duration)
	tw.tween_callback(node.queue_free)

static func rising(parent: Node3D, at: Vector3, color: Color, duration := 2.0, radius := 1.0) -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	process.emission_ring_axis = Vector3.UP
	process.emission_ring_radius = radius
	process.emission_ring_inner_radius = radius * 0.3
	process.emission_ring_height = 0.05
	process.direction = Vector3.UP
	process.spread = 12.0
	process.initial_velocity_min = 0.8
	process.initial_velocity_max = 2.0
	process.gravity = Vector3(0, 0.25, 0)
	process.color = color
	process.scale_min = 0.05
	process.scale_max = 0.15
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/spell_mote.gdshader")
	quad.material = material
	var particles := GPUParticles3D.new()
	particles.process_material = process
	particles.draw_pass_1 = quad
	particles.amount = 65
	particles.lifetime = 1.0
	particles.local_coords = false
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(particles)
	particles.global_position = at + Vector3.UP * 0.1
	var tw := particles.create_tween()
	tw.tween_interval(duration)
	tw.tween_callback(func() -> void: particles.emitting = false)
	tw.tween_interval(1.1)
	tw.tween_callback(particles.queue_free)

static var _petal_mesh: ArrayMesh

static func petals(parent: Node3D, at: Vector3, color: Color) -> void:
	if not _petal_mesh:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 12:
			for tip: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
				surface.set_color(Color(float(i)/12.0, 0, 0, 1))
				surface.set_uv(tip)
				surface.add_vertex(Vector3(tip.x, tip.y, 0))
		_petal_mesh = surface.commit()
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://shaders/healing_petals.gdshader")
	skin.set_shader_parameter("tint", color)
	var flower := MeshInstance3D.new()
	flower.mesh = _petal_mesh
	flower.material_override = skin
	flower.custom_aabb = AABB(Vector3(-1.5, 0, -1.5), Vector3(3, 3, 3))
	flower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(flower)
	flower.global_position = at
	var animation := flower.create_tween()
	animation.tween_method(func(t: float) -> void: skin.set_shader_parameter("phase", t), 0.0, 1.0, 2.0)
	animation.tween_callback(flower.queue_free)

## Healing magic: a rune circle turns on the ground, a glassy lotus of light
## blooms open round the healed, two spirals of light climb round them, motes
## rise, the light swells, and the heal floats up as a number.
## Healing magic as everyone sees it: the full bloom on the caster, a ring on
## the ground as wide as its reach (GameServer.HEAL_RADIUS), and a burst of
## light on every ally it reached, so you can see who it healed.
static func heal_area(parent: Node3D, at: Vector3, color: Color) -> void:
	if Net.is_server() or not is_instance_valid(parent) or not parent.is_inside_tree(): return
	heal(parent, at, color)
	sigil(parent, at, color, 1.4, GameServer.HEAL_RADIUS, 1.0)
	for node in parent.get_tree().get_nodes_in_group("local_player") + parent.get_tree().get_nodes_in_group("remote_players"):
		var ally := node as Node3D
		if ally == null or not ally.is_inside_tree(): continue
		var d := Vector2(ally.global_position.x - at.x, ally.global_position.z - at.z).length()
		if d < 0.8 or d > GameServer.HEAL_RADIUS: continue
		sigil(parent, ally.global_position, color, 1.2, 1.1, 1.0)
		rising(parent, ally.global_position, color, 1.4, 1.0)


static func heal(parent: Node3D, at: Vector3, color := Color(0.35, 1.0, 0.62), amount := 50) -> void:
	if Net.is_server() or not is_instance_valid(parent) or not parent.is_inside_tree(): return
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = at
	var gold := Color(1.0, 0.9, 0.55)
	# The rune circle on the ground.
	var circle_mat := ShaderMaterial.new()
	circle_mat.shader = preload("res://shaders/hazard_sigil.gdshader")
	circle_mat.set_shader_parameter("tint", color)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 3.6
	var circle := MeshInstance3D.new()
	circle.mesh = plane
	circle.material_override = circle_mat
	circle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	circle.position.y = 0.06
	root.add_child(circle)
	# The lotus and the climbing spirals.
	var lotus_mat := ShaderMaterial.new()
	lotus_mat.shader = preload("res://shaders/heal_lotus.gdshader")
	lotus_mat.set_shader_parameter("tint", color)
	lotus_mat.set_shader_parameter("heart", gold)
	var lotus := MeshInstance3D.new()
	lotus.mesh = _lotus_mesh()
	lotus.material_override = lotus_mat
	lotus.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lotus.custom_aabb = AABB(Vector3(-2, -0.2, -2), Vector3(4, 3, 4))
	root.add_child(lotus)
	var helix_mat := ShaderMaterial.new()
	helix_mat.shader = preload("res://shaders/heal_helix.gdshader")
	helix_mat.set_shader_parameter("tint", color.lerp(gold, 0.3))
	var helix := MeshInstance3D.new()
	helix.mesh = _ribbon_mesh()
	helix.material_override = helix_mat
	helix.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	helix.custom_aabb = AABB(Vector3(-1.5, -0.2, -1.5), Vector3(3, 3.5, 3))
	root.add_child(helix)
	rising(root, at, color.lerp(gold, 0.4), 1.2, 0.9)
	var light := OmniLight3D.new()
	light.light_color = color.lerp(Color.WHITE, 0.3)
	light.omni_range = 5.0
	light.position.y = 1.0
	root.add_child(light)
	var tween := root.create_tween().set_parallel()
	tween.tween_method(func(v: float) -> void: lotus_mat.set_shader_parameter("phase", v), 0.0, 1.0, 1.9)
	tween.tween_method(func(v: float) -> void: helix_mat.set_shader_parameter("phase", v), 0.0, 1.0, 1.3).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(v: float) -> void: circle_mat.set_shader_parameter("intensity", v), 1.4, 0.0, 1.9).set_ease(Tween.EASE_IN)
	tween.tween_property(light, "light_energy", 0.0, 1.6).from(3.0)
	if amount > 0:
		FloatingText.spawn(parent, at + Vector3.UP * 2.3, "+%d" % amount, Color(0.55, 1.0, 0.6), true)
	root.get_tree().create_timer(2.4).timeout.connect(root.queue_free)


static var _lotus: ArrayMesh
static var _ribbon: ArrayMesh


## Two rings of eight petals, each a strip the lotus shader bends into shape.
static func _lotus_mesh() -> ArrayMesh:
	if _lotus: return _lotus
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in 2:
		for k in 8:
			var c := Color(float(k) / 8.0, float(ring), 0.0, 1.0)
			for j in 8:
				var v0 := float(j) / 8.0
				var v1 := float(j + 1) / 8.0
				for uv: Vector2 in [Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v0), Vector2(1, v1), Vector2(0, v1)]:
					st.set_color(c)
					st.set_uv(uv)
					st.add_vertex(Vector3.ZERO)
	_lotus = st.commit()
	return _lotus


## Two long strips the helix shader winds round the healed.
static func _ribbon_mesh() -> ArrayMesh:
	if _ribbon: return _ribbon
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for strand in 2:
		var c := Color(float(strand), 0, 0, 1)
		for j in 64:
			var v0 := float(j) / 64.0
			var v1 := float(j + 1) / 64.0
			for uv: Vector2 in [Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v0), Vector2(1, v1), Vector2(0, v1)]:
				st.set_color(c)
				st.set_uv(uv)
				st.add_vertex(Vector3.ZERO)
	_ribbon = st.commit()
	return _ribbon


static func summon(parent: Node3D, at: Vector3, color := Color(0.62, 0.35, 1.0)) -> void:
	sigil(parent, at, color, 2.4, 2.0, 1.0)
	rising(parent, at, color, 1.8, 1.3)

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

static func heal(parent: Node3D, at: Vector3, color := Color(0.35, 1.0, 0.62)) -> void:
	sigil(parent, at, color, 2.0, 1.8, 0.0)
	petals(parent, at, color)

static func summon(parent: Node3D, at: Vector3, color := Color(0.62, 0.35, 1.0)) -> void:
	sigil(parent, at, color, 2.4, 2.0, 1.0)
	rising(parent, at, color, 1.8, 1.3)

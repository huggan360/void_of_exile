class_name TownMagic
extends Node3D
## The magic that makes a town feel lived-in and cosy (clients only): a
## glowing orb of its biome's colour floating over the town centre with a
## soft light (Binbun Electric FX plasma ball), little wisps of light drifting
## slowly round the streets, and fireflies dancing over the whole town.
## Colours by biome: warm gold in the woods, icy blue in Fosen, amber in the
## desert, eerie green in the Deep Dark (its haunted hamlets).

const SPARK := preload("res://shaders/hazard_spark.gdshader")
const DRAW := 110.0
const WISPS := 7

var village: VillageFeature
var ground: Callable  # (x, z) -> height
var _orb: Node3D
var _wisps: Array[Node3D] = []
var _seeds: Array[Vector3] = []
var _time := randf() * 50.0
var _tint := Color(1.0, 0.82, 0.45)


static func colour_for(v: VillageFeature) -> Color:
	if v.haunted: return Color(0.35, 1.0, 0.55)
	match v.biome_id:
		Biomes.FOSEN: return Color(0.55, 0.85, 1.0)
		Biomes.DESERT, Biomes.DEEP_DESERT: return Color(1.0, 0.7, 0.3)
		Biomes.DEEP_DARK: return Color(0.35, 1.0, 0.55)
		Biomes.BLUELAY: return Color(0.4, 0.7, 1.0)
		Biomes.DOOM: return Color(1.0, 0.45, 0.2)
		Biomes.JUNGLE: return Color(0.6, 1.0, 0.4)
	return Color(1.0, 0.82, 0.45)


func _ready() -> void:
	if Net.is_server() or DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_tint = colour_for(village)
	var centre := Vector3(village.center.x + 0.5, 0, village.center.y + 0.5)
	centre.y = ground.call(centre.x, centre.z) if ground.is_valid() else 0.0
	global_position = centre
	# The orb over the centre.
	_orb = BinbunFX.make("ElectricFX/effects/ball/vfx_ball_plasma_0%d.tscn" % (1 + (abs(village.village_seed) % 2)))
	if _orb:
		BinbunFX.tint(_orb, _tint.lerp(Color.WHITE, 0.4), _tint, _tint.darkened(0.5))
		_orb.scale = Vector3.ONE * 0.9
		_orb.position.y = 5.0
		add_child(_orb)
		_orb.set("emitting", true)
		_fade(_orb)
		# A soft bright heart, so it reads as an orb of light.
		var core := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 1.9
		var m := ShaderMaterial.new()
		m.shader = SPARK
		m.set_shader_parameter("tint", _tint.lerp(Color.WHITE, 0.35))
		m.set_shader_parameter("hot", 2.2)
		core.mesh = quad
		core.material_override = m
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core.visibility_range_end = DRAW
		_orb.add_child(core)
	var light := OmniLight3D.new()
	light.light_color = _tint
	light.light_energy = 2.2
	light.omni_range = 14.0
	light.position.y = 5.0
	light.distance_fade_enabled = true
	light.distance_fade_begin = DRAW - 30.0
	light.distance_fade_length = 20.0
	add_child(light)
	# Wisps drifting round the streets.
	var rng := RandomNumberGenerator.new()
	rng.seed = village.village_seed
	for k in WISPS:
		var wisp := _wisp(rng)
		add_child(wisp)
		_wisps.append(wisp)
		_seeds.append(Vector3(rng.randf() * TAU, rng.randf_range(0.25, 0.85), rng.randf_range(0.15, 0.35)))
	add_child(_fireflies())


func _wisp(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * rng.randf_range(0.28, 0.42)
	var m := ShaderMaterial.new()
	m.shader = SPARK
	m.set_shader_parameter("tint", _tint)
	m.set_shader_parameter("hot", 3.0)
	var glow := MeshInstance3D.new()
	glow.mesh = quad
	glow.material_override = m
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visibility_range_end = DRAW
	root.add_child(glow)
	var trail := GearFX._motes(_tint.lerp(Color.WHITE, 0.3), 10, 1.2, Vector3(0, 0.25, 0), 0.08, 0.05)
	trail.position = Vector3.ZERO
	trail.visibility_range_end = DRAW
	root.add_child(trail)
	return root


func _fireflies() -> GPUParticles3D:
	var radius := village.radius * 0.9
	var p := GearFX._motes(Color(1.0, 0.92, 0.5).lerp(_tint, 0.3), int(clampf(radius * 1.6, 30.0, 90.0)), 5.0, Vector3.ZERO, radius, 0.06)
	var pm := p.process_material as ParticleProcessMaterial
	pm.emission_ring_height = 2.5
	pm.emission_ring_inner_radius = 2.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.3
	pm.turbulence_noise_strength = 2.0
	pm.turbulence_influence_min = 0.1
	pm.turbulence_influence_max = 0.25
	p.position.y = 1.6
	p.visibility_aabb = AABB(Vector3(-radius - 4, -2, -radius - 4), Vector3((radius + 4) * 2, 8, (radius + 4) * 2))
	p.visibility_range_end = DRAW
	return p


func _fade(node: Node) -> void:
	for g in node.find_children("*", "GeometryInstance3D", true, false): (g as GeometryInstance3D).visibility_range_end = DRAW


func _process(delta: float) -> void:
	_time += delta
	if _orb: _orb.position.y = 5.0 + sin(_time * 0.8) * 0.35
	var reach := village.radius * 0.75
	for k in _wisps.size():
		var s := _seeds[k]
		var a := s.x + _time * s.z
		var r := reach * (0.45 + 0.4 * sin(_time * 0.11 + s.x)) * s.y + 3.0
		var at := Vector3(cos(a) * r, 0, sin(a * 1.13) * r)
		var g := global_position.y
		if ground.is_valid(): g = ground.call(global_position.x + at.x, global_position.z + at.z)
		at.y = g - global_position.y + 1.4 + sin(_time * 1.7 + s.x * 3.0) * 0.35
		_wisps[k].position = at

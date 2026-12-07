class_name MotherTree
extends Node3D
## The Mother Tree on the summit of the Mother Mount (surface.json
## "mother_tree", with WorldPlan's moves), its temple (MotherTemple) and the
## root arches its road passes under.
##   voxels   the tree in 1 m voxels like the world's other trees, baked by
##            tools/surface/make_mother_tree.py into realm/surface/mother_tree/
##            (silver-lilac bark, a violet and pink crown, glowing flowers and a
##            few knots of amber sap); a 2 m copy from FAR metres; the arches
##            in 0.5 m voxels
##   magic    ghostly golden light (shaders/spirit_stream.gdshader) seeping out
##            of the ground at every root tip, running in along the roots and
##            spiralling up the trunk into the crown; a glowing mist at its foot,
##            golden motes rising, petals drifting down, a warm and a violet light
## LOD: the full voxels within FAR, the coarse copy beyond; motes, petals and
## lights within NEAR. Collides with capsules (tree.json), not its mesh.

const DIR := "res://realm/surface/mother_tree/"
const NEAR := 420.0
const FAR := 380.0
const FARTHER := 1400.0
const CANOPY_Y := 92.0
const STREAM := preload("res://shaders/spirit_stream.gdshader")

## The IslandWorld (or the world editor's stand-in): ground_height(x, z).
var world
var info := {}
var _rng := RandomNumberGenerator.new()
var _data := {}


static func build_from(p_world: Object, p_info: Dictionary) -> MotherTree:
	var tree := MotherTree.new()
	tree.world = p_world
	tree.info = p_info
	tree.name = "MotherTree"
	return tree


func _ready() -> void:
	_rng.seed = 90817
	var at: Array = info.at
	position = Vector3(float(at[0]), float(info.y), float(at[1]))
	if FileAccess.file_exists(DIR + "tree.json"):
		_data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "tree.json"))
	if _data.is_empty():
		push_warning("Mother Tree voxels missing: run tools/surface/make_mother_tree.py")
		return
	_collision()
	if FireFX.shows():
		var frames: Dictionary = _data.frames
		_voxels("tree.vox", frames.tree, 0.0, FAR, false)
		var crown := _voxels("tree_crown.vox", frames.tree, 0.0, FAR, false)
		if crown != null:
			# The blossom lights itself a little, so the crown glows lilac at night.
			var lit := VoxModel.material().duplicate() as ShaderMaterial
			lit.set_shader_parameter("glow_strength", 0.32)
			crown.material_override = lit
		_voxels("tree_glow.vox", frames.tree, 0.0, FAR, true)
		_far_voxels("tree_far", frames.tree_far, FAR, FARTHER)
		if frames.has("tree_far4"):
			_far_voxels("tree_far4", frames.tree_far4, FARTHER, 0.0)
		var arches: Array = frames.get("arches", [])
		for i in arches.size():
			var a: Dictionary = arches[i]
			var anchor := Vector3(float(a.at[0]), float(a.at[1]), float(a.at[2])) - position
			_voxels("arch_%d.vox" % i, a, 0.0, 260.0, false, anchor)
			_voxels("arch_%d_glow.vox" % i, a, 0.0, 260.0, true, anchor)
		_spirit_light()
		_life()
	if info.has("temple"):
		var temple := MotherTemple.new()
		temple.info = info.temple
		temple.tree_at = position
		add_child(temple)


func _far_voxels(model: String, frame: Dictionary, begin: float, end: float) -> void:
	_voxels(model + ".vox", frame, begin, end, false)
	if FileAccess.file_exists(DIR + model + "_crown.vox"):
		var crown := _voxels(model + "_crown.vox", frame, begin, end, false)
		if crown != null:
			var lit := VoxModel.material().duplicate() as ShaderMaterial
			lit.set_shader_parameter("glow_strength", 0.32)
			crown.material_override = lit
		_voxels(model + "_glow.vox", frame, begin, end, true)


## One baked voxel model at its frame (lo: metres of voxel 0,0,0 from the anchor).
func _voxels(file: String, frame: Dictionary, begin: float, end: float, glow: bool, anchor := Vector3.ZERO) -> MeshInstance3D:
	var mesh := VoxModel.load_mesh(DIR + file)
	if mesh == null: return null
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = VoxModel.glow_material() if glow else VoxModel.material()
	var v := float(frame.voxel)
	var lo: Array = frame.lo
	mi.scale = Vector3.ONE * v
	mi.position = anchor + Vector3(float(lo[0]), float(lo[1]), float(lo[2])) - Vector3.ONE * v
	mi.visibility_range_begin = begin
	mi.visibility_range_end = end
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if glow else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)
	return mi


func _collision() -> void:
	var body := StaticBody3D.new()
	for c: Array in _data.get("capsules", []):
		var a := Vector3(float(c[0]), float(c[1]), float(c[2])) - position
		var b := Vector3(float(c[3]), float(c[4]), float(c[5])) - position
		var r := float(c[6])
		var shape := CapsuleShape3D.new()
		shape.radius = r
		shape.height = a.distance_to(b) + r * 2.0
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = (a + b) * 0.5
		var up := (b - a).normalized()
		if up.length() > 0.5:
			var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
			col.basis = Basis(side, up, side.cross(up))
		body.add_child(col)
	add_child(body)


# --- The magic ----------------------------------------------------------------------------

## Golden spirit light: from each root tip along the root's crest to the trunk,
## then winding up round the trunk and out into the crown; each a pair of
## crossed strips so it has body from every side.
func _spirit_light() -> void:
	var trunk: Array = _data.get("trunk", [])
	var roots: Array = _data.get("roots", [])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(0, roots.size(), 2):  # every other root: a few streams, not a tangle
		var crest: Array = roots[k]
		var path: Array[Vector3] = []
		for p: Array in crest:
			path.append(Vector3(float(p[0]), float(p[1]) + 0.6, float(p[2])))
		var start := path[path.size() - 1]
		var a0 := atan2(start.z, start.x)
		var turn := _rng.randf_range(0.45, 0.75) * (1.0 if (k / 2) % 2 == 0 else -1.0)
		for i in 28:
			var t := (i + 1) / 28.0
			var y := lerpf(start.y, 74.0, t)
			var r := _trunk_radius(trunk, y) + 2.2 + sin(t * 9.0 + k) * 0.6
			var a := a0 + turn * TAU * t
			path.append(Vector3(cos(a) * r, y, sin(a) * r))
		var out := Vector3(cos(a0 + turn * TAU), 0, sin(a0 + turn * TAU))
		for i in 8:
			var t := (i + 1) / 8.0
			path.append(path[path.size() - 1].lerp(out * (8.0 + 34.0 * t) + Vector3(0, 74.0 + 16.0 * t, 0), 0.35))
		_ribbon(st, _smooth(path), lerpf(2.6, 4.0, _rng.randf()), float(k))
	var mi := MeshInstance3D.new()
	mi.name = "SpiritLight"
	mi.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = STREAM
	mat.set_shader_parameter("length_m", 190.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 1600.0
	add_child(mi)
	# A low golden mist pooled round the foot: wide flat rings of the same light.
	var mist_st := SurfaceTool.new()
	mist_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 5:
		var ring: Array[Vector3] = []
		var radius := 14.0 + k * 6.0
		for i in 49:
			var a := i * TAU / 48.0
			var p := Vector3(cos(a) * radius, 0, sin(a) * radius)
			var ground: float = world.ground_height(position.x + p.x, position.z + p.z)
			ring.append(p + Vector3(0, ground - position.y + 0.8 + k * 0.3, 0))
		_ribbon(mist_st, ring, 5.0 + k, 40.0 + k, true)
	var mist := MeshInstance3D.new()
	mist.name = "SpiritMist"
	mist.mesh = mist_st.commit()
	var mm := ShaderMaterial.new()
	mm.shader = STREAM
	mm.set_shader_parameter("length_m", 2000.0)
	mm.set_shader_parameter("strength", 0.55)
	mm.set_shader_parameter("speed", 1.2)
	mist.material_override = mm
	mist.visibility_range_end = NEAR
	add_child(mist)


func _trunk_radius(trunk: Array, y: float) -> float:
	for i in range(1, trunk.size()):
		if float(trunk[i][1]) >= y:
			var a: Array = trunk[i - 1]
			var b: Array = trunk[i]
			return lerpf(float(a[3]), float(b[3]), inverse_lerp(float(a[1]), float(b[1]), y))
	return float(trunk[trunk.size() - 1][3]) if not trunk.is_empty() else 10.0


func _smooth(path: Array[Vector3]) -> Array[Vector3]:
	var out: Array[Vector3] = [path[0]]
	for i in range(1, path.size() - 1):
		out.append(path[i - 1] * 0.25 + path[i] * 0.5 + path[i + 1] * 0.25)
	out.append(path[path.size() - 1])
	return out


## Two strips crossing along `path` (or one lying flat, for the mist); UV.y is
## metres along, UV2.x tells the shader which ribbon it is.
func _ribbon(st: SurfaceTool, path: Array[Vector3], width: float, seed: float, flat := false) -> void:
	var along := 0.0
	var rows: Array = []
	for i in path.size():
		var t := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if i > 0: along += path[i].distance_to(path[i - 1])
		var side := t.cross(Vector3.UP).normalized()
		if side.length() < 0.5: side = Vector3.RIGHT
		var up := side.cross(t).normalized()
		rows.append([path[i], side, up, along])
	for strip in (1 if flat else 2):
		for i in rows.size() - 1:
			var a: Array = rows[i]
			var b: Array = rows[i + 1]
			var da: Vector3 = (a[1] if strip == 0 else a[2]) * width * 0.5
			var db: Vector3 = (b[1] if strip == 0 else b[2]) * width * 0.5
			var quad := [[a[0] - da, Vector2(0, a[3])], [a[0] + da, Vector2(1, a[3])], [b[0] + db, Vector2(1, b[3])], [b[0] - db, Vector2(0, b[3])]]
			for idx in [0, 1, 2, 0, 2, 3]:
				var v: Array = quad[idx]
				st.set_uv(v[1])
				st.set_uv2(Vector2(seed, 0))
				st.add_vertex(v[0])


func _life() -> void:
	var spark := GradientTexture2D.new()
	spark.fill = GradientTexture2D.FILL_RADIAL
	spark.fill_from = Vector2(0.5, 0.5)
	spark.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	spark.gradient = g
	# Golden motes drawn up out of the ground round the trunk.
	var motes := _particles(int(240 * SpellFX.quality()), 13.0, spark, Color(1.0, 0.8, 0.35), 0.35, true)
	var pm := motes.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 26.0
	pm.emission_ring_inner_radius = 12.0
	pm.emission_ring_height = 1.0
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = 2.5
	pm.initial_velocity_max = 5.0
	pm.radial_accel_min = -0.9
	pm.radial_accel_max = -0.4
	pm.orbit_velocity_min = 0.01
	pm.orbit_velocity_max = 0.03
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.8
	motes.position = Vector3(0, 1.0, 0)
	# Petals drifting down over the summit.
	var petals := _particles(int(420 * SpellFX.quality()), 32.0, spark, Color(0.9, 0.62, 1.0), 0.32, false)
	var pp := petals.process_material as ParticleProcessMaterial
	pp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pp.emission_box_extents = Vector3(80, 6, 80)
	pp.gravity = Vector3(0, -0.55, 0)
	pp.initial_velocity_min = 0.2
	pp.initial_velocity_max = 0.8
	pp.direction = Vector3(1, 0, 0.4)
	pp.spread = 60.0
	pp.angular_velocity_min = -90.0
	pp.angular_velocity_max = 90.0
	pp.turbulence_enabled = true
	pp.turbulence_noise_strength = 1.4
	pp.turbulence_noise_scale = 6.0
	petals.position = Vector3(0, CANOPY_Y - 12.0, 0)
	for spec in [[Vector3(0, 8, 0), Color(1.0, 0.78, 0.4), 52.0, 2.0], [Vector3(0, CANOPY_Y - 18.0, 0), Color(0.7, 0.45, 1.0), 110.0, 1.4]]:
		var light := OmniLight3D.new()
		light.position = spec[0]
		light.light_color = spec[1]
		light.omni_range = spec[2]
		light.light_energy = spec[3]
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = NEAR * 0.7
		light.distance_fade_length = NEAR * 0.3
		add_child(light)


func _particles(amount: int, life: float, tex: Texture2D, color: Color, size: float, glow: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(amount, 8)
	p.lifetime = life
	p.preprocess = life
	p.visibility_aabb = AABB(Vector3(-100, -20, -100), Vector3(200, 140, 200))
	p.visibility_range_end = NEAR
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.color = color
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color(1, 1, 1, 1))
	fade.add_point(0.8, Color(1, 1, 1, 1))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	p.process_material = pm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if glow else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	if glow:
		m.albedo_color = Color(2.2, 2.0, 1.6)
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = m
	p.draw_pass_1 = quad
	add_child(p)
	return p

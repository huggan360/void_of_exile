class_name WorldProps
extends RefCounted
## The built world's furniture in real materials (WorldMaterials): lantern
## posts, fire poles, road posts and walls, archways with banners, orb
## pedestals. Each builder returns a Node3D standing on its origin (y = 0 on
## the ground, +Z its front). Visuals only on clients; `collide` adds a
## StaticBody for what you could walk into. Far detail drops out by
## visibility range (DETAIL), lights fade at LIGHT_FADE.

const DETAIL := 140.0
const LIGHT_FADE := 70.0
## Stone foundations reach this far below a prop's origin, so on a slope its
## low side never shows a gap (props stand at the lowest ground under them).
const FOOTING := 1.2


## The lowest ground under a footprint of `radius` round x, z (stand props there).
static func ground_under(world: Object, x: float, z: float, radius: float) -> float:
	var low: float = world.ground_height(x, z)
	for o in [Vector2(radius, 0), Vector2(-radius, 0), Vector2(0, radius), Vector2(0, -radius)]:
		low = minf(low, world.ground_height(x + o.x, z + o.y))
	return low


## A lamppost (props/world/lamppost*.vox, tools/surface/make_world_props.py):
## a carved stone plinth, an iron post with bronze rings, a scrolled bracket
## and a hanging lantern with glowing panes over +Z (the road). warm:
## candle-gold, else cool magic light; double: an arm and lantern each way.
## lit: false where the place already has its own light there.
static func lantern_post(height := 4.2, warm := true, collide := true, lit := true, double := false) -> Node3D:
	var root := Node3D.new()
	root.name = "Lamppost"
	root.scale = Vector3.ONE * (height / 5.5625)
	if collide: _body(root, [[Vector3(0, 0.3, 0), Vector3(0.75, 0.6, 0.75)], [Vector3(0, 2.6, 0), Vector3(0.3, 4.4, 0.3)]])
	if not FireFX.shows(): return root
	var model := "lamppost_double" if double else "lamppost" if warm else "lamppost_cool"
	_voxel_model(root, model, Vector3.ZERO, DETAIL, lit, Color(1.0, 0.74, 0.4) if warm else Color(0.62, 0.6, 1.0))
	return root


## A hanging lantern alone (its top ring at the origin's +1.1 m; hang it from a hook).
static func lantern(warm := true, lit := true) -> Node3D:
	var root := Node3D.new()
	if FireFX.shows():
		_voxel_model(root, "lantern", Vector3(0, -1.35, 0), DETAIL, lit, Color(1.0, 0.74, 0.4) if warm else Color(0.62, 0.6, 1.0))
	return root


static var _frames := {}


## Detailed voxel furniture for the suspended galleries, with simple collision.
static func cavern_prop(model: String) -> Node3D:
	var root := Node3D.new()
	root.name = model.to_pascal_case()
	if _frames.is_empty():
		_frames = JSON.parse_string(FileAccess.get_file_as_string("res://props/world/world_props.json"))
	var frame: Dictionary = _frames.get(model, {})
	if frame.has("collision_size"):
		var c: Array = frame.collision_center
		var s: Array = frame.collision_size
		_body(root, [[Vector3(c[0], c[1], c[2]), Vector3(s[0], s[1], s[2])]])
	if FireFX.shows(): _voxel_model(root, model, Vector3.ZERO, DETAIL, false, Color.WHITE)
	return root


## Places a voxel prop (base and glow meshes) and its lights under `root`.
static func _voxel_model(root: Node3D, model: String, offset: Vector3, draw: float, lit: bool, light_color: Color) -> void:
	if _frames.is_empty():
		_frames = JSON.parse_string(FileAccess.get_file_as_string("res://props/world/world_props.json"))
	var frame: Dictionary = _frames.get(model, {})
	if frame.is_empty(): return
	var lo: Array = frame.lo
	var v := float(frame.voxel)
	for glow in [false, true]:
		if glow and not frame.get("has_glow", true): continue
		var mesh := VoxModel.load_mesh("res://props/world/%s%s.vox" % [model, "_glow" if glow else ""])
		if mesh == null: continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = VoxModel.glow_material() if glow else VoxModel.material()
		mi.scale = Vector3.ONE * v
		# VoxModel pads the source with one empty voxel on every side.
		mi.position = offset + Vector3(float(lo[0]), float(lo[1]), float(lo[2])) - Vector3.ONE * v
		mi.visibility_range_end = draw
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if glow else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(mi)
	if not lit: return
	for at: Array in frame.get("lights", []):
		var light := OmniLight3D.new()
		light.light_color = light_color
		light.omni_range = 9.0
		light.light_energy = 1.4
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = LIGHT_FADE
		light.distance_fade_length = 20.0
		light.position = offset + Vector3(float(at[0]), float(at[1]), float(at[2]))
		root.add_child(light)


## The fire pole, reworked: an engraved stone column with a bronze collar and
## an iron bowl holding the fire (FireFX in `palette`).
static func fire_pole(palette := "fire", height := 2.8, collide := true, light := true) -> Node3D:
	var root := Node3D.new()
	root.name = "FirePole"
	if collide: _body(root, [[Vector3(0, height * 0.5, 0), Vector3(0.7, height, 0.7)]])
	if not FireFX.shows(): return root
	WorldMaterials.box(root, "stone_wall", Vector3(0, (0.6 - FOOTING) * 0.5, 0), Vector3(0.9, 0.6 + FOOTING, 0.9))
	WorldMaterials.box(root, "engraved", Vector3(0, 0.6 + (height - 1.0) * 0.5, 0), Vector3(0.52, height - 1.0, 0.52))
	WorldMaterials.cylinder(root, "bronze", Vector3(0, height - 0.32, 0), 0.36, 0.14, 0.36, 12)
	WorldMaterials.cylinder(root, "iron_grid", Vector3(0, height - 0.08, 0), 0.62, 0.34, 0.3, 12)
	WorldMaterials.cylinder(root, "bronze", Vector3(0, height + 0.1, 0), 0.66, 0.05, 0.66, 12)
	for c in root.get_children():
		if c is GeometryInstance3D: (c as GeometryInstance3D).visibility_range_end = DETAIL
	var flame := FireFX.flame(0.75, {smoke = false, haze = false, coals = true, embers = true, palette = palette, light = light})
	flame.position.y = height + 0.05
	root.add_child(flame)
	if is_instance_valid(flame.light):
		flame.light.omni_range = 10.0
		flame.light.light_energy = 1.9
		flame.light.shadow_enabled = false
	return root


## A squat stone post with a cap (lines the roads, holds the walls' ends).
static func stone_post(height := 1.1) -> Node3D:
	var root := Node3D.new()
	_body(root, [[Vector3(0, height * 0.5, 0), Vector3(0.7, height, 0.7)]])
	if not FireFX.shows(): return root
	WorldMaterials.box(root, "stone_wall", Vector3(0, (height - FOOTING) * 0.5, 0), Vector3(0.66, height + FOOTING, 0.66))
	WorldMaterials.box(root, "engraved", Vector3(0, height + 0.08, 0), Vector3(0.8, 0.16, 0.8))
	for c in root.get_children():
		if c is GeometryInstance3D: (c as GeometryInstance3D).visibility_range_end = DETAIL
	return root


## A low stone wall from a to b (ground-relative heights given by the caller).
static func wall(parent: Node3D, a: Vector3, b: Vector3, height := 0.9, thick := 0.55) -> void:
	var mid := (a + b) * 0.5
	var flat := Vector3(b.x - a.x, 0, b.z - a.z)
	var length := flat.length()
	if length < 0.2: return
	var yaw := atan2(flat.x, flat.z)
	var rise := atan2(b.y - a.y, length)
	var body := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(thick, height, length + 0.1)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	body.position = mid + Vector3(0, height * 0.5, 0)
	body.rotation = Vector3(-rise, yaw, 0)
	parent.add_child(body)
	if not FireFX.shows(): return
	# The wall runs down into the ground (a footing), so it never floats over a dip.
	var m := WorldMaterials.box(body, "stone_wall", Vector3(0, -FOOTING * 0.5, 0), Vector3(thick, height + FOOTING, length + 0.1))
	m.visibility_range_end = DETAIL * 1.4
	var cap := WorldMaterials.box(body, "engraved", Vector3(0, height * 0.5 + 0.06, 0), Vector3(thick + 0.14, 0.12, length + 0.1))
	cap.visibility_range_end = DETAIL


## A stone archway over a road `span` metres wide with purple banners on both
## piers (the concept's gates); +Z is the way through.
static func archway(span := 9.0, height := 7.5, cloth := Color(0.36, 0.16, 0.6)) -> Node3D:
	var root := Node3D.new()
	root.name = "Archway"
	var px := span * 0.5 + 0.8
	_body(root, [[Vector3(-px, height * 0.5, 0), Vector3(1.6, height, 1.8)], [Vector3(px, height * 0.5, 0), Vector3(1.6, height, 1.8)]])
	if not FireFX.shows(): return root
	for side in [-1.0, 1.0]:
		WorldMaterials.box(root, "stone_wall", Vector3(side * px, (height - 2.0) * 0.5, 0), Vector3(1.6, height + 2.0, 1.8))
		WorldMaterials.box(root, "engraved", Vector3(side * px, height + 0.15, 0), Vector3(1.9, 0.3, 2.1))
		WorldMaterials.box(root, "engraved", Vector3(side * px, (0.5 - 2.0) * 0.5, 0), Vector3(1.9, 2.5, 2.1))
		var banner := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(1.2, 3.6)
		quad.center_offset = Vector3(0, -1.8, 0)
		banner.mesh = quad
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/banner_cloth.gdshader")
		mat.set_shader_parameter("cloth", cloth)
		banner.material_override = mat
		banner.position = Vector3(side * px, height - 0.6, 0.95)
		root.add_child(banner)
		var lamp := lantern(true)
		lamp.position = Vector3(side * px, height - 1.2, 1.35)
		root.add_child(lamp)
		WorldMaterials.box(root, "iron_grid", Vector3(side * px, height - 0.12, 1.1), Vector3(0.08, 0.08, 0.6))
	# The arch: voussoirs round a half circle, a keystone at the top.
	var r := span * 0.5 + 0.8
	for i in 13:
		var a := PI * (i + 0.5) / 13.0
		var p := Vector3(cos(a) * r, height + sin(a) * r * 0.55, 0)
		WorldMaterials.box(root, "stone_wall" if i != 6 else "engraved", p, Vector3(1.5, 1.0, 1.8), Vector3(0, 0, a - PI * 0.5))
	WorldMaterials.sphere(root, "gold", Vector3(0, height + r * 0.55 + 0.9, 0), 0.28)
	for c in root.get_children():
		if c is GeometryInstance3D: (c as GeometryInstance3D).visibility_range_end = DETAIL * 2.0
	return root


## A carved pedestal holding a floating wizard orb.
static func orb_pedestal(glass := Color(0.75, 0.6, 1.0), heart := Color(1.0, 0.8, 0.45)) -> Node3D:
	var root := Node3D.new()
	_body(root, [[Vector3(0, 0.6, 0), Vector3(0.9, 1.2, 0.9)]])
	CrystalShrine.attach(root)
	if not FireFX.shows(): return root
	WorldMaterials.box(root, "stone_wall", Vector3(0, (0.3 - FOOTING) * 0.5, 0), Vector3(1.1, 0.3 + FOOTING, 1.1))
	WorldMaterials.cylinder(root, "engraved", Vector3(0, 0.75, 0), 0.32, 0.9, 0.26, 10)
	WorldMaterials.cylinder(root, "gold", Vector3(0, 1.25, 0), 0.42, 0.12, 0.3, 12)
	var orb := WizardOrb.make(0.42, glass, heart)
	orb.position = Vector3(0, 1.85, 0)
	root.add_child(orb)
	return root


## A stone monument: stepped base, a tapering engraved shaft with a band of
## glowing runes, and a gold cap.
static func obelisk(height := 9.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Obelisk"
	_body(root, [[Vector3(0, 0.6, 0), Vector3(3.0, 1.2, 3.0)], [Vector3(0, height * 0.5, 0), Vector3(1.4, height, 1.4)]])
	if not FireFX.shows(): return root
	WorldMaterials.box(root, "stone_wall", Vector3(0, (0.6 - FOOTING * 1.5) * 0.5, 0), Vector3(3.2, 0.6 + FOOTING * 1.5, 3.2))
	WorldMaterials.box(root, "engraved", Vector3(0, 0.85, 0), Vector3(2.4, 0.5, 2.4))
	var shaft := WorldMaterials.cylinder(root, "engraved", Vector3(0, 1.1 + height * 0.5, 0), 0.95, height, 0.55, 4)
	shaft.rotation.y = PI * 0.25
	var cap := WorldMaterials.cylinder(root, "gold", Vector3(0, 1.1 + height + 0.55, 0), 0.62, 1.1, 0.0, 4)
	cap.rotation.y = PI * 0.25
	var band := MeshInstance3D.new()
	var ring := CylinderMesh.new()
	ring.top_radius = 0.86
	ring.bottom_radius = 0.9
	ring.height = 0.35
	ring.radial_segments = 4
	band.mesh = ring
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.5, 0.35, 1.0)
	glow.emission_enabled = true
	glow.emission = Color(0.62, 0.45, 1.0)
	glow.emission_energy_multiplier = 3.0
	band.material_override = glow
	band.position = Vector3(0, 1.1 + height * 0.3, 0)
	band.rotation.y = PI * 0.25
	root.add_child(band)
	var light := OmniLight3D.new()
	light.light_color = Color(0.65, 0.5, 1.0)
	light.omni_range = 8.0
	light.light_energy = 0.8
	light.position = band.position
	light.distance_fade_enabled = true
	light.distance_fade_begin = LIGHT_FADE
	root.add_child(light)
	return root


## A big cherry tree (the Surface's blossom tree, grown large) whose petals drift down.
static func cherry_tree(size := 1.6) -> Node3D:
	var root := Node3D.new()
	root.name = "CherryTree"
	_body(root, [[Vector3(0, 1.5 * size, 0), Vector3(0.9 * size, 3.0 * size, 0.9 * size)]])
	if not FireFX.shows(): return root
	var mesh := MeshInstance3D.new()
	mesh.mesh = VoxModel.load_mesh("res://obstacles/surface/blossom.vox")
	mesh.material_override = VoxModel.material()
	var box := mesh.mesh.get_aabb()
	var k := 7.0 * size / box.size.y
	mesh.scale = Vector3.ONE * k
	mesh.position = Vector3(-box.get_center().x * k, -box.position.y * k, -box.get_center().z * k)
	mesh.visibility_range_end = DETAIL * 2.0
	root.add_child(mesh)
	var petals := GPUParticles3D.new()
	petals.amount = 40
	petals.lifetime = 8.0
	petals.preprocess = 8.0
	petals.visibility_range_end = 70.0
	petals.position = Vector3(0, 5.2 * size, 0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 2.6 * size
	pm.gravity = Vector3(0.3, -0.5, 0.1)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.angular_velocity_min = -120.0
	pm.angular_velocity_max = 120.0
	pm.color = Color(1.0, 0.7, 0.88)
	petals.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.15, 0.1)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = m
	petals.draw_pass_1 = quad
	root.add_child(petals)
	return root


## A bench you can sit on: two stone legs, a plank seat and back, its front
## towards -Z (where you stand up to).
## seat_id: stable for every player (from where it stands), so seats are shared online.
static func bench(width := 2.2, seat_id := "") -> Node3D:
	var root := Node3D.new()
	root.name = "Bench"
	_body(root, [[Vector3(0, 0.25, 0.1), Vector3(width, 0.5, 0.6)]])
	# Portable: most of these are drawn on clients only, yet the server must find the seat.
	if seat_id != "": LeisureFurniture.bench_targets(root, seat_id, Transform3D.IDENTITY, 0.5, width, true)
	if not FireFX.shows(): return root
	for side in [-1.0, 1.0]:
		WorldMaterials.box(root, "stone_wall", Vector3(side * (width * 0.5 - 0.2), (0.42 - FOOTING) * 0.5, 0.05), Vector3(0.3, 0.42 + FOOTING, 0.55))
	var slats: Array = []
	for i in 3:
		slats.append([Vector3(0, 0.47, -0.15 + i * 0.2), Vector3(width, 0.1, 0.187), Color("9c623e").darkened(i * 0.05), 0.0])
		slats.append([Vector3(0, 0.65 + i * 0.17, 0.3 + i * 0.026), Vector3(width, 0.15, 0.08), Color("935439").lightened(i * 0.05), 0.0])
	for side in [-1, 1]:
		var x: float = side * (width * 0.5 - 0.2)
		slats.append([Vector3(x, 0.74, 0.417), Vector3(0.11, 0.71, 0.09), Color("503e36"), 0.0])
		for i in 3:
			slats.append([Vector3(x, 0.65 + i * 0.17, 0.255 + i * 0.026), Vector3.ONE * 0.047, Color("d89e52"), 0.0])
	_detail_batch(root, slats)
	for c in root.get_children():
		if c is GeometryInstance3D: (c as GeometryInstance3D).visibility_range_end = DETAIL * 0.7
	return root


## A wooden signpost on a stone foot with a board naming where the road leads
## (the board faces +Z and -Z alike).
static func signpost(text: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Signpost"
	_body(root, [[Vector3(0, 1.4, 0), Vector3(0.35, 2.8, 0.35)]])
	if not FireFX.shows(): return root
	WorldMaterials.box(root, "stone_wall", Vector3(0, (0.4 - FOOTING) * 0.5, 0), Vector3(0.7, 0.4 + FOOTING, 0.7))
	WorldMaterials.box(root, "wood_dark", Vector3(0, 1.6, 0), Vector3(0.18, 2.6, 0.18))
	# A stepped slate rain cap, copper fasteners and a creeping vine. The
	# two readable sides of the board stay clear of all the ornament.
	var carving: Array = []
	for i in 4:
		carving.append([Vector3(0, 2.83 + i * 0.095, 0), Vector3(0.96 - i * 0.18, 0.11, 0.82 - i * 0.18), Color("374555").lightened(i * 0.065), 0.0])
	for y in [0.48, 0.68, 1.77, 2.75]:
		carving.append([Vector3.UP * y, Vector3(0.24, 0.084, 0.24), Color("ae7042"), 0.0])
	carving.append([Vector3.UP * 3.25, Vector3.ONE * 0.19, Color("e6ad58"), PI / 4])
	for i in 12:
		var turn := i * 0.38
		var point := Vector3(sin(turn) * 0.13, 0.42 + i * 0.091, cos(turn) * 0.13)
		carving.append([point, Vector3(0.048, 0.14, 0.048), Color("46612d"), turn])
		carving.append([point + Vector3.RIGHT.rotated(Vector3.UP, turn) * (0.074 if i % 2 else -0.074), Vector3(0.16, 0.094, 0.116), Color("488243").lightened(i % 3 * 0.08), turn])
	for i in 4:
		_blossom(carving, carving, Vector3(sin(i * PI / 2), 0.4, cos(i * PI / 2)) * Vector3(0.26, 1, 0.26), 0.22 + 0.08 * (i % 2), Color("efab4a"), i)
	_detail_batch(root, carving)
	for c in root.get_children():
		if c is GeometryInstance3D: (c as GeometryInstance3D).visibility_range_end = DETAIL
	for back in [false, true]:
		var board := SignBoard.make(text.to_upper(), "plank", "", Color("ffe6b0"), 0.55)
		board.position = Vector3(0, 2.25, 0.12 if not back else -0.12)
		board.rotation.y = PI if back else 0.0
		root.add_child(board)
	return root


## A stone planter of soil and flowers, some of them softly glowing (the
## concept's blue and violet blooms by the paths).
static func planter(length := 1.8, seed := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "Planter"
	_body(root, [[Vector3(0, 0.3, 0), Vector3(length, 0.6, 0.8)]])
	if not FireFX.shows(): return root
	WorldMaterials.box(root, "stone_wall", Vector3(0, (0.6 - FOOTING) * 0.5, 0), Vector3(length, 0.6 + FOOTING, 0.8))
	WorldMaterials.box(root, "engraved", Vector3(0, 0.63, 0), Vector3(length + 0.1, 0.08, 0.9))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.55, 0.45, 1.0)
	glow.emission_enabled = true
	glow.emission = Color(0.5, 0.45, 1.0)
	glow.emission_energy_multiplier = 1.6
	var petals: Array = []
	var foliage: Array = []
	for i in int(length * 6.0):
		var p := Vector3(rng.randf_range(-length * 0.42, length * 0.42), 0.7, rng.randf_range(-0.28, 0.28))
		var tall := rng.randf_range(0.18, 0.42)
		var luminous := rng.randf() < 0.45
		_blossom(foliage, petals if luminous else foliage, p, tall, Color.WHITE if luminous else Color("f899aa"), i)
	_detail_batch(root, foliage)
	_detail_batch(root, petals, glow)
	for c in root.get_children():
		if c is GeometryInstance3D: (c as GeometryInstance3D).visibility_range_end = DETAIL * 0.6
	return root


static func _body(root: Node3D, boxes: Array) -> void:
	var body := StaticBody3D.new()
	for b: Array in boxes:
		var shape := BoxShape3D.new()
		shape.size = b[1]
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = b[0]
		body.add_child(col)
	root.add_child(body)


# Details share a single unit cube per batch. Only the existing glowing
# roadside petals need their own material. All dimensions are in metres.
static func _detail_batch(root: Node3D, parts: Array, material: Material = null) -> void:
	if parts.is_empty(): return
	var cubes := MultiMesh.new()
	cubes.transform_format = MultiMesh.TRANSFORM_3D
	cubes.use_colors = true
	cubes.mesh = BoxMesh.new()
	cubes.instance_count = parts.size()
	for i in parts.size():
		var part: Array = parts[i]
		cubes.set_instance_transform(i, Transform3D(Basis(Vector3.UP, part[3]).scaled_local(part[1]), part[0]))
		cubes.set_instance_color(i, (part[2] as Color).srgb_to_linear())
	var mesh := MultiMeshInstance3D.new()
	mesh.multimesh = cubes
	if material == null:
		var matte := StandardMaterial3D.new()
		matte.vertex_color_use_as_albedo = true
		material = matte
	mesh.material_override = material
	root.add_child(mesh)

static func _blossom(greenery: Array, petals: Array, p: Vector3, tall: float, color: Color, index: int) -> void:
	var r := clampf(tall * 0.21, 0.064, 0.145)
	greenery.append([p + Vector3.UP * tall / 2, Vector3(r * 0.55, tall, r * 0.55), Color("427041"), 0.0])
	for j in 4:
		var a := j * PI * 0.5 + index * 2.4
		var axis := Vector3.RIGHT.rotated(Vector3.UP, a)
		var leaf := p + Vector3.UP * tall * (0.25 + 0.13 * j) + axis * r * 0.92
		greenery.append([leaf, Vector3(2.2, 0.55, 1.1) * r, Color("326146").lerp(Color("94b942"), j * 0.27), a])
		var tip := p + Vector3.UP * tall + axis * r
		petals.append([tip, Vector3(1.34, 0.85, 1.1) * r, color.lightened(j % 2 * 0.1), a])
	greenery.append([p + Vector3.UP * (tall + r * 0.38), Vector3.ONE * r, Color("ffcb58"), 0.0])

## Companion planting between the authored rows in the Tavern's four beds.
static func garden_border(bed: Node3D, variety: int) -> void:
	var parts: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 749 + variety
	var palette := [Color("dc5464"), Color("9072ea"), Color("f69237"), Color("529bdd")]
	for row in range(-5, 5):
		for col in range(-3, 3):
			var p := Vector3(col + 0.5, 0, row + 0.5) * 0.875
			var wave := sin(0.95 * p.z + variety) + 0.42 * p.x
			var tall := 0.63 + 0.43 * (1.0 - absf(p.x) / 2.5) + rng.randf_range(-0.11, 0.21)
			var hue: Color = palette[variety] if wave > -0.5 else Color("fff3dc")
			_blossom(parts, parts, p, tall, hue, row * 6 + col)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var corner := Vector3(sx * 3.55, 0, sz * 5.42)
			for i in 4:
				var w := 0.58 - i * 0.08
				parts.append([corner + Vector3.UP * (0.34 + i * 0.13), Vector3(w, 0.13, w), Color("c6b899") if i != 2 else Color("776c62"), 0.0])
			parts.append([corner + Vector3.UP * 0.87, Vector3.ONE * 0.22, Color("dca150"), PI / 4])
		for i in 21:
			var p := Vector3(sx * 3.57, 0.29, (i - 10) * 0.5)
			parts.append([p, Vector3(0.49, rng.randf_range(0.11, 0.19), 0.48), Color("aea28b").darkened(i % 3 * 0.05), 0.0])
	_detail_batch(bed, parts)

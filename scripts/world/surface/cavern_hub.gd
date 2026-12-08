class_name CavernHub
extends Node3D
## The Rootwell: hanging timber galleries over a natural underground lake.
## Rock, floor planks, posts and guardrails are native voxels. This adds the
## ropes, lanterns, waterfalls and hub furniture, all with distance limits.

var cavern: MountainCavern
var world: Object
var _rope_material: StandardMaterial3D
var _bridge_material: ShaderMaterial
var _beams: Array[Transform3D] = []


static func create(p_world: Object, cave: MountainCavern) -> CavernHub:
	var hub := CavernHub.new()
	hub.name = "CavernHub"
	hub.world = p_world
	hub.cavern = cave
	return hub


func _ready() -> void:
	if not FireFX.shows(): return
	_rope_material = StandardMaterial3D.new()
	_rope_material.albedo_color = Color("79644c")
	_rope_material.roughness = 1.0
	_far_bridges()
	_far_cavern()
	_water()
	for support in cavern.supports:
		var at := Vector2(support.x, support.z)
		if not cavern.inside(at): continue
		var roof := cavern.ceiling_at(at)
		if roof > support.y + 4.0:
			_rope(support + Vector3.UP * 1.6, Vector3(support.x, roof + 0.3, support.z), 0.055)
	for i in range(0, cavern.supports.size() - 1, 2):
		_beam(cavern.supports[i] - Vector3.UP * 0.5, cavern.supports[i + 1] - Vector3.UP * 0.5, 0.4)
	for ring in cavern.guard_rings:
		var platform: Vector3 = ring.center
		if Vector2(platform.x, platform.z).length() > 425.0: continue
		if float(ring.radius) > 6.0: continue
		var along: Vector2 = ring.exits[0].direction
		var normal := Vector3(-along.y, 0, along.x)
		var on_rock := cavern.grounded(platform)  # a mouth's landing: no cross beam or ropes
		if not on_rock: _beam(platform - normal * 5.4 - Vector3.UP * 0.45, platform + normal * 5.4 - Vector3.UP * 0.45, 0.45)
		for side: float in [-1.0, 1.0]:
			var at := platform + normal * side * 4.3
			var post := WorldProps.lantern_post(3.2, true, true, true)
			post.position = at
			post.rotation.y = atan2(-normal.x * side, -normal.z * side)
			add_child(post)
			if on_rock: continue
			var roof := cavern.ceiling_at(Vector2(at.x, at.z))
			_rope(at - Vector3.UP * 0.45, Vector3(at.x, roof + 0.3, at.z), 0.085)
	# Furnish the solid sectors between the arms, leaving broad crossing paths.
	var bearings: Array[float] = []
	for entry in cavern.entrances: bearings.append(fposmod(deg_to_rad(float(entry.angle)), TAU))
	bearings.sort()
	var furnishings := ["cave_map", "cave_tea", "cave_workshop", "cave_supplies"]
	for i in bearings.size():
		var next := bearings[(i + 1) % bearings.size()]
		if next < bearings[i]: next += TAU
		var a := (bearings[i] + next) * 0.5
		var radial := Vector3(cos(a), 0, sin(a))
		var p := radial * 10.3 + Vector3.UP * MountainCavern.DECK
		var furniture := WorldProps.cavern_prop(furnishings[i])
		furniture.position = p
		furniture.rotation.y = PI * 0.5 - a
		add_child(furniture)
		var bench := WorldProps.bench(2.4, "bench:rootwell:%d" % i)
		bench.position = radial * 13.5 + Vector3.UP * MountainCavern.DECK
		bench.rotation.y = -a + PI * 0.5
		add_child(bench)
		var mast := radial * 14.8 + Vector3.UP * MountainCavern.DECK
		var cross := Vector3(-radial.z, 0, radial.x)
		_beam(mast, mast + Vector3.UP * 5.5, 0.35)
		_beam(mast + Vector3.UP * 5.0, p + Vector3.UP * 5.0, 0.28)
		_beam(mast + Vector3.UP * 2.8, p + Vector3.UP * 5.0, 0.2)
		_beam(mast - cross * 2.0 - Vector3.UP * 0.5, mast + cross * 2.0 - Vector3.UP * 0.5, 0.4)
		_rope(mast, Vector3(mast.x, cavern.ceiling_at(Vector2(mast.x, mast.z)) + 0.3, mast.z), 0.13)
		var lantern := WorldProps.lantern(true, true)
		lantern.position = p + Vector3.UP * 5.0
		add_child(lantern)
	var orb := WorldProps.orb_pedestal()
	orb.position = Vector3(0, MountainCavern.DECK, 0)
	add_child(orb)
	var sign := WorldProps.signpost("The Rootwell")
	sign.position = Vector3(5, MountainCavern.DECK, 5)
	add_child(sign)
	for i in cavern.entrances.size():
		var entry: Dictionary = cavern.entrances[i]
		var direction: Vector2 = entry.direction
		var normal := Vector2(-direction.y, direction.x)
		# In the gravel yard in front of the mouth, beside the way in.
		var p := Vector2(float(entry.at[0]), float(entry.at[1])) + direction * 7.0 + normal * 5.5
		var marker := WorldProps.signpost("The Rootwell - hanging galleries")
		marker.position = Vector3(p.x, world.ground_height(p.x, p.y), p.y)
		marker.rotation.y = -deg_to_rad(float(entry.angle))
		add_child(marker)
	_waterfalls()
	_rock_gardens()
	_rootfall()
	_ceiling_crystals()
	_hanging_lanterns()
	_lake_light()
	_light_shafts()
	_motes()
	_build_beams()


func _process(_delta: float) -> void:
	if _bridge_material == null: return
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		_bridge_material.set_shader_parameter("lod_origin", Vector2(camera.global_position.x, camera.global_position.z))
		_bridge_material.set_shader_parameter("lod_near_radius", 96.0 * GraphicsSettings.view_scale())


func _far_cavern() -> void:
	var source := SurfaceMap.DIR + "surface.json"
	var mesh := VoxModel.cached("rootwell:interior:v4", source, _interior_mesh)
	var interior := MeshInstance3D.new()
	interior.mesh = mesh
	interior.material_override = _bridge_material
	interior.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(interior)


## The near native terrain still owns collision and fine detail. This
## chamber mesh keeps the distant vault, lakebed and walls closed and visible.
func _interior_mesh() -> Mesh:
	const STEP := 4
	const START := -460
	const COUNT := 232
	var open := PackedByteArray()
	var floors := PackedFloat32Array()
	var roofs := PackedFloat32Array()
	open.resize(COUNT * COUNT)
	floors.resize(COUNT * COUNT)
	roofs.resize(COUNT * COUNT)
	for z in COUNT:
		for x in COUNT:
			var p := Vector2(START + (x - 1) * STEP + STEP * 0.5, START + (z - 1) * STEP + STEP * 0.5)
			# Not the mouths' passages: you only ever see them up close, where its
			# coarse 4 m walls poked through the real rock as thin rods.
			if not cavern.inside(p) or cavern.is_pillar(p) or cavern.in_passage(p): continue
			var k := z * COUNT + x
			open[k] = 1
			floors[k] = cavern.floor_at(p) + 1.0
			roofs[k] = cavern.ceiling_at(p)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var stone := Vector2((SurfaceBlocks.STRATA_GREY * 2.0 + 0.5) / (SurfaceBlocks.COUNT * 2.0), 0.5)
	var bed := Vector2((SurfaceBlocks.RIVER_STONE * 2.0 + 0.5) / (SurfaceBlocks.COUNT * 2.0), 0.5)
	for z in range(1, COUNT - 1):
		for x in range(1, COUNT - 1):
			var k := z * COUNT + x
			if open[k] == 0: continue
			var p := Vector3(START + (x - 1) * STEP, floors[k], START + (z - 1) * STEP)
			MidTerrain._quad(vertices, normals, uvs, colors, p, Vector3(STEP, 0, 0), Vector3(0, 0, STEP), Vector3.UP, bed)
			var roof := p
			roof.y = roofs[k]
			if cavern.surface.cell_height(int(p.x), int(p.z)) / 4.0 >= roofs[k] + 1.0:
				MidTerrain._quad(vertices, normals, uvs, colors, roof, Vector3(STEP, 0, 0), Vector3(0, 0, STEP), Vector3.DOWN, stone)
			for edge: Array in [[Vector2i(-1, 0), Vector3.ZERO, Vector3(0, 0, STEP), Vector3.RIGHT],
					[Vector2i(1, 0), Vector3(STEP, 0, 0), Vector3(0, 0, STEP), Vector3.LEFT],
					[Vector2i(0, -1), Vector3.ZERO, Vector3(STEP, 0, 0), Vector3.BACK],
					[Vector2i(0, 1), Vector3(0, 0, STEP), Vector3(STEP, 0, 0), Vector3.FORWARD]]:
				var offset: Vector2i = edge[0]
				var other := (z + offset.y) * COUNT + x + offset.x
				var at: Vector3 = p + edge[1]
				if open[other] == 0:
					# The outer tips are open mouths, with daylight beyond them.
					if Vector2(p.x, p.z).length() < 423.0:
						MidTerrain._quad(vertices, normals, uvs, colors, at, edge[2], Vector3.UP * (roofs[k] - floors[k]), edge[3], stone)
				else:
					if roofs[k] > roofs[other]:
						at.y = roofs[other]
						MidTerrain._quad(vertices, normals, uvs, colors, at, edge[2], Vector3.UP * (roofs[k] - roofs[other]), edge[3], stone)
					if floors[k] > floors[other]:
						at.y = floors[other]
						MidTerrain._quad(vertices, normals, uvs, colors, at, edge[2], Vector3.UP * (floors[k] - floors[other]), -edge[3], bed)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The native voxels stream nearby. Cheap matching decks and rails retain
## the whole suspended network across the chamber, beyond that near radius.
func _far_bridges() -> void:
	_bridge_material = SurfaceBlocks.material().duplicate() as ShaderMaterial
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var wood_uv := Vector2((SurfaceBlocks.PLANKS * 2.0 + 0.5) / (SurfaceBlocks.COUNT * 2.0), 0.5)
	var rail_uv := Vector2((Blocks.TIMBER * 2.0 + 0.5) / (SurfaceBlocks.COUNT * 2.0), 0.5)
	for route: Array in cavern.routes:
		for i in route.size() - 1:
			var a: Vector3 = route[i]
			var b: Vector3 = route[i + 1]
			var delta := b - a
			var side := Vector3(-delta.z, 0, delta.x).normalized()
			var left := a - side * MountainCavern.WIDTH * 0.5
			MidTerrain._quad(vertices, normals, uvs, colors, left, delta, side * MountainCavern.WIDTH, Vector3.UP, wood_uv)
			MidTerrain._quad(vertices, normals, uvs, colors, left - Vector3.UP * 0.25, side * MountainCavern.WIDTH, delta, Vector3.DOWN, wood_uv)
			for sign_value: float in [-1.0, 1.0]:
				var edge := a + side * sign_value * MountainCavern.WIDTH * 0.5
				MidTerrain._quad(vertices, normals, uvs, colors, edge - Vector3.UP * 0.25, delta, Vector3.UP * 0.25, side * sign_value, wood_uv)
				if cavern.rails_skip(Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5)): continue
				for height: float in [0.5, 1.5]:
					var center := edge + side * sign_value * 0.25 + Vector3.UP * height
					var lower := center - side * 0.125
					MidTerrain._quad(vertices, normals, uvs, colors, lower, delta, side * 0.25, Vector3.DOWN, rail_uv)
					MidTerrain._quad(vertices, normals, uvs, colors, lower + Vector3.UP * 0.25, delta, side * 0.25, Vector3.UP, rail_uv)
					MidTerrain._quad(vertices, normals, uvs, colors, lower, delta, Vector3.UP * 0.25, -side, rail_uv)
					MidTerrain._quad(vertices, normals, uvs, colors, lower + side * 0.25, delta, Vector3.UP * 0.25, side, rail_uv)
	for platform: Vector3 in cavern.platforms + [Vector3(0, MountainCavern.DECK, 0)]:
		var radius := MountainCavern.HUB_RADIUS if platform.x == 0.0 and platform.z == 0.0 else 5.2
		for i in 48:
			var a := Vector3(cos(TAU * i / 48.0), 0, sin(TAU * i / 48.0)) * radius
			var b := Vector3(cos(TAU * (i + 1) / 48.0), 0, sin(TAU * (i + 1) / 48.0)) * radius
			for vertex: Vector3 in [platform, platform + a, platform + b]:
				vertices.append(vertex)
				normals.append(Vector3.UP)
				uvs.append(wood_uv)
				colors.append(Color.WHITE)
	for ring in cavern.guard_rings:
		var center: Vector3 = ring.center
		var radius := float(ring.radius) + 0.125
		var count := ceili(TAU * radius * 4.0)
		for i in count:
			var p := Vector2.from_angle(TAU * (i + 0.5) / count) * radius
			if cavern.guard_open(p, ring.exits): continue
			var a := Vector2.from_angle(TAU * i / count) * radius
			var b := Vector2.from_angle(TAU * (i + 1) / count) * radius
			var start := center + Vector3(a.x, 0, a.y)
			var delta := Vector3(b.x - a.x, 0, b.y - a.y)
			var side := Vector3(p.x, 0, p.y).normalized()
			for height: float in [0.5, 1.5]:
				var lower := start - side * 0.125 + Vector3.UP * height
				MidTerrain._quad(vertices, normals, uvs, colors, lower, delta, Vector3.UP * 0.25, -side, rail_uv)
				MidTerrain._quad(vertices, normals, uvs, colors, lower + side * 0.25, delta, Vector3.UP * 0.25, side, rail_uv)
				MidTerrain._quad(vertices, normals, uvs, colors, lower + Vector3.UP * 0.25, delta, side * 0.25, Vector3.UP, rail_uv)
			if i % 12 == 0:
				_beam(start, start + Vector3.UP * 2.0, 0.25)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var bridge := MeshInstance3D.new()
	bridge.mesh = mesh
	bridge.material_override = _bridge_material
	bridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bridge)


## Structural timber is instanced as one mesh, including the distant rail posts.
func _beam(a: Vector3, b: Vector3, width: float) -> void:
	var length := a.distance_to(b)
	if length < 0.01: return
	var up := (b - a) / length
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	_beams.append(Transform3D(Basis(side * width, up * length, side.cross(up) * width), (a + b) * 0.5))


func _build_beams() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("62462e")
	material.roughness = 1.0
	add_child(SurfaceFlora._multi(mesh, _beams, Transform3D.IDENTITY, material, 0.0, 550.0, false))
	_beams.clear()


## Small gardens grow on the natural stone spurs emerging from the lake.
## Reuse the world's voxel flora in batches; none occupy the bridge decks.
func _rock_gardens() -> void:
	var groups := {}
	var biome := Biomes.get_biome(Biomes.WOODS)
	for z in range(-336, 337, 8):
		for x in range(-336, 337, 8):
			var p := Vector2(x, z) + Vector2(SurfaceMap.hash01(x, z, 701), SurfaceMap.hash01(x, z, 703)) * 6.0
			if not cavern.inside(p) or cavern.is_pillar(p): continue
			var floor_y := cavern.floor_at(p) + 1.0
			if floor_y < MountainCavern.WATER - 0.5 or floor_y > MountainCavern.DECK - 8.0: continue
			var roll := SurfaceMap.hash01(x, z, 709)
			var kind := "surface/crystal_blue" if roll < 0.28 else "surface/crystal_violet" if roll < 0.45 else "surface/rock_mossy" if roll < 0.7 else "surface/fine_mushrooms_blue"
			if not groups.has(kind): groups[kind] = []
			var scale := lerpf(0.7, 1.4, SurfaceMap.hash01(x, z, 719))
			groups[kind].append(Transform3D(Basis(Vector3.UP, roll * TAU).scaled(Vector3.ONE * scale), Vector3(p.x, floor_y, p.y)))
	for kind: String in groups:
		var prefab := ObstacleLibrary.get_prefab(kind)
		var meshes := prefab.meshes_for(biome)
		var local := Transform3D(Basis.from_scale(Vector3.ONE * prefab.voxel_size), prefab.mesh_offset())
		for glow in 2:
			if meshes[glow] == null: continue
			add_child(SurfaceFlora._multi(meshes[glow], groups[kind], local, VoxModel.glow_material() if glow else VoxModel.material(), 0.0, 430.0, false))


func _water() -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 368.0
	mesh.bottom_radius = 368.0
	mesh.height = 0.1
	mesh.radial_segments = 96
	var lake := MeshInstance3D.new()
	lake.mesh = mesh
	lake.position.y = MountainCavern.WATER
	lake.material_override = SurfaceWater.sea_material()
	lake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lake)


func _rope(a: Vector3, b: Vector3, width: float) -> void:
	var length := a.distance_to(b)
	if length < 0.1: return
	var mesh := CylinderMesh.new()
	mesh.top_radius = width
	mesh.bottom_radius = width
	mesh.height = length
	mesh.radial_segments = 6
	var rope := MeshInstance3D.new()
	rope.mesh = mesh
	rope.material_override = _rope_material
	rope.position = (a + b) * 0.5
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	rope.basis = Basis(side, up, side.cross(up))
	rope.visibility_range_end = 400.0
	rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rope)


func _waterfalls() -> void:
	for i in 4:
		var a := TAU * i / 4.0 + 0.65
		var p := Vector2.from_angle(a) * 325.0
		var top := cavern.ceiling_at(p) - 2.0
		var quad := QuadMesh.new()
		quad.size = Vector2(6.0, top - MountainCavern.WATER)
		var fall := MeshInstance3D.new()
		fall.mesh = quad
		fall.position = Vector3(p.x, (top + MountainCavern.WATER) * 0.5, p.y)
		fall.rotation.y = -a - PI * 0.5
		fall.material_override = SurfaceWater.fall_material()
		fall.visibility_range_end = 400.0
		fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fall)


# --- The Rootwell's life (2026-12-07): roots, crystals, lanterns, light ---------------------

const ROOT_VOXEL := 0.75
const STREAM := preload("res://shaders/spirit_stream.gdshader")


## Within `margin` metres of a bridge or platform (keeps roots and shafts off the walks).
func _near_route(p: Vector2, margin: float) -> bool:
	for route: Array in cavern.routes:
		for k in range(0, route.size() - 1, 2):
			var a: Vector3 = route[k]
			var b: Vector3 = route[mini(k + 2, route.size() - 1)]
			if Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(p) < margin: return true
	return p.length() < MountainCavern.HUB_RADIUS + margin


## The Mother Tree's roots break through the vault and reach down into the
## lake (voxels, built once and cached); golden spirit light climbs each from
## the water up towards the tree.
func _rootfall() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var made := 0
	# Faintly self-lit: the roots carry the tree's light down into the dark.
	var bark := VoxModel.material().duplicate() as ShaderMaterial
	bark.set_shader_parameter("glow_strength", 0.12)
	for i in 16:
		if made >= 8: break
		var a := TAU * (i + 0.5) / 16.0 + 0.31
		var r := 55.0 + 150.0 * SurfaceMap.hash01(i, 5, 811)
		var base := Vector2.from_angle(a) * r
		if not cavern.inside(base) or cavern.is_pillar(base) or _near_route(base, 16.0): continue
		var top := cavern.ceiling_at(base) + 5.0
		var drift := Vector2.from_angle(a + 1.4) * (8.0 + 10.0 * SurfaceMap.hash01(i, 7, 811))
		var low := Vector3(base.x + drift.x, MountainCavern.WATER - 3.0, base.y + drift.y)
		if _near_route(Vector2(low.x, low.z), 12.0): continue
		var pts: Array[Vector3] = []
		var radii: Array[float] = []
		var p0 := Vector3(base.x, top, base.y)
		var p1 := p0 + Vector3(drift.x * 0.1, -(top - low.y) * 0.4, drift.y * 0.1)
		var p2 := low + Vector3(-drift.x * 0.4, (top - low.y) * 0.35, -drift.y * 0.4)
		for k in 31:
			var t := k / 30.0
			var u := 1.0 - t
			pts.append(p0 * u * u * u + p1 * 3.0 * u * u * t + p2 * 3.0 * u * t * t + low * t * t * t)
			radii.append(lerpf(3.4, 1.5, t) * (1.0 + 0.12 * sin(t * 19.0 + i)))
		var mesh := VoxModel.cached("rootwell:root:%d:v3" % i, SurfaceMap.DIR + "surface.json", _root_mesh.bind(pts, radii))
		var lo := _root_lo(pts, radii)
		if mesh != null:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = bark
			mi.scale = Vector3.ONE * ROOT_VOXEL
			mi.position = lo
			mi.visibility_range_end = 520.0
			add_child(mi)
		# Spirit light up the root, from the water towards the tree.
		var path: Array[Vector3] = []
		for k in range(pts.size() - 1, -1, -1):
			var side := Vector3(cos(k * 0.4 + i), 0, sin(k * 0.4 + i)) * (radii[k] + 0.8)
			path.append(pts[k] + side)
		_ribbon(st, path, 2.4, float(i))
		# The spirit light warms its root and the water round it.
		var glow := OmniLight3D.new()
		glow.position = pts[int(pts.size() * 0.75)]
		glow.light_color = Color(1.0, 0.78, 0.42)
		glow.light_energy = 1.6
		glow.omni_range = 26.0
		glow.shadow_enabled = false
		glow.distance_fade_enabled = true
		glow.distance_fade_begin = 220.0
		glow.distance_fade_length = 60.0
		add_child(glow)
		made += 1
	var light := MeshInstance3D.new()
	light.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = STREAM
	mat.set_shader_parameter("length_m", 120.0)
	mat.set_shader_parameter("strength", 0.8)
	light.material_override = mat
	light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	light.visibility_range_end = 520.0
	add_child(light)


func _root_lo(pts: Array[Vector3], radii: Array[float]) -> Vector3:
	var lo := Vector3(INF, INF, INF)
	for k in pts.size():
		lo = lo.min(pts[k] - Vector3.ONE * (radii[k] + 1.0))
	return (lo / ROOT_VOXEL).floor() * ROOT_VOXEL


## One root as voxels: lilac-silver bark, moss on its upper side, now and then a knot of amber sap.
func _root_mesh(pts: Array[Vector3], radii: Array[float]) -> Mesh:
	var lo := _root_lo(pts, radii)
	var hi := Vector3(-INF, -INF, -INF)
	for k in pts.size():
		hi = hi.max(pts[k] + Vector3.ONE * (radii[k] + 1.0))
	var size := Vector3i(((hi - lo) / ROOT_VOXEL).ceil()) + Vector3i.ONE
	var buf := VoxelBuffer.new()
	buf.set_channel_depth(VoxelBuffer.CHANNEL_COLOR, VoxelBuffer.DEPTH_8_BIT)
	buf.create(size.x, size.y, size.z)
	var palette := VoxelColorPalette.new()
	var colors := [Color("ddd0c4"), Color("cbbcb2"), Color("b6a69e"), Color("ebe2d8"), Color("86a868"), Color("ffc864")]
	for c in colors.size(): palette.set_color(c + 1, colors[c])
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		var r := maxf(radii[k], radii[k + 1])
		var c0 := Vector3i(((a.min(b) - Vector3.ONE * (r + 0.5) - lo) / ROOT_VOXEL).floor())
		var c1 := Vector3i(((a.max(b) + Vector3.ONE * (r + 0.5) - lo) / ROOT_VOXEL).ceil())
		for x in range(maxi(c0.x, 0), mini(c1.x, size.x)):
			for y in range(maxi(c0.y, 0), mini(c1.y, size.y)):
				for z in range(maxi(c0.z, 0), mini(c1.z, size.z)):
					var p := lo + (Vector3(x, y, z) + Vector3.ONE * 0.5) * ROOT_VOXEL
					var closest := Geometry3D.get_closest_point_to_segment(p, a, b)
					var t := clampf(a.distance_to(closest) / maxf(a.distance_to(b), 0.001), 0.0, 1.0)
					var rad := lerpf(radii[k], radii[k + 1], t)
					var off := p - closest
					if off.length() > rad: continue
					var roll := SurfaceMap.hash01(x * 7 + k, y * 3, z * 5 + 11)
					var idx := 1 + int(roll * 4.0) % 4
					if off.length() > rad - 1.0:
						if off.y > rad * 0.45 and roll > 0.5: idx = 5
						elif roll > 0.993: idx = 6
					buf.set_voxel(idx, x, y, z, VoxelBuffer.CHANNEL_COLOR)
	return VoxModel.mesh_from_buffer(buf, palette)


## Two strips crossing along `path`; UV.y metres along, UV2.x tells the ribbons apart.
func _ribbon(st: SurfaceTool, path: Array[Vector3], width: float, seed: float) -> void:
	var along := 0.0
	var rows: Array = []
	for i in path.size():
		var t := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if i > 0: along += path[i].distance_to(path[i - 1])
		var side := t.cross(Vector3.FORWARD if absf(t.z) < 0.9 else Vector3.RIGHT).normalized()
		rows.append([path[i], side, side.cross(t).normalized(), along])
	for strip in 2:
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


## Violet and blue crystal clusters hanging from the vault, glowing.
func _ceiling_crystals() -> void:
	var groups := {}
	for z in range(-330, 331, 11):
		for x in range(-330, 331, 11):
			var p := Vector2(x, z) + Vector2(SurfaceMap.hash01(x, z, 901), SurfaceMap.hash01(x, z, 903)) * 8.0
			if SurfaceMap.hash01(x, z, 905) < 0.86 or not cavern.inside(p) or cavern.is_pillar(p): continue
			var roof := cavern.ceiling_at(p)
			if roof - cavern.floor_at(p) < 16.0: continue
			var kind := "surface/crystal_violet" if SurfaceMap.hash01(x, z, 907) < 0.55 else "surface/crystal_blue"
			if not groups.has(kind): groups[kind] = []
			var scale := lerpf(2.2, 4.2, SurfaceMap.hash01(x, z, 909))
			var flip := Basis(Vector3.RIGHT, PI) * Basis(Vector3.UP, SurfaceMap.hash01(x, z, 911) * TAU)
			groups[kind].append(Transform3D(flip.scaled(Vector3.ONE * scale), Vector3(p.x, roof + 0.6, p.y)))
	for kind: String in groups:
		var biome := Biomes.get_biome(Biomes.WOODS).duplicate() as BiomeDef
		biome.id = 9001 if kind.ends_with("violet") else 9002  # its own mesh cache entry
		var shine := Color(0.72, 0.5, 1.0) if kind.ends_with("violet") else Color(0.45, 0.85, 1.0)
		biome.obstacle_colors = Biomes._colors(Color(0.32, 0.3, 0.38), Color(0.2, 0.19, 0.25), shine.darkened(0.3), Color(0.3, 0.26, 0.3), shine, shine.darkened(0.5), shine)
		var prefab := ObstacleLibrary.get_prefab(kind)
		var meshes := prefab.meshes_for(biome)
		var local := Transform3D(Basis.from_scale(Vector3.ONE * prefab.voxel_size), prefab.mesh_offset())
		for glow in 2:
			if meshes[glow] == null: continue
			add_child(SurfaceFlora._multi(meshes[glow], groups[kind], local, VoxModel.glow_material() if glow else VoxModel.material(), 0.0, 430.0, false))


## Lanterns hung on ropes along the bridges, every LANTERN_EVERY metres.
func _hanging_lanterns() -> void:
	const LANTERN_EVERY := 24.0
	var n := 0
	for route: Array in cavern.routes:
		var walked := LANTERN_EVERY * 0.5
		for k in range(1, route.size()):
			var a: Vector3 = route[k - 1]
			var b: Vector3 = route[k]
			walked += a.distance_to(b)
			if walked < LANTERN_EVERY: continue
			walked = 0.0
			var flat := Vector2(b.x, b.z)
			if cavern.rails_skip(flat) or flat.length() > 425.0: continue
			var dir := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
			var side := Vector3(-dir.z, 0, dir.x) * (1.0 if n % 2 == 0 else -1.0)
			var foot := b + side * (MountainCavern.WIDTH * 0.5 + 0.125)
			_beam(foot - Vector3.UP * 0.25, foot + Vector3.UP * 2.3, 0.25)
			_beam(foot + Vector3.UP * 2.2, foot + Vector3.UP * 2.2 + side * 0.7, 0.18)
			var lamp := WorldProps.lantern(true, n % 2 == 0)
			lamp.position = foot + side * 0.65 + Vector3.UP * 1.45
			add_child(lamp)
			n += 1


## The lake's own light (caustic veins) and a low mist over it.
func _lake_light() -> void:
	for layer in 2:
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * 760.0
		plane.subdivide_width = 8
		plane.subdivide_depth = 8
		var mi := MeshInstance3D.new()
		mi.mesh = plane
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/cave_water_glow.gdshader")
		mat.set_shader_parameter("mist", float(layer))
		mi.material_override = mat
		mi.position = Vector3(0, MountainCavern.WATER + (0.06 if layer == 0 else 1.6), 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## Daylight falling through cracks in the vault onto the lake.
func _light_shafts() -> void:
	var made := 0
	for i in 12:
		if made >= 4: break
		var p := Vector2.from_angle(TAU * i / 12.0 + 0.9) * (90.0 + 160.0 * SurfaceMap.hash01(i, 1, 921))
		if not cavern.inside(p) or _near_route(p, 10.0) or cavern.is_pillar(p): continue
		var roof := cavern.ceiling_at(p)
		var length := roof - MountainCavern.WATER
		if length < 25.0: continue
		var tube := CylinderMesh.new()
		tube.top_radius = 2.4
		tube.bottom_radius = 5.5
		tube.height = length
		tube.cap_top = false
		tube.cap_bottom = false
		tube.radial_segments = 20
		var mi := MeshInstance3D.new()
		mi.mesh = tube
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/light_shaft.gdshader")
		mi.material_override = mat
		mi.position = Vector3(p.x, MountainCavern.WATER + length * 0.5, p.y)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 480.0
		add_child(mi)
		var spot := SpotLight3D.new()
		spot.position = Vector3(p.x, roof - 1.0, p.y)
		spot.rotation_degrees = Vector3(-90, 0, 0)
		spot.spot_range = length + 6.0
		spot.spot_angle = 12.0
		spot.light_energy = 3.0
		spot.light_color = Color(1.0, 0.94, 0.8)
		spot.shadow_enabled = false
		add_child(spot)
		made += 1


## Fireflies and drifting light motes over the lake.
func _motes() -> void:
	var p := GPUParticles3D.new()
	p.amount = int(900 * SpellFX.quality())
	p.lifetime = 12.0
	p.preprocess = 12.0
	p.position = Vector3(0, MountainCavern.WATER + 10.0, 0)
	p.visibility_aabb = AABB(Vector3(-360, -12, -360), Vector3(720, 40, 720))
	p.visibility_range_end = 460.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(330, 9, 330)
	pm.gravity = Vector3.ZERO
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.5
	pm.spread = 180.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.0
	pm.turbulence_noise_scale = 8.0
	var g := Gradient.new()
	g.set_color(0, Color(0.4, 0.95, 1.0, 0.0))
	g.add_point(0.2, Color(0.5, 1.0, 0.95, 1.0))
	g.add_point(0.6, Color(1.0, 0.85, 0.45, 1.0))
	g.set_color(g.get_point_count() - 1, Color(1.0, 0.8, 0.4, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = g
	pm.color_ramp = ramp
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.18)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(2.0, 2.0, 2.0)
	quad.material = m
	p.draw_pass_1 = quad
	add_child(p)


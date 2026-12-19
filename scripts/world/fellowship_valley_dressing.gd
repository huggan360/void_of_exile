extends Node3D
## Batched voxel furniture. The layout supplies collision on both builds.
var _world: FellowshipValleyWorld
var _boxes := {}


func build(world: FellowshipValleyWorld) -> void:
	_world = world
	world.queue_load_step(_furniture)
	world.queue_load_step(_water)
	world.queue_load_step(_flush)


func _box(at: Transform3D, size: Vector3, color: String) -> void:
	if not _boxes.has(color): _boxes[color] = []
	_boxes[color].append(at * Transform3D(Basis.from_scale(size), Vector3(0, size.y * 0.5, 0)))


func _detail(frame: Transform3D, at: Vector3, size: Vector3, color: String) -> void:
	_box(frame * Transform3D(Basis(), at), size, color)


func _furniture() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Player.OBSTACLE_LAYER
	body.collision_mask = 0
	add_child(body)
	for entry: Dictionary in FellowshipValleyWorld._furniture:
		var frame: Transform3D = entry.xform
		var size: Vector3 = entry.size
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collider.shape = shape
		collider.transform = frame * Transform3D(Basis(), Vector3.UP * size.y * 0.5)
		body.add_child(collider)
		match entry.kind:
			"border":
				_box(frame, size, "77816a")
				_detail(frame, Vector3(0, size.y, 0), Vector3(size.x, 0.15, size.z), "9ca587")
			"marker":
				if FileAccess.file_exists("res://props/fellowship/plot_marker/rig.json"):
					var marker := VillageHouse.new().setup({asset = "res://props/fellowship/plot_marker", pos = frame.origin,
						yaw = frame.basis.get_euler().y, solid_size = Vector3.ZERO})
					add_child(marker)
				else:
					_box(frame, size, "8d9281")
					_detail(frame, Vector3(0, 1.6, 0), Vector3(0.9, 0.18, 0.9), "bbc2a6")
					_detail(frame, Vector3(0, 1.8, 0), Vector3(0.35, 0.35, 0.35), "ffda8b")
			"rail":
				var along_x: bool = size.x > size.z
				var length := maxf(size.x, size.z)
				for h in [0.4, 0.95]:
					_detail(frame, Vector3.UP * h, Vector3(size.x, 0.15, size.z), "a88658")
				for i in range(ceili(length / 2.0) + 1):
					var v := -length * 0.5 + length * i / ceili(length / 2.0)
					_detail(frame, Vector3(v if along_x else 0, 0, 0 if along_x else v), Vector3(0.3, 1.25, 0.3), "785d3e")
			"bench":
				for x in [-1.1, 1.1]: _detail(frame, Vector3(x, 0, 0), Vector3(0.35, 0.5, 0.7), "68745e")
				_detail(frame, Vector3(0, 0.5, 0), Vector3(3, 0.2, 0.9), "b18b5d")
				_detail(frame, Vector3(0, 0.7, -0.35), Vector3(3, 0.4, 0.18), "b18b5d")
			"notice":
				for x in [-1.25, 1.25]: _detail(frame, Vector3(x, 0, 0), Vector3(0.3, 2.6, 0.3), "785d3e")
				_detail(frame, Vector3(0, 1.3, 0), Vector3(3.2, 1.3, 0.25), "a88658")
				_detail(frame, Vector3(0, 2.6, 0), Vector3(3.6, 0.25, 0.8), "68745e")
				var sign := SignBoard.make("Valley Green", "plank", "", Color.TRANSPARENT, 0.55)
				sign.transform = frame * Transform3D(Basis(), Vector3(0, 2.2, 0.18))
				add_child(sign)
				for x in [-0.8, 0.0, 0.8]: _detail(frame, Vector3(x, 1.5, 0.15), Vector3(0.45, 0.55, 0.04), "e4d7b4")
			"lantern":
				var lamp := VillageHouse.new().setup({asset = "res://props/pets/lantern_post", pos = frame.origin,
					yaw = 0.0, solid_size = Vector3.ZERO})
				add_child(lamp)
				var light := _world._add_light(frame.origin + Vector3.UP * 2.5, Color("ffda94"), 0.8, 8)
				light.shadow_enabled = false
	# Low stone beds sit on the square, far from its arrival and gate lanes.
	for p in [Vector3(-12, 0.75, -1), Vector3(12, 0.75, 0), Vector3(-5, 0.75, -13), Vector3(5, 0.75, -13)]:
		for side in [-1, 1]:
			_box(Transform3D(Basis(), p + Vector3(side * 1.4, 0, 0)), Vector3(0.25, 0.25, 2.8), "9ca587")
			_box(Transform3D(Basis(), p + Vector3(0, 0, side * 1.4)), Vector3(2.8, 0.25, 0.25), "9ca587")
		_box(Transform3D(Basis(), p), Vector3(2.5, 0.1, 2.5), "66513a")


## The sea in 2 m cells out to SEA_NEAR, then four wide quads to SEA_FAR.
const SEA_NEAR := 172
const SEA_FAR := 8000.0
const STILL := Color(0.5, 0.5, 0.0)


func _water() -> void:
	# One water mesh, one material: the river and pond in half metres, wet to
	# their dug banks (no ring of bare riverbed), the sea round the island in
	# 2 m cells. Every 2 m cell belongs to one or the other, so nothing overlaps.
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := FellowshipValleyWorld.WATER_LEVEL
	var n := SEA_NEAR / 2
	for cz in range(-n, n):
		for cx in range(-n, n):
			var x0 := cx * 2.0
			var z0 := cz * 2.0
			var centre := Vector2(x0 + 1.0, z0 + 1.0)
			if FellowshipValleyWorld.river_distance(centre) < 9.0 and FellowshipValleyWorld.coast_depth(centre.x, centre.y) > 2.0:
				for sz in 4:
					for sx in 4:
						_river_cell(mesh, x0 + sx * 0.5, z0 + sz * 0.5, y)
				continue
			var wet := false
			for o: Vector2 in [Vector2(0, 0), Vector2(2, 0), Vector2(0, 2), Vector2(2, 2), Vector2(1, 1)]:
				if _world.ground_height(x0 + o.x, z0 + o.y) < y - 0.02:
					wet = true
					break
			if not wet: continue
			mesh.set_color(STILL)
			_quad(mesh, Vector3(x0, y, z0), Vector3(x0 + 2, y, z0), Vector3(x0 + 2, y, z0 + 2), Vector3(x0, y, z0 + 2))
	# Open sea out to the horizon round the near square.
	var a := float(SEA_NEAR)
	var f := SEA_FAR
	mesh.set_color(STILL)
	for r: Rect2 in [Rect2(-f, -f, f * 2, f - a), Rect2(-f, a, f * 2, f - a), Rect2(-f, -a, f - a, a * 2), Rect2(a, -a, f - a, a * 2)]:
		_quad(mesh, Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y),
			Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y))
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = mesh.commit()
	water.material_override = SurfaceWater.material()
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.extra_cull_margin = 16.0
	add_child(water)


## A half metre of river or pond, if its ground (or a neighbour's) lies under
## the water line; the river's own line counts too (under a bridge the
## "ground" is its deck).
func _river_cell(mesh: SurfaceTool, x: float, z: float, y: float) -> void:
	var wet := FellowshipValleyWorld.river_distance(Vector2(x + 0.25, z + 0.25)) <= 0.2
	for o: Vector2 in [Vector2(0.25, 0.25), Vector2(-0.25, 0.25), Vector2(0.75, 0.25), Vector2(0.25, -0.25), Vector2(0.25, 0.75)]:
		if not wet and FellowshipValleyWorld.bridge_at(x + o.x, z + o.y) < 0 and _world.ground_height(x + o.x, z + o.y) < y - 0.02: wet = true
	if not wet: return
	mesh.set_color(_current(Vector2(x + 0.25, z + 0.25)))
	_quad(mesh, Vector3(x, y, z), Vector3(x + 0.5, y, z), Vector3(x + 0.5, y, z + 0.5), Vector3(x, y, z + 0.5))


func _current(p: Vector2) -> Color:
	var distance := INF
	var flow := Vector2.ZERO
	var river := FellowshipValleyWorld.RIVER
	for i in river.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, river[i], river[i + 1])
		if p.distance_squared_to(q) < distance:
			distance = p.distance_squared_to(q)
			flow = (river[i] - river[i + 1]).normalized()  # listed from the mouth: it flows the other way
	# The current gathers as it leaves the pond and spreads out into the sea.
	var pond := ((p - FellowshipValleyWorld.POND_CENTER) / FellowshipValleyWorld.POND_RADII).length()
	var calm := smoothstep(0.5, 1.15, pond) * smoothstep(2.0, 10.0, FellowshipValleyWorld.coast_depth(p.x, p.y))
	var speed := calm * 0.3
	flow *= calm
	return Color(flow.x * 0.5 + 0.5, flow.y * 0.5 + 0.5, speed)


func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p in [a, c, b, a, d, c]:
		tool.set_normal(Vector3.UP)
		tool.set_uv(Vector2(p.x, p.z) * 0.2)
		tool.add_vertex(p)


func _flush() -> void:
	for color: String in _boxes:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = BoxMesh.new()
		mm.instance_count = _boxes[color].size()
		for i in mm.instance_count: mm.set_instance_transform(i, _boxes[color][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(color)
		mat.roughness = 0.9
		if color == "ffda8b":
			mat.emission_enabled = true
			mat.emission = Color(color)
			mat.emission_energy_multiplier = 1.5
		node.material_override = mat
		node.visibility_range_end = 330
		add_child(node)
	_boxes.clear()

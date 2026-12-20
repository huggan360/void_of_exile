class_name RaidInterior
extends Node3D
## Built rooms over the unchanged plan. Static boxes share spatial MultiMeshes;
## each moving mechanism owns a handful of batches, never one node per tooth.
const WOOD := Color("503222")
const EDGE := Color("2b2430")
const BRASS := Color("c59a46")
const IRON := Color("363c48")
const BONE := Color("d9ccb0")
const CLOTH := Color("743448")
const LEAF := Color("3e7334")
const DIRECTIONS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
var world: RaidWorld
var style := ""
var rows: Array = []
var _batches := {}
var _frame := Transform3D.IDENTITY
var _parent: Node3D
var _materials: Array[ShaderMaterial] = []
var _cube := BoxMesh.new()
var _motion: Array[Dictionary] = []
var _time := 0.0
var _used := {}
var _protected: Array[Vector3] = []
var _stone := Color("77717a")
var _roof := Color("343443")
var _height := 6.5
var _gate: Node3D
var _bookcase: Node3D

## The courtyard rectangle comes from the authored fortress plan, in plan cells.
static func outdoors(place: String, cell: Vector2i) -> bool:
	return place == "maze" or (place == "fortress" and Rect2i(16, 14, 22, 18).has_point(cell))

static func plan_position(plan: Array, cell: Vector2i) -> Vector3:
	return Vector3((cell.x - int(plan[0].length()) / 2) * 2 + 1, 1, (cell.y - plan.size() / 2) * 2 + 1)

static func is_open(plan: Array, cell: Vector2i) -> bool:
	return cell.y >= 0 and cell.y < plan.size() and cell.x >= 0 and cell.x < plan[cell.y].length() and plan[cell.y][cell.x] != "#"

## Simple continuous collision follows every blocked plan cell. No visual nodes on servers.
static func add_walls(owner_world: RaidWorld) -> void:
	var plan: Array = RaidPlans.PLANS[owner_world.site.style]
	var body := StaticBody3D.new()
	body.name = "RaidWalls"
	body.collision_layer = Player.TERRAIN_LAYER
	body.collision_mask = 0
	owner_world.add_child(body)
	for z in plan.size():
		var x := 0
		while x < plan[z].length():
			if is_open(plan, Vector2i(x, z)):
				x += 1
				continue
			var start := x
			while x < plan[z].length() and not is_open(plan, Vector2i(x, z)): x += 1
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3((x - start) * 2, 9, 2)
			shape.shape = box
			shape.position = plan_position(plan, Vector2i(start, z)) + Vector3(x - start - 1, 4.5, 0)
			body.add_child(shape)

func build(raid: RaidWorld) -> void:
	world = raid
	style = str(world.site.style)
	rows = RaidPlans.PLANS[style]
	_parent = self
	_cube.size = Vector3.ONE
	for mode in 3:
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/raid_interior.gdshader")
		mat.set_shader_parameter("glow", 1.2 if mode == 1 else 0.0)
		mat.set_shader_parameter("leaves", mode == 2)
		_materials.append(mat)
	match style:
		"manor": _stone = Color("b4a58c"); _roof = Color("3e4354")
		"fortress": _stone = Color("78818b"); _roof = Color("414e65")
		"catacombs": _stone = Color("57565f"); _roof = Color("393944")
		"observatory": _stone = Color("9b91b0"); _roof = Color("49365f"); _height = 8.0
	for key: String in world.layout.spots:
		for at: Vector3 in world.layout.spots[key]: _protected.append(at)
	_protected.append(world.layout.spawn)
	_protected.append(world.layout.spawn + Vector3(0, 0, 4))
	_architecture()
	_rooms()
	_landmarks()
	_flush()
	set_process(not _motion.is_empty())

## Batches are separated into 16 m tiles so distant rooms can be culled.
func _box(at: Vector3, size: Vector3, color: Color, mode := 0, yaw := 0.0) -> void:
	var transform := _frame * Transform3D(Basis(Vector3.UP, yaw).scaled(size), at)
	var tile := Vector2i(floori(transform.origin.x / 16), floori(transform.origin.z / 16))
	var key := "%d:%d:%d:%d" % [_parent.get_instance_id(), tile.x, tile.y, mode]
	if not _batches.has(key): _batches[key] = {parent = _parent, mode = mode, poses = [], colors = []}
	_batches[key].poses.append(transform)
	_batches[key].colors.append(color)

func _flush() -> void:
	for batch: Dictionary in _batches.values():
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.mesh = _cube
		multi.instance_count = batch.poses.size()
		for i in multi.instance_count:
			multi.set_instance_transform(i, batch.poses[i])
			multi.set_instance_color(i, batch.colors[i])
		var mesh := MultiMeshInstance3D.new()
		mesh.multimesh = multi
		mesh.material_override = _materials[batch.mode]
		batch.parent.add_child(mesh)
	_batches.clear()

func _at(cell: Vector2i) -> Vector3:
	return plan_position(rows, cell)

func _architecture() -> void:
	for z in rows.size():
		for x in rows[z].length():
			var cell := Vector2i(x, z)
			var at := _at(cell)
			var ceiling := _ceiling_at(cell)
			if is_open(rows, cell):
				if not outdoors(style, cell):
					_box(at + Vector3(0, ceiling, 0), Vector3(2.04, 0.55, 2.04), _roof)
					if style == "fortress": _box(at + Vector3(0, ceiling + 0.33, 0), Vector3(2, 0.15, 2), Color("d7e3ed"))
					if z % 3 == 0: _box(at + Vector3(0, ceiling - 0.42, 0), Vector3(2.04, 0.32, 0.28), WOOD if style == "manor" else EDGE)
				elif style == "fortress":
					_box(at + Vector3(0, 0.025, 0), Vector3(2, 0.04, 2), Color("cbdce8") if (x + z) % 4 else Color("9aaebb"))
				# Short cross-sections identify corridor arches without closing a room.
				if z % 5 == 0 and not is_open(rows, cell + Vector2i.LEFT):
					var width := 1
					while width < 4 and is_open(rows, cell + Vector2i(width, 0)): width += 1
					if width < 4 and is_open(rows, cell + Vector2i.DOWN) and is_open(rows, cell + Vector2i.UP):
						_arch(at + Vector3(width - 1, 0, 0), width * 2.0, 0)
				if x % 5 == 0 and not is_open(rows, cell + Vector2i.UP):
					var width := 1
					while width < 4 and is_open(rows, cell + Vector2i(0, width)): width += 1
					if width < 4 and is_open(rows, cell + Vector2i.LEFT) and is_open(rows, cell + Vector2i.RIGHT):
						_arch(at + Vector3(0, 0, width - 1), width * 2.0, PI * 0.5)
				continue
			var faces: Array[Vector2i] = []
			for dir: Vector2i in DIRECTIONS:
				if is_open(rows, cell + dir): faces.append(dir)
			if faces.is_empty(): continue
			if style == "maze":
				_hedge(at, x + z * 31)
				continue
			# A framed window is a real gap, with a solid sill below it.
			var window: bool = faces.size() == 1 and (x + z) % 5 == 0 and style != "catacombs"
			if window:
				var dir := faces[0]
				_frame = Transform3D(Basis(Vector3.UP, PI * 0.5 if dir.x != 0 else 0.0), at)
				_box(Vector3(0, 0.7, 0), Vector3(2, 1.4, 2), _stone)
				_box(Vector3(0, (ceiling + 4.6) * 0.5, 0), Vector3(2, ceiling - 4.6, 2), _stone)
				for side in [-0.88, 0.88]: _box(Vector3(side, 3.0, 0), Vector3(0.24, 3.2, 2), _stone)
				_box(Vector3(0, 3.0, 0), Vector3(0.09, 3.2, 0.14), BRASS if style == "observatory" else WOOD)
				_box(Vector3(0, 3.2, 0), Vector3(1.7, 0.09, 0.14), WOOD)
				if style == "observatory": _box(Vector3(0, 3.0, -0.5), Vector3(1.5, 2.7, 0.06), Color("69449c"), 1)
				if style == "manor": _ivy(Vector3(0.7, 1.4, 1.08))
				_frame = Transform3D.IDENTITY
			else:
				# Courses and recessed mortar give the walls a built silhouette.
				for course in ceili(ceiling / 0.5):
					_box(at + Vector3(0, course * 0.5 + 0.25, 0), Vector3(1.98, 0.48, 1.98), _stone.lightened(0.035 if (x + z + course) % 3 == 0 else 0.0))
			_box(at + Vector3(0, 0.2, 0), Vector3(2.12, 0.4, 2.12), EDGE)
			_box(at + Vector3(0, ceiling, 0), Vector3(2.12, 0.25, 2.12), _roof)
			for dir: Vector2i in faces:
				if style == "manor" and (x + z) % 2 == 0:
					_box(at + Vector3(dir.x, 2.6, dir.y), Vector3(0.22, 5.2, 0.22), WOOD)
				if style == "catacombs" and (x + z) % 2 == 0:
					_frame = Transform3D(Basis(Vector3.UP, atan2(float(dir.x), float(dir.y))), at + Vector3(dir.x, 0, dir.y))
					_niche()
					_frame = Transform3D.IDENTITY

## Side walls rise to their local roof course, including the observatory dome.
func _ceiling_at(cell: Vector2i) -> float:
	if style == "observatory":
		var at := _at(cell)
		return _height + maxf(0, 6.0 - Vector2(at.x, at.z).length() * 0.12)
	if style == "manor" or style == "fortress":
		return _height + float(3 - absi(posmod(cell.x, 6) - 3)) * 0.28
	return _height


func _arch(at: Vector3, width: float, yaw: float) -> void:
	var save := _frame
	_frame = Transform3D(Basis(Vector3.UP, yaw), at)
	for side in [-1, 1]:
		_box(Vector3(side * (width * 0.5 + 0.05), 1.8, 0), Vector3(0.18, 3.6, 0.55), _stone)
		for step in 3:
			_box(Vector3(side * (width * 0.5 - step * 0.17), 3.0 + step * 0.2, 0), Vector3(0.35, 0.25, 0.6), _stone)
	_box(Vector3(0, 3.7, 0), Vector3(width + 0.4, 0.35, 0.65), WOOD if style == "manor" else _stone)
	# Doors rest against the jamb, leaving the authored opening clear.
	if style == "manor":
		_box(Vector3(-width * 0.5 + 0.12, 1.25, 0.65), Vector3(0.16, 2.5, 1.3), WOOD)
		for y in [0.35, 1.9]: _box(Vector3(-width * 0.5 + 0.22, y, 0.65), Vector3(0.05, 0.1, 1.3), IRON)
	_frame = save

func _hedge(at: Vector3, seed_value: int) -> void:
	_box(at + Vector3(0, 1.65, 0), Vector3(1.9, 3.3, 1.9), Color("25462b"), 2)
	for y in 7:
		for face in 4:
			var a := face * PI * 0.5
			for k in 3:
				var p := Vector3((k - 1) * 0.6, y * 0.48 + 0.3, 0.94).rotated(Vector3.UP, a)
				_box(at + p, Vector3(0.63, 0.55, 0.4), LEAF.lightened(float(posmod(seed_value + y + k, 4)) * 0.035), 2, a)
	for k in 4: _box(at + Vector3((k % 2 - 0.5) * 0.95, 3.4, (k / 2 - 0.5) * 0.95), Vector3(1.0, 0.35, 1.0), LEAF, 2)

func _ivy(at: Vector3) -> void:
	for i in 12:
		_box(at + Vector3(sin(i * 1.8) * 0.16, i * 0.22, 0), Vector3(0.14, 0.3, 0.14), Color("35482c"))
		_box(at + Vector3(sin(i * 1.8) * 0.16 + (0.17 if i % 2 else -0.17), i * 0.22, 0.08), Vector3(0.35, 0.22, 0.16), LEAF, 2)

## Keep all interactive spots and the main room axes clear of furniture.
func _space(at: Vector3, half: Vector2) -> bool:
	for p in _protected:
		if absf(p.x - at.x) < half.x + 2.2 and absf(p.z - at.z) < half.y + 2.2: return false
	for z in range(floori(at.z - half.y), ceili(at.z + half.y) + 1):
		for x in range(floori(at.x - half.x), ceili(at.x + half.x) + 1):
			if not world.layout.open(x, z) or _used.has(Vector2i(x, z)): return false
	return true

func _reserve(at: Vector3, half: Vector2) -> void:
	for z in range(floori(at.z - half.y), ceili(at.z + half.y) + 1):
		for x in range(floori(at.x - half.x), ceili(at.x + half.x) + 1): _used[Vector2i(x, z)] = true

func _rooms() -> void:
	# Use wall-facing anchors with a clear 4 m apron, excluding narrow corridors.
	for z in range(1, rows.size() - 1):
		for x in range(1, rows[z].length() - 1):
			var cell := Vector2i(x, z)
			if not is_open(rows, cell) or (x + z) % 3 != 0: continue
			for dir: Vector2i in DIRECTIONS:
				if is_open(rows, cell + dir) or not is_open(rows, cell - dir * 2): continue
				var at := _at(cell) + Vector3(dir.x, 0, dir.y) * 0.3
				var half := Vector2(1.8, 0.7) if dir.x == 0 else Vector2(0.7, 1.8)
				if not _space(at, half): continue
				_reserve(at, half)
				_frame = Transform3D(Basis(Vector3.UP, atan2(float(-dir.x), float(-dir.y))), at)
				match style:
					"manor": _manor_room(x, z)
					"fortress": _fortress_room(x, z)
					"catacombs": _crypt_room(x + z)
					"observatory": _study(x + z)
					"maze": _ruin(x + z)
				_frame = Transform3D.IDENTITY
				break

func _table(at: Vector3, length := 3.0) -> void:
	_box(at + Vector3(0, 0.95, 0), Vector3(length, 0.18, 1.1), WOOD)
	for x in [-length * 0.4, length * 0.4]:
		for z in [-0.4, 0.4]: _box(at + Vector3(x, 0.45, z), Vector3(0.16, 0.9, 0.16), WOOD)

func _candle(at: Vector3, green := false) -> void:
	_box(at, Vector3(0.25, 0.08, 0.25), BRASS)
	_box(at + Vector3(0, 0.23, 0), Vector3(0.12, 0.42, 0.12), BONE)
	_box(at + Vector3(0, 0.48, 0), Vector3(0.09, 0.15, 0.09), Color("b6ef93") if green else Color("ffc56a"), 1)

func _shelf(at: Vector3, height := 4.8) -> void:
	_box(at + Vector3(0, height * 0.5, -0.32), Vector3(3.2, height, 0.14), WOOD.darkened(0.3))
	for x in [-1.6, 1.6]: _box(at + Vector3(x, height * 0.5, 0), Vector3(0.16, height, 0.75), WOOD)
	for level in int(height / 0.6):
		_box(at + Vector3(0, level * 0.6, 0), Vector3(3.3, 0.12, 0.8), WOOD)
		for i in 12:
			var colors := [Color("884641"), Color("436f65"), Color("465378"), Color("b89651")]
			var h := 0.32 + float((i + level) % 3) * 0.06
			_box(at + Vector3(-1.35 + i * 0.245, level * 0.6 + h * 0.5 + 0.06, 0.03), Vector3(0.18, h, 0.45), colors[(i + level) % 4])
			_box(at + Vector3(-1.35 + i * 0.245, level * 0.6 + 0.16, 0.262), Vector3(0.16, 0.035, 0.02), BRASS)

func _ladder(at: Vector3, height := 4.2) -> void:
	for x in [-0.36, 0.36]: _box(at + Vector3(x, height * 0.5, 0), Vector3(0.12, height, 0.15), WOOD)
	for i in int(height / 0.35): _box(at + Vector3(0, i * 0.35 + 0.2, 0), Vector3(0.8, 0.1, 0.18), BRASS)

func _bed(at: Vector3, bunk := false) -> void:
	for level in (2 if bunk else 1):
		var y := level * 1.35
		_box(at + Vector3(0, y + 0.45, 0), Vector3(2.9, 0.22, 1.3), WOOD)
		_box(at + Vector3(0, y + 0.65, 0), Vector3(2.65, 0.22, 1.15), BONE)
		_box(at + Vector3(0.35, y + 0.8, 0), Vector3(1.9, 0.12, 1.2), CLOTH)
		_box(at + Vector3(-0.95, y + 0.85, 0), Vector3(0.45, 0.2, 0.9), Color("e9dfc5"))
	for x in [-1.4, 1.4]:
		for z in [-0.6, 0.6]: _box(at + Vector3(x, 1.3 if bunk else 0.6, z), Vector3(0.14, 2.6 if bunk else 1.2, 0.14), WOOD)

func _manor_room(x: int, z: int) -> void:
	if z < 17:
		_bed(Vector3.ZERO)
		_box(Vector3(1.45, 0.4, 0.7), Vector3(0.55, 0.65, 0.6), WOOD)
		_candle(Vector3(1.45, 0.76, 0.7))
	elif x < 16:
		_shelf(Vector3.ZERO)
		_ladder(Vector3(0.7, 0, 0.5))
		_box(Vector3(0, 4.7, 0.6), Vector3(3.5, 0.08, 0.08), BRASS)
	else:
		_table(Vector3.ZERO)
		for i in 4:
			_box(Vector3(-1.0 + i * 0.65, 1.09, 0), Vector3(0.4, 0.05, 0.4), BONE)
			_box(Vector3(-1.0 + i * 0.65, 1.23, -0.35), Vector3(0.13, 0.24, 0.13), BRASS)
		_candle(Vector3(0, 1.1, 0.25))

func _fortress_room(x: int, z: int) -> void:
	if Rect2i(16, 14, 22, 18).has_point(Vector2i(x, z)): return
	if x < 16 and z > 14 and z < 32:
		_bed(Vector3.ZERO, true)
	elif x > 38 and z > 14 and z < 32:
		_box(Vector3(0, 0.1, 0), Vector3(2.6, 0.18, 1), Color("a99850"))
		for i in 8: _box(Vector3(-1.5 + i * 0.42, 1.5, 0.65), Vector3(0.07, 3, 0.07), IRON)
		for y in [0.3, 2.6]: _box(Vector3(0, y, 0.65), Vector3(3.2, 0.12, 0.12), IRON)
	else:
		_box(Vector3(0, 1.1, -0.2), Vector3(3.0, 0.2, 0.35), WOOD)
		for i in 6:
			_box(Vector3(-1.2 + i * 0.48, 1.2, 0), Vector3(0.08, 2.4, 0.08), WOOD)
			_box(Vector3(-1.2 + i * 0.48, 2.45, 0), Vector3(0.25, 0.35, 0.12), Color("b1bac6"), 0, PI * 0.25)
		_barrel(Vector3(1.25, 0, 0.4))

func _skull(at: Vector3, scale_value := 1.0) -> void:
	_box(at, Vector3(0.34, 0.31, 0.28) * scale_value, BONE)
	_box(at + Vector3(0, -0.18, 0.04) * scale_value, Vector3(0.23, 0.12, 0.23) * scale_value, BONE)
	for x in [-0.09, 0.09]: _box(at + Vector3(x, 0.02, 0.147) * scale_value, Vector3(0.09, 0.1, 0.02) * scale_value, EDGE)

func _niche() -> void:
	_box(Vector3(0, 1.5, 0.025), Vector3(1.7, 2.6, 0.08), EDGE)
	for y in [0.4, 1.3, 2.2]:
		_box(Vector3(0, y, 0.18), Vector3(1.8, 0.15, 0.5), _stone)
		for x in [-0.55, 0.0, 0.55]: _skull(Vector3(x, y + 0.35, 0.3))
	for x in [-0.9, 0.9]: _box(Vector3(x, 1.6, 0.18), Vector3(0.16, 2.7, 0.5), _stone)

func _crypt_room(seed_value: int) -> void:
	if seed_value % 2:
		_box(Vector3(0, 0.3, 0), Vector3(3.1, 0.6, 1.3), _stone)
		_box(Vector3(0, 0.65, 0), Vector3(2.7, 0.12, 0.95), EDGE)
		_box(Vector3(0.3, 0.9, -0.5), Vector3(3.2, 0.25, 0.65), _stone)
		_skull(Vector3(-0.9, 0.85, 0.1))
		for i in 5: _box(Vector3(-0.4 + i * 0.35, 0.8, 0), Vector3(0.13, 0.12, 0.6), BONE)
		_box(Vector3(0.5, 0.85, 0.4), Vector3(0.8, 0.08, 0.7), CLOTH)
	else:
		_table(Vector3.ZERO)
		for i in 6: _box(Vector3(-1.1 + i * 0.35, 1.1, 0), Vector3(0.13, 0.12, 0.7), BONE)
		_skull(Vector3(1.15, 1.25, 0))
	_candle(Vector3(-1.4, 1.1, 0), true)
	_urn(Vector3(1.45, 0, 0.4))

func _study(seed_value: int) -> void:
	_table(Vector3.ZERO)
	_box(Vector3(0, 1.08, 0), Vector3(2.1, 0.045, 0.85), Color("cabc9d"))
	for i in 9:
		var a := i * 2.4 + seed_value
		_box(Vector3(sin(a) * 0.85, 1.115, cos(a) * 0.3), Vector3(0.07, 0.02, 0.07), BRASS)
	_candle(Vector3(1.25, 1.1, 0))
	# Diagram-only wall chart with concentric orbital marks.
	_box(Vector3(0, 2.4, -0.45), Vector3(2.8, 1.8, 0.1), Color("302d57"))
	for i in 24:
		var a := i * TAU / 24
		_box(Vector3(cos(a), 2.4 + sin(a) * 0.65, -0.38), Vector3(0.12, 0.045, 0.025), BRASS, 0)
	_telescope(Vector3(-1.0, 0, 0.5))

func _telescope(at: Vector3) -> void:
	for i in 3:
		var a := i * TAU / 3
		_box(at + Vector3(sin(a) * 0.3, 0.65, cos(a) * 0.3), Vector3(0.12, 1.3, 0.12), WOOD)
	_box(at + Vector3(0, 1.6, 0), Vector3(0.45, 0.45, 1.6), BRASS)
	for z in [-0.7, 0.7]: _box(at + Vector3(0, 1.6, z), Vector3(0.55, 0.55, 0.13), IRON)
	_box(at + Vector3(0, 1.6, 0.78), Vector3(0.36, 0.36, 0.03), Color("85c1dc"), 1)

func _ruin(seed_value: int) -> void:
	_box(Vector3(0, 0.2, 0), Vector3(2.9, 0.4, 1.2), _stone)
	if seed_value % 2:
		_owl(Vector3(0, 0.4, 0))
	else:
		for y in 6: _box(Vector3(-0.8, y * 0.38 + 0.5, 0), Vector3(0.7, 0.36, 0.7), _stone)
		_ivy(Vector3(-0.6, 0.5, 0.4))
		_box(Vector3(0.8, 0.55, 0), Vector3(1.1, 0.4, 0.7), _stone, 0, 0.3)

func _owl(at: Vector3) -> void:
	_box(at + Vector3(0, 0.6, 0), Vector3(0.85, 1.2, 0.65), _stone)
	_box(at + Vector3(0, 1.4, 0), Vector3(1.2, 0.65, 0.75), _stone)
	for x in [-0.32, 0.32]:
		_box(at + Vector3(x, 1.45, 0.42), Vector3(0.44, 0.44, 0.15), BRASS, 1)
		_box(at + Vector3(x, 1.45, 0.51), Vector3(0.18, 0.22, 0.06), EDGE)
		_box(at + Vector3(x * 1.65, 0.7, 0), Vector3(0.2, 0.9, 0.7), _stone)
	_box(at + Vector3(0, 1.1, 0.5), Vector3(0.17, 0.3, 0.25), BRASS)

## Major features are anchored to authored rooms, with loot and exit aprons retained.
func _landmarks() -> void:
	var hoard: Vector3 = world.layout.spots.hoard[0]
	match style:
		"observatory":
			_clock_room(hoard)
		"manor":
			# The great hall's long table, to one side of the main north-south aisle.
			var dining := _at(Vector2i(29, 22))
			if _space(dining, Vector2(1.0, 4.5)):
				_frame = Transform3D(Basis(Vector3.UP, PI * 0.5), dining)
				_table(Vector3.ZERO, 8.0)
				_box(Vector3(0, 1.06, 0), Vector3(7.7, 0.035, 0.45), CLOTH)
				for i in 8:
					for side in [-1, 1]:
						var at := Vector3(-3.3 + i * 0.94, 1.08, side * 0.38)
						_box(at, Vector3(0.35, 0.04, 0.3), BONE)
						_box(at + Vector3(0.2, 0.13, 0), Vector3(0.13, 0.24, 0.13), BRASS)
						_box(Vector3(at.x, 0.5, side * 1.0), Vector3(0.55, 0.15, 0.5), WOOD)
						_box(Vector3(at.x, 0.85, side * 1.2), Vector3(0.55, 1.2, 0.12), WOOD)
				for x in [-2.4, 0, 2.4]: _candle(Vector3(x, 1.1, 0))
				_frame = Transform3D.IDENTITY
			# A pivoting bookcase at the vault mouth, open far enough for passage.
			_bookcase = _moving(_at(Vector2i(23, 4)) + Vector3(-0.9, 0, 0), "bookcase", 0.0)
			_shelf(Vector3(1.6, 0, 0), 3.2)
			_end_moving()
			_arch(_at(Vector2i(24, 4)), 4.0, 0.0)
		"fortress":
			var gate_at := _at(Vector2i(26, 4)) + Vector3(1, 0, 0)
			_arch(gate_at, 4.0, 0.0)
			_gate = _moving(gate_at + Vector3(0, 3.0, 0), "gate", 0.0)
			for i in 9: _box(Vector3(-1.8 + i * 0.45, 1.1, 0), Vector3(0.12, 2.2, 0.15), IRON)
			for y in [0.2, 1.2, 2.1]: _box(Vector3(0, y, 0), Vector3(4, 0.18, 0.22), IRON)
			_end_moving()
			_gear(gate_at + Vector3(2.5, 1.1, 0), 12, 0.3, true)
			_motion.back().kind = "winch"
			for cell: Vector2i in [Vector2i(6, 6), Vector2i(47, 6), Vector2i(6, 37), Vector2i(47, 37)]:
				var at := _at(cell)
				# Tower decks and merlons are visibly carried by four masonry piers.
				for x in [-3.5, 3.5]:
					for z in [-3.5, 3.5]:
						_box(at + Vector3(x, 3.0, z), Vector3(0.6, 6, 0.6), _stone)
						_box(at + Vector3(x, 7.0, z), Vector3(1.0, 1.2, 1.0), _stone)
				_box(at + Vector3(0, 6.2, 0), Vector3(8, 0.4, 8), _roof)
				_frame.origin = at + Vector3(0, 6.5, 0)
				_brazier()
				_frame = Transform3D.IDENTITY
			for side in [-1, 1]:
				_frame.origin = _at(Vector2i(27 + side * 7, 22))
				_brazier()
				_frame = Transform3D.IDENTITY
		"catacombs":
			var center := _at(Vector2i(28, 19))
			_box(center + Vector3(0, 5.7, 0), Vector3(26, 0.45, 0.5), WOOD)
			for x in [-12.5, 12.5]: _box(center + Vector3(x, 2.8, 0), Vector3(0.65, 5.6, 0.65), _stone)
			_moving(center + Vector3(0, 5.5, 0), "sway", 0.7)
			_box(Vector3(0, -1.3, 0), Vector3(0.12, 2.6, 0.12), IRON)
			for i in 12:
				var a := i * TAU / 12
				var p := Vector3(cos(a) * 2.3, -3.1, sin(a) * 2.3)
				_box(p, Vector3(1.25, 0.18, 0.2), BONE, 0, -a - PI * 0.5)
				_skull(p + Vector3(0, -0.3, 0), 1.3)
				_candle(p + Vector3(0, 0.12, 0), true)
				_box(p * Vector3(0.5, 1, 0.5) + Vector3(0, 0.2, 0), Vector3(2.3, 0.13, 0.13), BONE, 0, -a)
			_end_moving()
		"maze":
			# A small roofed pavilion within the otherwise open treasure clearing.
			for x in [-4.5, 4.5]:
				for z in [-4.5, 4.5]:
					_box(hoard + Vector3(x, 2.7, z), Vector3(0.8, 5.4, 0.8), _stone)
					_frame.origin = hoard + Vector3(x, 0, z)
					_ivy(Vector3(0.35, 0, 0.4))
					_frame = Transform3D.IDENTITY
			for x in 5:
				for z in 5: _box(hoard + Vector3(x * 2 - 4, 5.6, z * 2 - 4), Vector3(2.05, 0.5, 2.05), _stone)
			for side in [-1, 1]:
				_frame.origin = hoard + Vector3(side * 4.5, 0, 5.0)
				_owl(Vector3.ZERO)
				_frame = Transform3D.IDENTITY
			for i in 32:
				var a := i * 2.4
				_box(hoard + Vector3(cos(a) * (2 + i % 3), 0.05, sin(a) * (2 + i % 3)), Vector3(0.18, 0.09, 0.18), BRASS)

func _brazier() -> void:
	_box(Vector3(0, 0.6, 0), Vector3(1.4, 0.2, 1.4), IRON)
	for x in [-0.5, 0.5]:
		for z in [-0.5, 0.5]: _box(Vector3(x, 0.45, z), Vector3(0.16, 0.9, 0.16), IRON)
	for i in 7: _box(Vector3(sin(i * 2.4) * 0.4, 0.8 + i * 0.06, cos(i * 2.4) * 0.4), Vector3(0.28, 0.4 + (i % 3) * 0.14, 0.28), Color("ffae47"), 1)

func _moving(at: Vector3, kind: String, speed: float, phase := 0.0) -> Node3D:
	var node := Node3D.new()
	node.name = kind.capitalize()
	node.position = at
	add_child(node)
	_motion.append({node = node, kind = kind, speed = speed, phase = phase, origin = at, base = Basis.IDENTITY})
	_parent = node
	_frame = Transform3D.IDENTITY
	return node

func _end_moving() -> void:
	_parent = self
	_frame = Transform3D.IDENTITY

## All gears use module 0.18: pitch radius = teeth * 0.09. Tangential
## speed is shared, so neighbouring gears counter-rotate at inverse tooth counts.
func _gear(at: Vector3, teeth: int, tangential_speed: float, wall := false, phase := 0.0) -> void:
	var radius := teeth * 0.09
	_moving(at, "gear", tangential_speed / radius, phase)
	if wall: _motion.back().base = Basis(Vector3.RIGHT, PI * 0.5)
	for i in teeth:
		var a := i * TAU / teeth
		_box(Vector3(cos(a), 0, sin(a)) * (radius - 0.015), Vector3(0.27, 0.3, PI * 0.18 * 0.48), BRASS, 0, -a)
	for i in teeth * 2:
		var a := i * TAU / (teeth * 2)
		_box(Vector3(cos(a), 0, sin(a)) * (radius - 0.23), Vector3(0.23, 0.27, TAU * (radius - 0.23) / (teeth * 2) * 1.05), BRASS, 0, -a)
	for i in 3: _box(Vector3.ZERO, Vector3(radius * 1.7, 0.22, 0.18), BRASS, 0, i * PI / 3)
	_box(Vector3.ZERO, Vector3(0.5, 0.45, 0.5), IRON)
	_end_moving()

func _clock_room(hoard: Vector3) -> void:
	# Floor mechanisms sit flush under the walking plane, beside the central hoard.
	var gear_at := hoard + Vector3(-7.5, 0.08, 2.5)
	_gear(gear_at, 32, 0.36)
	_gear(gear_at + Vector3(4.32, 0, 0), 16, -0.36, false, PI / 16)
	_gear(gear_at + Vector3(7.92, 0, 0), 24, 0.36)
	var center := hoard + Vector3(0, 0, -5.0)
	_box(center + Vector3(0, 0.3, 0), Vector3(2, 0.6, 2), EDGE)
	_box(center + Vector3(0, 1.5, 0), Vector3(0.55, 3, 0.55), BRASS)
	_planet(center + Vector3(0, 2.8, 0), 1.2, Color("ffc65e"), 1)
	for i in 4:
		var r := 2.3 + i * 1.0
		_moving(center + Vector3(0, 1.6 + i * 0.2, 0), "orbit", 0.11 / (1.0 + i * 0.5), i * 1.7)
		_box(Vector3(r * 0.5, 0, 0), Vector3(r, 0.13, 0.16), BRASS)
		_box(Vector3(r, 0.3, 0), Vector3(0.12, 0.6, 0.12), BRASS)
		var colors := [Color("8c63c1"), Color("62a5b7"), Color("bc6d4c"), Color("94c88e")]
		_planet(Vector3(r, 0.7, 0), 0.65 + i * 0.12, colors[i])
		for k in 32:
			var a := k * TAU / 32
			_box(Vector3(cos(a) * r, 0, sin(a) * r), Vector3(0.12, 0.1, TAU * r / 32 * 1.05), BRASS, 0, -a)
		_end_moving()
	# The north wall's clock train and its suspended pendulums.
	var wall := hoard + Vector3(-5.4, 3.0, -14)
	_gear(wall, 36, 0.28, true)
	_gear(wall + Vector3(4.86, 0, 0), 18, -0.28, true, PI / 18)
	_gear(wall + Vector3(9.0, 0, 0), 28, 0.28, true)
	for side in [-1, 1]:
		var at := hoard + Vector3(side * 10, 5.7, -9)
		_box(at, Vector3(0.7, 0.5, 1.2), EDGE)
		_moving(at, "pendulum", 0.85, side * PI)
		_box(Vector3(0, -2.0, 0), Vector3(0.12, 4, 0.12), BRASS)
		_box(Vector3(0, -4.1, 0), Vector3(0.9, 0.9, 0.45), BRASS)
		_end_moving()
	for side in [-1, 1]:
		var at := hoard + Vector3(side * 7.5, 0, -11.2)
		_box(at + Vector3(0, 3.3, 0), Vector3(0.08, 6.6, 0.08), IRON)
		_moving(at + Vector3(0, 2.5, 0), "weight", 0.3, side * PI)
		_box(Vector3.ZERO, Vector3(0.65, 1.1, 0.65), BRASS)
		_box(Vector3(0, 0.65, 0), Vector3(0.3, 0.2, 0.3), IRON)
		_end_moving()
	# An upper maintenance walk hugs the rear wall, with supporting posts and stairs.
	for i in 12:
		var at := hoard + Vector3(-11 + i * 2, 3.8, -12)
		_box(at, Vector3(2, 0.22, 1.8), WOOD)
		_box(at + Vector3(0, 0.6, 0.8), Vector3(0.1, 1.2, 0.1), BRASS)
		_box(at + Vector3(0, 1.15, 0.8), Vector3(2, 0.1, 0.1), BRASS)
		if i % 3 == 0: _box(at + Vector3(0, -1.9, 0), Vector3(0.25, 3.8, 0.25), IRON)
	for i in 12: _box(hoard + Vector3(-11, i * 0.3, -11 + (12 - i) * 0.35), Vector3(1.7, 0.3, 0.4), WOOD)

func _process(delta: float) -> void:
	_time += delta
	for motion in _motion:
		var node: Node3D = motion.node
		var phase := _time * float(motion.speed) + float(motion.phase)
		match str(motion.kind):
			"gear", "orbit": node.basis = (motion.base as Basis) * Basis(Vector3.UP, phase)
			"weight": node.position.y = float(motion.origin.y) + sin(phase) * 0.7
			"pendulum": node.rotation.z = sin(phase) * 0.28
			"sway": node.rotation.z = sin(phase) * 0.025
			"gate": node.position.y = move_toward(node.position.y, float(motion.origin.y) + (1.4 if world.woken else 0.0), delta * 0.6)
			"winch": node.basis = (motion.base as Basis) * Basis(Vector3.UP, (_gate.position.y - float(_motion[0].origin.y)) * 2.0)
			"bookcase": node.rotation.y = -1.35 + sin(_time * 0.18) * 0.08


func _barrel(at: Vector3) -> void:
	for i in 8:
		var a := i * TAU / 8
		var edge := Vector3(cos(a), 0, sin(a)) * 0.35
		_box(at + edge + Vector3(0, 0.45, 0), Vector3(0.13, 0.9, 0.3), WOOD, 0, -a)
		for y in [0.18, 0.73]: _box(at + edge + Vector3(0, y, 0), Vector3(0.16, 0.08, 0.32), IRON, 0, -a)
	_box(at + Vector3(0, 0.88, 0), Vector3(0.55, 0.08, 0.55), WOOD)

func _urn(at: Vector3) -> void:
	for i in 5:
		var width := 0.4 + sin(i * PI / 4) * 0.35
		_box(at + Vector3(0, 0.15 + i * 0.2, 0), Vector3(width, 0.2, width), Color("847863"))
	_box(at + Vector3(0, 1.08, 0), Vector3(0.45, 0.12, 0.45), BRASS)


func _planet(at: Vector3, size: float, color: Color, mode := 0) -> void:
	_box(at, Vector3.ONE * size * 0.78, color, mode)
	for axis in 3:
		var dimensions := Vector3.ONE * size * 0.55
		dimensions[axis] = size
		_box(at, dimensions, color.lightened(0.04 * axis), mode)

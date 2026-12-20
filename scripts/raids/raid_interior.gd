class_name RaidInterior
extends Node3D
## Built rooms over the unchanged plan. Static boxes share spatial MultiMeshes;
## each moving mechanism owns a handful of batches, never one node per tooth.
# The opaque shader uses instance alpha as a finish index. A single batch
# can carry stone, wood, textile and metal without another material pass.
enum Finish { STONE, TIMBER, WEAVE, METAL }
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
var _lamps: Array[Vector3] = []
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

## Fixed review views (--visit-shots): name, eye, target, roofs cut open.
static func views(place: String) -> Array:
	if place != "fortress": return [["overview", Vector3(0, 80, 95), Vector3(0, 0, 0), false]]
	return [
		["overview", Vector3(0, 78, 98), Vector3(0, 0, 4), false],
		["corner", Vector3(72, 52, 70), Vector3(0, 0, 0), false],
		["courtyard", Vector3(2, 16, 30), Vector3(0, 2, -6), false],
		["gate", Vector3(4, 9, 4), Vector3(0, 5, 26), false],
		["barracks", Vector3(-36, 26, 26), Vector3(-40, 1, 2), true],
		["jail", Vector3(42, 26, 26), Vector3(40, 1, 2), true],
		["treasury", Vector3(2, 24, -14), Vector3(1, 1, -39), true],
		["keep", Vector3(0, 24, 6), Vector3(0, 1, -22), true],
		["northwest", Vector3(-32, 26, -8), Vector3(-40, 1, -32), true],
		["south", Vector3(0, 24, 50), Vector3(0, 1, 30), true],
	]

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
	for mode in 6:
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/raid_interior.gdshader")
		mat.set_shader_parameter("glow", 0.62 if mode == 4 else (2.1 if mode in [1, 5] else 0.0))
		mat.set_shader_parameter("leaves", mode == 2)
		mat.set_shader_parameter("display_piece", mode in [3, 4])
		mat.set_shader_parameter("firefly", mode == 5)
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
	if style == "fortress":
		RaidFortress.new(self).build()  # its own walls, roofs and rooms, after the concept art
	else:
		_section_filter()
		_chest_settings()
		_entry()
		_landmarks()
		_great_rooms()
		_architecture()
		_rooms()
		_islands()
		_finishing_details()
	_flush()
	set_process(not _motion.is_empty())

## Batches are separated into 16 m tiles so distant rooms can be culled.
func _box(at: Vector3, size: Vector3, color: Color, mode := 0, yaw := 0.0, finish := Finish.STONE) -> void:
	var transform := _frame * Transform3D(Basis(Vector3.UP, yaw).scaled_local(size), at)
	var tile := Vector2i(floori(transform.origin.x / 16), floori(transform.origin.z / 16))
	if _parent != self:
		tile = Vector2i.ZERO
		mode = 4 if mode == 1 else 3
	var key := "%d:%d:%d:%d" % [_parent.get_instance_id(), tile.x, tile.y, mode]
	if not _batches.has(key): _batches[key] = {parent = _parent, mode = mode, poses = [], colors = []}
	_batches[key].poses.append(transform)
	if color == WOOD: finish = Finish.TIMBER
	elif color == BRASS or color == IRON: finish = Finish.METAL
	elif color == CLOTH: finish = Finish.WEAVE
	color.a = float(finish) / 3.0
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

func _section_filter() -> void:
	var filter := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	filter.mesh = quad
	filter.extra_cull_margin = 180.0
	filter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/raid_section_blur.gdshader")
	material.render_priority = -127
	filter.material_override = material
	add_child(filter)

func _at(cell: Vector2i) -> Vector3:
	return plan_position(rows, cell)

func _architecture() -> void:
	for z in rows.size():
		for x in rows[z].length():
			var cell := Vector2i(x, z)
			var at := _at(cell)
			var ceiling := _ceiling_at(cell)
			if is_open(rows, cell):
				_floor(cell, at)
				if not outdoors(style, cell):
					_box(at + Vector3(0, ceiling, 0), Vector3(2.04, 0.55, 2.04), _roof)
					if style == "fortress": _box(at + Vector3(0, ceiling + 0.33, 0), Vector3(2, 0.15, 2), Color("d7e3ed"))
					if z % 3 == 0: _box(at + Vector3(0, ceiling - 0.42, 0), Vector3(2.04, 0.32, 0.28), WOOD if style == "manor" else EDGE)

				# Short cross-sections identify corridor arches without closing a room.
				if z % (11 if style == "maze" else 5) == 0 and not is_open(rows, cell + Vector2i.LEFT):
					var width := 1
					while width < 4 and is_open(rows, cell + Vector2i(width, 0)): width += 1
					if width < 4 and is_open(rows, cell + Vector2i.DOWN) and is_open(rows, cell + Vector2i.UP):
						_arch(at + Vector3(width - 1, 0, 0), width * 2.0, 0)
				if x % (11 if style == "maze" else 5) == 0 and not is_open(rows, cell + Vector2i.UP):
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
				_hedge(at, x + z * 31, faces)
				continue
			# A framed window is a real gap, with a solid sill below it.
			var window: bool = faces.size() == 1 and (x + z) % 5 == 0 and style != "catacombs"
			if window:
				var dir := faces[0]
				_frame = Transform3D(Basis(Vector3.UP, atan2(float(dir.x), float(dir.y))), at)
				_box(Vector3(0, 0.7, 0), Vector3(2, 1.4, 2), _stone)
				_box(Vector3(0, (ceiling + 4.6) * 0.5, 0), Vector3(2, ceiling - 4.6, 2), _stone)
				for side in [-0.88, 0.88]: _box(Vector3(side, 3.0, 0), Vector3(0.24, 3.2, 2), _stone)
				_box(Vector3(0, 3.0, 0), Vector3(0.09, 3.2, 0.14), BRASS if style == "observatory" else WOOD)
				_box(Vector3(0, 3.2, 0), Vector3(1.7, 0.09, 0.14), WOOD)
				_box(Vector3(0, 3.0, 0.75), Vector3(1.5, 3.1, 0.06), Color("9766eb") if style == "observatory" else Color("78b4ca"), 1)
				for x_bar in [-0.38, 0.38]: _box(Vector3(x_bar, 3, 0.84), Vector3(0.09, 3.2, 0.12), EDGE)
				if style == "manor": _ivy(Vector3(0.7, 1.4, 1.08))
				_frame = Transform3D.IDENTITY
			else:
				# Courses and recessed mortar give the walls a built silhouette.
				_box(at + Vector3.UP * ceiling * 0.5, Vector3(1.93, ceiling, 1.93), EDGE)
				for course in ceili(ceiling / 0.5):
					if course == 4: continue
					var relief := posmod(hash(Vector3i(x, course, z)), 6)
					var w := 1.97 + relief * 0.018
					_box(at + Vector3(0, course * 0.5 + 0.25, 0), Vector3(w, 0.475, w), _stone.darkened(relief * 0.022))
			_box(at + Vector3(0, 0.2, 0), Vector3(2.12, 0.4, 2.12), EDGE)
			_box(at + Vector3(0, ceiling, 0), Vector3(2.12, 0.25, 2.12), _roof)
			# A solid cornice just below the normal section closes the sliced masonry.
			_box(at + Vector3(0, 2.22, 0), Vector3(2.07, 0.42, 2.07), WOOD if style == "manor" else _stone.darkened(0.24))
			for i in 4:
				var lift := posmod(hash(cell * 4 + Vector2i(i, 0)), 6) * 0.012
				_box(at + Vector3(i % 2 - 0.5, 2.43, i / 2 - 0.5), Vector3(0.964, 0.066 + lift, 0.964), _stone.darkened(lift * 2.5))
			for dir: Vector2i in faces:
				_frame = Transform3D(Basis(Vector3.UP, atan2(float(dir.x), float(dir.y))), at + Vector3(dir.x, 0, dir.y))
				_wall_detail(cell, dir, window, faces.size() > 1)
				_frame = Transform3D.IDENTITY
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
	if style == "catacombs":
		for side in [-1, 1]:
			for i in 3:
				var p := Vector3(side * (width * 0.5 - 0.29 - i * 0.18), 1.86 - i % 2 * 0.2, 0.28)
				_box(p + Vector3.UP * 0.85, Vector3(0.03, 1.7, 0.03), IRON)
				_box(p, Vector3(0.07, 0.55, 0.07), BONE)
				for tip in [-0.27, 0.27]: _box(p + Vector3.UP * tip, Vector3(0.14, 0.12, 0.14), BONE)
	if style == "maze":
		_box(Vector3(0, 4, 0), Vector3(width + 1.4, 0.45, 2.5), _stone)
		_box(Vector3(0, 4.3, 0), Vector3(width + 1, 0.22, 2.2), LEAF, 2)
		_ivy(Vector3(-width * 0.5, 1.2, 0.4))
	for side in [-1, 1]:
		var jamb := Vector3(side * width * 0.5, 0, 0)
		for step in 3:
			_box(jamb + Vector3(-side * step * 0.14, 1.93 + step * 0.19, 0), Vector3(0.48, 0.19, 0.76), _stone.lightened(step * 0.06))
		_box(jamb + Vector3(0, 0.91, 0), Vector3(0.38, 1.82, 0.68), EDGE)
		_box(Vector3(side * (width * 0.5 + 0.05), 1.8, 0), Vector3(0.18, 3.6, 0.55), _stone)
		for step in 3:
			_box(Vector3(side * (width * 0.5 - step * 0.17), 3.0 + step * 0.2, 0), Vector3(0.35, 0.25, 0.6), _stone)
	_box(Vector3(0, 3.7, 0), Vector3(width + 0.4, 0.35, 0.65), WOOD if style == "manor" else _stone)
	# Doors rest against the jamb, leaving the authored opening clear.
	if style == "manor":
		_box(Vector3(-width * 0.5 + 0.12, 1.25, 0.65), Vector3(0.16, 2.5, 1.3), WOOD)
		for y in [0.35, 1.9]: _box(Vector3(-width * 0.5 + 0.22, y, 0.65), Vector3(0.05, 0.1, 1.3), IRON)
	_frame = save

func _hedge(at: Vector3, seed_value: int, faces: Array[Vector2i]) -> void:
	_box(at + Vector3(0, 1.65, 0), Vector3(2, 3.3, 2), Color("183d31"), 2)
	# Flower colours distinguish the four gardens even where paths look alike.
	if seed_value % 4 == 0:
		var quadrant := int(at.x > 0) + 2 * int(at.z > 0)
		var petal: Color = [Color("dc6568"), Color("eeae42"), Color("8ba3fc"), Color("db81de")][quadrant]
		for i in 5:
			var p := at + Vector3(cos(i * 2.4) * 0.59, 2.454, sin(i * 2.4) * 0.61)
			_box(p, Vector3(0.23, 0.075, 0.23), petal, 2, i)
			_box(p + Vector3.UP * 0.04, Vector3(0.085, 0.01, 0.085), BONE)
	for face in faces:
		var a := atan2(float(face.x), float(face.y))
		for y in 6:
			for k in 3:
				var n := posmod(hash(Vector3i(seed_value, y, k)), 10)
				var p := Vector3((k - 1) * 0.66, y * 0.55 + 0.3, 0.95 + n * 0.014).rotated(Vector3.UP, a)
				_box(at + p, Vector3(0.7, 0.62, 0.38), Color("133e30").lerp(Color("71a83c"), n * 0.06 + y * 0.06), 2, a)
	# Uneven foliage at both the camera section and the full-height crown.
	for k in 9:
		var n := posmod(hash(Vector2i(seed_value, k)), 8)
		for h in [2.23, 3.4]:
			_box(at + Vector3((k % 3 - 1) * 0.7, h, (k / 3 - 1) * 0.7), Vector3(0.75, 0.19 + n * 0.044, 0.75), LEAF.lerp(Color("9fc84a"), n * 0.09), 2)

func _ivy(at: Vector3) -> void:
	for i in 12:
		_box(at + Vector3(sin(i * 1.8) * 0.16, i * 0.22, 0), Vector3(0.14, 0.3, 0.14), Color("35482c"))
		_box(at + Vector3(sin(i * 1.8) * 0.16 + (0.17 if i % 2 else -0.17), i * 0.22, 0.08), Vector3(0.35, 0.22, 0.16), LEAF, 2)

## Keep all interactive spots and the main room axes clear of furniture.
func _space(at: Vector3, half: Vector2) -> bool:
	for p in _protected:
		if absf(p.x - at.x) < half.x + 2.2 and absf(p.z - at.z) < half.y + 2.2: return false
	for z in range(floori(at.z - half.y), ceili(at.z + half.y)):
		for x in range(floori(at.x - half.x), ceili(at.x + half.x)):
			if not world.layout.open(x, z) or _used.has(Vector2i(x, z)): return false
	return true

func _reserve(at: Vector3, half: Vector2) -> void:
	for z in range(floori(at.z - half.y), ceili(at.z + half.y)):
		for x in range(floori(at.x - half.x), ceili(at.x + half.x)): _used[Vector2i(x, z)] = true

func _rooms() -> void:
	# Use wall-facing anchors with a clear 4 m apron, excluding narrow corridors.
	for z in range(1, rows.size() - 1):
		for x in range(1, rows[z].length() - 1):
			var cell := Vector2i(x, z)
			if not is_open(rows, cell): continue
			for dir: Vector2i in DIRECTIONS:
				if is_open(rows, cell + dir) or not is_open(rows, cell - dir) or not is_open(rows, cell - dir * 2): continue
				var at := _at(cell) + Vector3(dir.x, 0, dir.y) * 0.12
				var half := Vector2(1.8, 0.85) if dir.x == 0 else Vector2(0.85, 1.8)
				if style == "observatory" and Vector2(at.x, at.z).length() < 19: continue
				if style == "maze":
					# Only build statues where paths branch or broaden into gardens.
					var branches := 0
					for d: Vector2i in DIRECTIONS:
						if is_open(rows, cell + d) and is_open(rows, cell + d * 2): branches += 1
					if branches < 3 or (x + z) % 3: continue
				if not _space(at, half): continue
				_reserve(at, half)
				_frame = Transform3D(Basis(Vector3.UP, atan2(float(-dir.x), float(-dir.y))), at)
				match style:
					"manor": _manor_room(x, z)
					"fortress": _fortress_room(x, z)
					"catacombs": _crypt_room(x + z)
					"observatory": _study(x + z)
					"maze": _ruin(x * 13 + z * 7)
				_frame = Transform3D.IDENTITY
				break

func _table(at: Vector3, length := 3.0) -> void:
	_box(at + Vector3(0, 0.95, 0), Vector3(length, 0.18, 1.1), WOOD)
	for x in [-length * 0.4, length * 0.4]:
		for z in [-0.4, 0.4]: _box(at + Vector3(x, 0.45, z), Vector3(0.16, 0.9, 0.16), WOOD)

func _candle(at: Vector3, green := false) -> void:
	if _parent == self:
		_light(_frame * (at + Vector3.UP * 0.84), Color("adff9b") if green else Color("ffbc67"))
	_box(at, Vector3(0.25, 0.08, 0.25), BRASS)
	_box(at + Vector3(0, 0.23, 0), Vector3(0.12, 0.42, 0.12), BONE)
	_box(at + Vector3(0, 0.51, 0), Vector3(0.15, 0.23, 0.15), Color("b6ef93") if green else Color("ffc56a"), 1)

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
		for edge in [-0.53, 0.53]:
			_box(at + Vector3(0.35, y + 0.865, edge), Vector3(1.9, 0.02, 0.06), Color("ce9d68"))
		for i in 6:
			var fold := 0.22 + i % 2 * 0.09
			_box(at + Vector3(i * 0.3 - 0.37, y + 0.84 - fold / 2, 0.61), Vector3(0.3, fold, 0.05), CLOTH.lightened(i % 2 * 0.07), 0, 0.0, Finish.WEAVE)
		_box(at + Vector3(-0.95, y + 0.85, 0), Vector3(0.45, 0.2, 0.9), Color("e9dfc5"))
	for x in [-1.4, 1.4]:
		for z in [-0.6, 0.6]: _box(at + Vector3(x, 1.3 if bunk else 0.6, z), Vector3(0.14, 2.6 if bunk else 1.2, 0.14), WOOD)

func _manor_room(x: int, z: int) -> void:
	if z >= 30 or (x > 16 and z > 18 and x < 34 and x % 3 == 0 and x != 24):
		_shelf(Vector3.ZERO, 3.6)
		_ladder(Vector3(-0.88, 0, 0.54), 3.5)
	elif z < 17:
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
	if outdoors(style, Vector2i(x, z)):
		_supplies()
		return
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
	var mode := 3 if at.y > 3 else 0
	for i in 3:
		var a := i * TAU / 3
		_box(at + Vector3(sin(a) * 0.3, 0.65, cos(a) * 0.3), Vector3(0.12, 1.3, 0.12), WOOD, mode)
	_box(at + Vector3(0, 1.6, 0), Vector3(0.45, 0.45, 1.6), BRASS, mode)
	for z in [-0.7, 0.7]: _box(at + Vector3(0, 1.6, z), Vector3(0.55, 0.55, 0.13), IRON, mode)
	_box(at + Vector3(0, 1.6, 0.78), Vector3(0.36, 0.36, 0.03), Color("85c1dc"), 4 if mode else 1)

func _ruin(seed_value: int) -> void:
	_torch(Vector3(1.14, 0.4, 0))
	_box(Vector3(0, 0.2, 0), Vector3(2.9, 0.4, 1.2), _stone)
	if seed_value % 2:
		_owl(Vector3(0, 0.4, 0))
	else:
		for y in 6: _box(Vector3(-0.8, y * 0.38 + 0.5, 0), Vector3(0.7, 0.36, 0.7), _stone)
		_ivy(Vector3(-0.6, 0.5, 0.4))
		_box(Vector3(0.8, 0.55, 0), Vector3(1.1, 0.4, 0.7), _stone, 0, 0.3)

func _owl(at: Vector3) -> void:
	_box(at + Vector3(0, 0.6, 0), Vector3(0.85, 1.2, 0.65), _stone)
	_box(at + Vector3(0, 1.4, 0), Vector3(1.2, 0.65, 0.75), _stone, 3)
	for x in [-0.32, 0.32]:
		_box(at + Vector3(x * 1.43, 1.79, 0), Vector3(0.28, 0.32, 0.65), _stone, 3)
		for j in 3:
			_box(at + Vector3(x * 1.6, 0.36 + j * 0.24, 0.31), Vector3(0.34, 0.21, 0.22), _stone.lightened(j * 0.09))
		_box(at + Vector3(x, 1.45, 0.37), Vector3(0.56, 0.56, 0.14), EDGE, 3)
		_box(at + Vector3(x, 1.45, 0.42), Vector3(0.44, 0.44, 0.15), BRASS, 4)
		_box(at + Vector3(x, 1.45, 0.51), Vector3(0.18, 0.22, 0.06), EDGE, 3)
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
			if _space(dining, Vector2(1.4, 4.5)):
				_reserve(dining, Vector2(1.4, 4.5))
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
				_frame.basis = Basis.IDENTITY.scaled(Vector3.ONE * 1.75)
				_brazier()
				_frame = Transform3D.IDENTITY
			for side in [-1, 1]:
				_frame.origin = _at(Vector2i(27 + side * 7, 22))
				_reserve(_frame.origin, Vector2.ONE)
				_brazier()
				_frame = Transform3D.IDENTITY
		"catacombs":
			var center := _at(Vector2i(28, 19))
			_light(center + Vector3.UP * 2.7, Color("9cffaf"), 5, 11)
			_box(center + Vector3(0, 5.7, 0), Vector3(26, 0.45, 0.5), WOOD, 3)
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
			_sun_court(hoard)
			# A small roofed pavilion within the otherwise open treasure clearing.
			for x in [-4.5, 4.5]:
				for z in [-4.5, 4.5]:
					_reserve(hoard + Vector3(x, 0, z), Vector2.ONE)
					_box(hoard + Vector3(x, 2.7, z), Vector3(0.8, 5.4, 0.8), _stone)
					_frame.origin = hoard + Vector3(x, 0, z)
					for i in 4:
						var w := 1.52 - i * 0.16
						for h in [0.12 + i * 0.24, 5.2 - i * 0.24]:
							_box(Vector3.UP * h, Vector3(w, 0.225, w), _stone.darkened(i % 2 * 0.25))
					for face in 4:
						var a := face * PI / 2
						for h in [1.32, 2.0, 3.8]:
							var offset := Vector3(0, h, 0.41).rotated(Vector3.UP, a)
							_box(offset, Vector3(0.52, 0.51, 0.09), EDGE, 0, a)
							_box(offset * Vector3(1.11, 1, 1.11), Vector3(0.33, 0.34, 0.08), BRASS, 0, a)
					_ivy(Vector3(0.35, 0, 0.48))
					_frame = Transform3D.IDENTITY
			for i in 4:
				var a := i * PI / 2
				_frame = Transform3D(Basis(Vector3.UP, a), hoard)
				for k in 3:
					_box(Vector3(0, 4.77 + k * 0.23, 4.5), Vector3(9.7 + k * 0.3, 0.21, 0.85 + k * 0.18), BRASS if k == 1 else _stone)
				for k in 21:
					var d := 0.34 + 0.21 * sin(k * 2.47 + i)
					_box(Vector3(k * 0.5 - 5, 5.76, 4.85), Vector3(0.54, d, 0.87), LEAF, 2)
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
	_light(_frame.origin + Vector3.UP * 1.8, Color("ff8c39"), 6, 10)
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
	for i in 3: _box(Vector3.ZERO, Vector3(radius * 1.92, 0.22, 0.34), BRASS, 0, i * PI / 3)
	_box(Vector3.ZERO, Vector3(0.94, 0.45, 0.94), IRON)
	_box(Vector3.ZERO, Vector3(0.62, 0.5, 0.62), BRASS)
	for i in teeth:
		var a := i * TAU / teeth
		_box(Vector3(cos(a), 0, sin(a)) * (radius - 0.42), Vector3(0.14, 0.21, TAU * (radius - 0.42) / teeth * 1.05), Color("925326"), 0, -a)
	_end_moving()

func _clock_room(hoard: Vector3) -> void:
	# Floor mechanisms sit flush under the walking plane, beside the central hoard.
	var gear_at := hoard + Vector3(-8.2, 0.04, 5)
	_gear(gear_at, 56, 0.54)
	_gear(gear_at + Vector3(7.56, 0, 0), 28, -0.54, false, PI / 28)
	_gear(gear_at + Vector3(14.04, 0, 0), 44, 0.54)
	var center := hoard + Vector3(-1, 0, -4.5)
	_light(center + Vector3.UP * 3, Color("ffac38"), 7, 13)
	for i in 96:
		var a := i * TAU / 96
		var radial := Vector3(cos(a), 0, sin(a))
		_box(center + radial * 10 + Vector3.UP * 0.052, Vector3(0.95 if i % 4 == 0 else 0.38, 0.05, 0.12), BRASS, 0, -a)
		if i >= 48:
			var deck := center + radial * 11.6 + Vector3.UP * 4.2
			_box(deck, Vector3(1.7, 0.22, 0.84), WOOD, 3, -a)
			_box(deck - radial * 0.77 + Vector3.UP, Vector3(0.1, 0.12, 0.78), BRASS, 3, -a)
			if i % 3 == 0: _box(deck - radial * 0.77 + Vector3.UP * 0.5, Vector3(0.1, 1, 0.1), BRASS, 3)
			if i % 12 == 0: _box(deck - Vector3.UP * 2.1, Vector3(0.4, 4.2, 0.4), IRON, 3)
	for level in 6:
		var w := 3.4 - level * 0.32
		_box(center + Vector3.UP * (0.18 + level * 0.34), Vector3(w, 0.34, w), BRASS if level % 2 else EDGE, 3, PI / 4)
	_box(center + Vector3(0, 0.3, 0), Vector3(2, 0.6, 2), EDGE)
	_box(center + Vector3(0, 2.5, 0), Vector3(0.55, 5, 0.55), BRASS, 3)
	_planet(center + Vector3(0, 5.2, 0), 3.3, Color("ef8121"), 3)
	for i in 24:
		var a := i * TAU / 24
		_box(center + Vector3(cos(a) * 2.15, 5.2, sin(a) * 2.15), Vector3(0.17, 0.13, 0.46), Color("ffbf36"), 4, -a)
	for i in 4:
		var r := 3.6 + i * 2.18
		_moving(center + Vector3(0, 2.65 + i * 0.35, 0), "orbit", 0.11 / (1.0 + i * 0.5), i * 1.7)
		_box(Vector3(r * 0.5, 0, 0), Vector3(r, 0.13, 0.16), BRASS)
		_box(Vector3(r, 0.3, 0), Vector3(0.12, 0.6, 0.12), BRASS)
		var colors := [Color("bc53ff"), Color("369dff"), Color("ff5623"), Color("37e997")]
		_planet(Vector3(r, 1.25, 0), 2.0 + i * 0.22, colors[i], 1)
		for j in 24:
			var angle := j * TAU / 24
			var belt := Vector3(cos(angle), 0, sin(angle)) * (1.13 + i * 0.15)
			_box(Vector3(r, 1.25, 0) + belt, Vector3(0.15, 0.11, 0.44), BRASS, 0, -angle)
		for k in 32:
			var a := k * TAU / 32
			_box(Vector3(cos(a) * r, 0, sin(a) * r), Vector3(0.12, 0.1, TAU * r / 32 * 1.05), BRASS, 0, -a)
		_end_moving()
	# The north wall's clock train and its suspended pendulums.
	var wall := hoard + Vector3(-7.3, 4.6, -13.6)
	_gear(wall, 44, 0.28, true)
	_gear(wall + Vector3(6.48, 0, 0), 28, -0.28, true, PI / 28)
	_gear(wall + Vector3(12.6, 0, 0), 40, 0.28, true)
	for side in [-1, 1]:
		var at := hoard + Vector3(side * 10, 5.7, -9)
		_box(at, Vector3(0.7, 0.5, 1.2), EDGE, 3)
		_moving(at, "pendulum", 0.85, side * PI)
		_box(Vector3(0, -2.0, 0), Vector3(0.12, 4, 0.12), BRASS)
		_box(Vector3(0, -4.1, 0), Vector3(1.35, 1.35, 0.52), BRASS, 0, PI / 4)
		_box(Vector3(0, -4.1, 0.29), Vector3(0.78, 0.78, 0.12), EDGE)
		_box(Vector3(0, -4.1, 0.4), Vector3(0.45, 0.45, 0.14), BRASS, 1)
		_end_moving()
	for side in [-1, 1]:
		var at := hoard + Vector3(side * 7.5, 0, -11.2)
		_box(at + Vector3(0, 3.3, 0), Vector3(0.08, 6.6, 0.08), IRON, 3)
		_moving(at + Vector3(0, 2.5, 0), "weight", 0.3, side * PI)
		_box(Vector3.ZERO, Vector3(0.65, 1.1, 0.65), BRASS)
		_box(Vector3(0, 0.65, 0), Vector3(0.3, 0.2, 0.3), IRON)
		_end_moving()
	for side in [-1, 1]:
		var landing := center + Vector3(side * 11.6, 4.2, 0)
		for i in 14:
			_box(landing + Vector3(0, -0.15 - i * 0.3, 0.45 + i * 0.39), Vector3(1.7, 0.3, 0.4), WOOD, 3)
		_telescope(landing + Vector3(0, 0.1, -1.5))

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

# Local pools of light fade out before distant scenery. No extra shadow maps.

func _light(at: Vector3, tint: Color, energy := 3.5, reach := 8.0) -> void:
	for other in _lamps:
		if other.distance_squared_to(at) < (12.0 if energy >= 5 else 36.0): return
	_lamps.append(at)
	var lamp := OmniLight3D.new()
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 28
	lamp.distance_fade_length = 10
	lamp.position = at
	add_child(lamp)

func _wall_detail(cell: Vector2i, dir: Vector2i, window: bool, corner: bool) -> void:
	var index := cell.x + cell.y
	var trim := BRASS if style in ["observatory", "manor"] else _stone.lightened(0.25)
	for h in [0.41, 2.26]:
		_box(Vector3(0, h, 0.06), Vector3(2, 0.09, 0.19), trim)
	if corner or index % 4 == 0:
		_box(Vector3(0, 1.28, 0.1), Vector3(0.42, 2.4, 0.34), WOOD if style == "manor" else _stone.darkened(0.15))
		for y in [0.36, 2.1, 2.35]:
			_box(Vector3(0, y, 0.13), Vector3(0.62, 0.17, 0.51), trim)
	if window:
		_light(_frame * Vector3(0, 2, 1), Color("b085ff") if style == "observatory" else Color("94ceff"), 2, 6)
		return
	if index % 5 == 1 and (style != "catacombs" or index % 2):
		_box(Vector3(0, 1.52, 0.34), Vector3(0.45, 0.18, 0.8), IRON)
		_candle(Vector3(0, 1.64, 0.59), style == "catacombs")
		_light(_frame * Vector3(0, 2.1, 1.2), Color("aaffae") if style == "catacombs" else Color("ffac54"))
	elif index % 4 == 2 and style != "catacombs":
		_box(Vector3(0, 2.11, 0.19), Vector3(1.48, 0.1, 0.13), BRASS)
		for i in 7:
			var h := 1.52 - absf(i - 3) * 0.12
			_box(Vector3((i - 3) * 0.17, 2.1 - h / 2, 0.16 + i % 2 * 0.05), Vector3(0.18, h, 0.08), (Color("582d88") if style == "observatory" else CLOTH).lightened(i % 2 * 0.08))
	elif style == "manor" and dir.y == 1 and index % 2:
		_box(Vector3(0, 1.46, 0.12), Vector3(1.55, 1.25, 0.12), BRASS)
		_box(Vector3(0, 1.46, 0.2), Vector3(1.34, 1.05, 0.06), Color("344266"))
		_box(Vector3(0.22, 1.7, 0.24), Vector3(0.3, 0.3, 0.04), BONE)
		for i in 7:
			var h := 0.24 + 0.33 * absf(sin(i + index))
			_box(Vector3(-0.57 + i * 0.19, 0.94 + h / 2, 0.25), Vector3(0.19, h, 0.05), Color("25453e"))

func _floor(cell: Vector2i, at: Vector3) -> void:
	var n := posmod(hash(cell), 97)
	var plaza := style == "maze" and Rect2i(19, 16, 14, 13).has_point(cell)
	if style == "maze":
		if n % 3 == 0:
			_box(at + Vector3(sin(n), 0.5 + n % 8 * 0.21, cos(n)), Vector3.ONE * 0.095, Color("f6ff72"), 5)
		if not plaza:
			for i in 3:
				_box(at + Vector3(sin(n + i * 2) * 0.63, 0.018, cos(n + i * 2) * 0.63), Vector3(0.61, 0.035, 0.47), Color("838061").darkened(n % 4 * 0.07), 0, sin(n + i) * 0.35)
			return
	if outdoors(style, cell) and style == "fortress":
		_box(at, Vector3(2, 0.06, 2), Color("c3daef").darkened(n % 5 * 0.023))
		if cell.x == 26 or cell.y == 22:
			for i in 4:
				var yaw := 0.0 if cell.x == 26 else PI / 2
				_box(at + Vector3((i % 2 - 0.5) * 0.42, 0.036, i * 0.5 - 0.75).rotated(Vector3.UP, yaw), Vector3(0.16, 0.01, 0.32), Color("889fb6"), 0, yaw + 0.2)
		elif n % 6 == 0:
			for i in 4:
				_box(at + Vector3(cos(i * 2.4) * 0.5, 0, sin(i * 2.4) * 0.5), Vector3(0.64, 0.08 + i * 0.024, 0.58), Color("d3e6f5"))
		return
	if style == "manor" or (style == "fortress" and cell.x < 12):
		for i in 5:
			_box(at + Vector3(0, 0, i * 0.4 - 0.8), Vector3(1.98, 0.03 + (n + i) % 5 * 0.009, 0.38), Color("89583c").darkened((n + i * 3) % 7 * 0.039), 0, 0.0, Finish.TIMBER)
	else:
		var tile := Color("514671") if style == "observatory" else _stone.darkened(0.27)
		for i in 4:
			var height := 0.024 + posmod(hash(cell * 4 + Vector2i(0, i)), 6) * 0.01
			var slab := at + Vector3(i % 2 - 0.5, 0, i / 2 - 0.5)
			var shade := tile.lightened((n + i * 5) % 7 * 0.014)
			if (plaza or style == "observatory") and (n + i) % 5 == 0:
				# A recessed square cut into the stone, with an inset brass stud.
				_box(slab, Vector3(0.97, 0.018, 0.97), EDGE)
				for side in [-1, 1]:
					_box(slab + Vector3(side * 0.37, 0, 0), Vector3(0.23, height, 0.97), shade)
					_box(slab + Vector3(0, 0, side * 0.37), Vector3(0.5, height, 0.23), shade)
				_box(slab, Vector3(0.29, 0.022, 0.29), BRASS, 0, PI / 4)
			else:
				_box(slab, Vector3(0.97, height, 0.97), shade)
		if n % 3 == 0:
			_box(at + Vector3.UP * 0.025, Vector3(0.31, 0.014, 0.31), BRASS if style == "observatory" or plaza else _stone, 0, PI / 4)
	if (style == "manor" and cell.x in [24, 25]) or (style == "catacombs" and cell.x in [27, 28]):
		var sign_x := signf(at.x)
		_box(at + Vector3.UP * 0.04, Vector3(2, 0.025, 2), CLOTH if style == "manor" else Color("365454"), 0, 0.0, Finish.WEAVE)
		for offset in [0.62, 0.84]:
			_box(at + Vector3(sign_x * offset, 0.056, 0), Vector3(0.065, 0.014, 2), BRASS)
		_box(at + Vector3(0, 0.056, 0), Vector3(0.35, 0.015, 0.35), BRASS, 0, PI / 4)

func _supplies() -> void:
	_barrel(Vector3(-1, 0, 0))
	for i in 3:
		var p := Vector3(0.45 + (i % 2 - 0.5) * (1 - i / 2), 0.45 + i / 2 * 0.9, 0)
		_box(p, Vector3.ONE * 0.88, WOOD.lightened(0.12))
		for x in [-0.32, 0.32]:
			_box(p + Vector3.RIGHT * x, Vector3(0.1, 0.92, 0.92), IRON)
		for y in [-0.34, 0.34]:
			_box(p + Vector3.UP * y, Vector3(0.92, 0.1, 0.93), WOOD)

func _treasure(at: Vector3) -> void:
	_box(at + Vector3.UP * 0.35, Vector3(1.5, 0.7, 0.88), WOOD)
	_box(at + Vector3(0, 1.04, -0.4), Vector3(1.5, 0.73, 0.14), EDGE)
	for x in [-0.59, 0.59]:
		_box(at + Vector3(x, 0.35, 0), Vector3(0.12, 0.75, 0.93), BRASS)
		_box(at + Vector3(x, 1.04, -0.4), Vector3(0.12, 0.77, 0.18), BRASS)
	for i in 42:
		var p := Vector3(sin(i * 2.4), 0, cos(i * 2.4))
		if i < 16: p = p * Vector3(0.52, 0, 0.24) + Vector3.UP * 0.71
		else: p = p * (0.8 + i % 5 * 0.13)
		var h := 0.08 + i % 6 * 0.055
		_box(at + p + Vector3.UP * h * 0.5, Vector3(0.24, h, 0.24), Color("ffbc32") if i % 11 else Color("37e3c2"), 1 if i % 5 == 0 else 0, float(i))
	_light(at + Vector3.UP * 1.6, Color("ffb331"), 5, 8)

# Freestanding clusters need a full metre of circulation beyond the footprint.
func _islands() -> void:
	for z in range(3, rows.size() - 2, 3):
		for x in range(3, rows[z].length() - 2, 4):
			var cell := Vector2i(x, z)
			var at := _at(cell)
			if style == "observatory" and at.length() < 19: continue
			if style == "maze" and at.length() < 12: continue
			if absf(at.x) < 3 or not _space(at, Vector2(2.85, 2.0)): continue
			_reserve(at, Vector2(1.8, 1.0))
			_frame.origin = at
			var n := posmod(hash(cell), 7)
			match style:
				"maze": _ruin(n)
				"fortress":
					if n == 1 and not outdoors(style, cell): _brazier()
					elif x < 12 and z > 16 and z < 29: _bed(Vector3.ZERO, true)
					elif n in [2, 4] and outdoors(style, cell): _palisade()
					else: _supplies()
				"catacombs": _crypt_room(n | 1)
				"observatory": _study(n)
				"manor":
					_box(Vector3(0, 0.05, 0), Vector3(4.5, 0.03, 3.35), Color("462842"))
					for side in [-1, 1]:
						_box(Vector3(0, 0.074, side * 1.51), Vector3(4.2, 0.02, 0.085), BRASS)
						_box(Vector3(0, 0.5, side * 1.05), Vector3(2.5, 0.16, 0.48), WOOD)
						for leg in [-1, 1]: _box(Vector3(leg, 0.28, side * 1.05), Vector3(0.19, 0.5, 0.4), WOOD)
					_manor_room(24, 22)
			_frame = Transform3D.IDENTITY

func _torch(at: Vector3) -> void:
	_box(at + Vector3.UP * 0.61, Vector3(0.16, 1.22, 0.16), WOOD)
	_box(at + Vector3.UP * 1.2, Vector3(0.39, 0.27, 0.39), IRON)
	for i in 3:
		_box(at + Vector3(0, 1.43 + i * 0.17, 0), Vector3(0.34, 0.22, 0.34) * (1 - 0.22 * i), Color("ff9c29").lightened(i * 0.18), 1)
	_light(_frame * (at + Vector3.UP * 1.8), Color("ffac42"), 4.5, 9)

func _chest_settings() -> void:
	for chest in world.chests:
		var at: Vector3 = chest.pos
		_frame = Transform3D(Basis(Vector3.UP, chest.yaw), at)
		# Keep the latch side open, with two rear corner lamps on the large dais.
		var large := RaidLoot.is_hoard(chest.type)
		var radius := 1.45 if large else 0.84
		_box(Vector3.UP * 0.04, Vector3(radius * 2, 0.032, radius * 2), EDGE)
		for i in 4:
			var a := i * PI / 2
			var offset := Vector3(0, 0.064, radius - 0.09).rotated(Vector3.UP, a)
			_box(offset, Vector3(radius * 1.9, 0.02, 0.08), BRASS, 0, a)
		for side in [-1, 1]:
			if not large and side == 1: continue
			var p := Vector3(side * radius * 0.85, 0.06, radius * 0.82)
			if large: _torch(p)
			else: _candle(p, style == "catacombs")
		_frame = Transform3D.IDENTITY
	var hoard: Vector3 = world.layout.spots.hoard[0]
	if style in ["maze", "fortress", "manor", "catacombs"]:
		for side in [-1, 1]:
			var stash := hoard + Vector3(side * 3.65, 0, -0.5)
			if _space(stash, Vector2(1.24, 1.05)):
				_reserve(stash, Vector2(1.24, 1.05))
				_treasure(stash)

func _sun_court(hoard: Vector3) -> void:
	# Two broken sun wheels and four radial approaches to the owl sanctuary.
	for i in 72:
		var a := i * TAU / 72
		var ray := Vector3(cos(a), 0, sin(a))
		var p := hoard + ray * 7.7
		if i % 11 != 0:
			_box(p, Vector3(1.1, 0.11 + (i * 7 % 5) * 0.014, 0.63), Color("90764a"), 0, -a)
			_box(p + Vector3.UP * 0.085, Vector3(0.6, 0.025, 0.12), BRASS, 0, -a)
		_box(hoard + ray * 5.8, Vector3(0.17, 0.11, 0.48), BRASS, 0, -a)
	for i in 4:
		_frame = Transform3D(Basis(Vector3.UP, i * PI / 2), hoard)
		for side in [-1, 1]:
			var p := Vector3(side * 3.4, 0, 8.6)
			var pos := _frame * p
			if not _space(pos, Vector2(0.96, 0.96)): continue
			_reserve(pos, Vector2.ONE)
			for j in 3:
				var w := 1.95 - j * 0.3
				_box(p + Vector3.UP * (0.13 + j * 0.25), Vector3(w, 0.25, w), _stone.darkened(j * 0.09))
			_owl(p + Vector3.UP * 0.75)
			_torch(p + Vector3(side * 0.84, 0.28, 0.44))
		_frame = Transform3D.IDENTITY
	for side in [-1, 1]:
		for i in 6:
			var p := hoard + Vector3(side * (0.75 + i * 0.55), 1.7 - i * 0.16, -4.5)
			_box(p, Vector3(0.55, 1.28 - i * 0.11, 0.55), _stone)
			_box(p + Vector3(0, 0.38 - i * 0.05, 0.3), Vector3(0.46, 0.16, 0.12), BRASS)
	_frame = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.7), hoard + Vector3(0, 0, -4.5))
	_owl(Vector3.ZERO)
	_frame = Transform3D.IDENTITY
	_light(hoard + Vector3(0, 2, -4.5), Color("ffae39"), 6, 10)

func _palisade() -> void:
	for i in 7:
		var h := 1.4 + (i % 3) * 0.19
		var p := Vector3((i - 3) * 0.46, h / 2, 0)
		_box(p, Vector3(0.44, h, 0.46), WOOD.lightened(i % 3 * 0.04))
		_box(p + Vector3.UP * h / 2, Vector3(0.48, 0.12, 0.5), Color("dfedff"))
	for y in [0.38, 1.16]:
		_box(Vector3(0, y, 0.27), Vector3(3.35, 0.18, 0.14), IRON)
	_barrel(Vector3(-1, 0, 0.8))

# Give each threshold a scenic landmark outside the arrival and return lane.
func _entry() -> void:
	for side in [-1, 1]:
		var at := world.layout.spawn + Vector3(side * 5, 0, 1.5)
		if style == "observatory": at = _at(Vector2i(26 + side * 4, 48))
		if style == "maze": at = world.layout.spawn + Vector3(side * 3.8, 0, 1.5)
		if not _space(at, Vector2(1.48, 0.9)): continue
		_reserve(at, Vector2(1.48, 0.9))
		_frame.origin = at
		match style:
			"manor":
				_table(Vector3.ZERO, 2.8)
				for i in 5:
					_box(Vector3(-0.88, 1.11 + i * 0.13, 0), Vector3(0.62, 0.12, 0.47), CLOTH if i % 2 else BRASS, 0, i * 0.15)
				for x in [-0.22, 0.22]:
					_box(Vector3(x, 1.09, 0.1), Vector3(0.42, 0.07, 0.62), BONE)
				for i in 3: _candle(Vector3(0.83 + i * 0.18, 1.06, sin(i * 3.9) * 0.28))
			"fortress":
				if side == 1: _supplies()
				else: _brazier()
			"maze": _ruin(1)
			"catacombs": _crypt_room(1)
			"observatory": _study(side)
		_frame = Transform3D.IDENTITY

func _finishing_details() -> void:
	if style == "manor":
		# Chandeliers over the banquet table and the reading room.
		for cell: Vector2i in [Vector2i(29, 22), Vector2i(7, 22), Vector2i(42, 22)]:
			var anchor := _at(cell)
			_light(anchor + Vector3.UP * 3.4, Color("ffbf69"), 5, 10)
			_box(anchor + Vector3.UP * 5.3, Vector3(0.1, 4.3, 0.1), IRON, 3)
			for i in 8:
				var a := i * TAU / 8
				var p := Vector3(cos(a), 0, sin(a)) * 1.54
				var rim := anchor + Vector3.UP * 3.22 + p
				_box(rim, Vector3(0.18, 0.17, 1.28), BRASS, 3, -a)
				if i % 2 == 0: _box(rim - p / 2, Vector3(1.54, 0.09, 0.12), IRON, 3, -a)
				_box(rim + Vector3.UP * 0.24, Vector3(0.15, 0.43, 0.15), BONE, 3)
				_box(rim + Vector3.UP * 0.54, Vector3(0.12, 0.21, 0.12), Color("ffac32"), 4)
	if style == "fortress":
		for x in [18, 35]:
			for z in [18, 28]:
				var at := _at(Vector2i(x, z))
				if not _space(at, Vector2(0.72, 0.72)): continue
				_box(at + Vector3.UP * 0.27, Vector3(1.3, 0.54, 1.3), _stone)
				_box(at + Vector3.UP * 2.2, Vector3(0.17, 4.4, 0.17), WOOD, 3)
				_box(at + Vector3.UP * 4.15, Vector3(2.2, 0.14, 0.15), BRASS, 3)
				for i in 7:
					var h := 2.55 - absf(i - 3) * 0.19
					_box(at + Vector3((i - 3) * 0.25, 4.1 - h / 2, 0.14 + i % 2 * 0.07), Vector3(0.26, h, 0.1), CLOTH.lightened(i % 2 * 0.1), 3)
	# Small, broken shapes catch the light along the edges of otherwise clear paths.
	for z in rows.size():
		for x in rows[z].length():
			var cell := Vector2i(x, z)
			if rows[z][x] != ".": continue
			var n := posmod(hash(cell), 59)
			if n % 3 and style != "maze": continue
			for dir: Vector2i in DIRECTIONS:
				if is_open(rows, cell + dir): continue
				var edge := _at(cell) + Vector3(dir.x, 0, dir.y) * 0.73
				if _used.has(Vector2i(floori(edge.x), floori(edge.z))): break
				for i in 5:
					var p := edge + Vector3(dir.y, 0, -dir.x) * sin(n + i * 2.4) * 0.85
					var h := 0.09 + (n + i * 3) % 5 * 0.045
					if style == "maze":
						_box(p + Vector3.UP * h, Vector3(0.24, h * 2, 0.25), LEAF.lightened(i * 0.05), 2, i)
					elif style == "manor":
						_box(p + Vector3.UP * 0.055, Vector3(0.22, 0.026, 0.31), BONE.darkened(i * 0.08), 0, i)
					else:
						_box(p + Vector3.UP * h / 2, Vector3(h * 1.46, h, h * 1.16), _stone.darkened(i * 0.045), 0, i)
				break

# Furnish the larger rooms before the smaller wall modules claim their edges.
func _great_rooms() -> void:
	match style:
		"catacombs":
			for x in [23, 32]:
				for z in [18, 21]:
					var at := _at(Vector2i(x, z))
					var half := Vector2(1.2, 2.0)
					if not _space(at, half): continue
					_reserve(at, half)
					_frame = Transform3D(Basis(Vector3.UP, PI / 2), at)
					_box(Vector3(0, 0.06, 0), Vector3(3.9, 0.1, 2.2), EDGE)
					_box(Vector3(0, 0.13, 0), Vector3(3.5, 0.08, 1.8), _stone)
					_frame.origin.y += 0.16
					_crypt_room(1)
					_frame = Transform3D.IDENTITY
			for side in [-1, 1]:
				for z in [17, 22]:
					var base := _at(Vector2i(28 + side * 3, z))
					if not _space(base, Vector2.ONE): continue
					_reserve(base, Vector2.ONE)
					for i in 6:
						var w := 1.65 - minf(i, 3) * 0.2
						_box(base + Vector3.UP * (0.18 + i * 0.36), Vector3(w, 0.34, w), _stone.darkened(i % 2 * 0.15))
					_skull(base + Vector3(0, 1.7, 0.6), 1.7)
					for x in [-0.31, 0.0, 0.31]: _candle(base + Vector3(x, 2.16, 0), true)
		"manor":
			var at := _at(Vector2i(20, 22))
			if _space(at, Vector2(2.4, 2.1)):
				_reserve(at, Vector2(2.4, 2.1))
				_box(at + Vector3.UP * 0.045, Vector3(5, 0.034, 4.8), CLOTH)
				for side in [-1, 1]:
					_box(at + Vector3(side * 2.24, 0.07, 0), Vector3(0.08, 0.02, 4.5), BRASS)
					_box(at + Vector3(0, 0.07, side * 2.12), Vector3(4.5, 0.02, 0.08), BRASS)
				_shelf(at + Vector3(0, 0, -1.6), 3.6)
				_ladder(at + Vector3(-1, 0, -1.1))
				_table(at + Vector3(0, 0, 0.5))
				for i in 7:
					_box(at + Vector3(cos(i) * 0.74, 1.075 + i * 0.013, 0.5 + sin(i) * 0.25), Vector3(0.37, 0.02, 0.43), BONE, 0, i)
				for side in [-1, 1]: _candle(at + Vector3(side * 1.25, 1.05, 0.55))
		"fortress":
			# A broad compass stamped into the yard, with a fire at each flank.
			var center := Vector3(0, 1, 1)
			for i in 48:
				var a := i * TAU / 48
				var ray := Vector3(cos(a), 0, sin(a))
				var r := 5.4 + (i % 3) * 0.065
				_box(center + ray * r, Vector3(0.86, 0.13, 0.67), Color("8997a7"), 0, -a)
				if i % 6 == 0:
					for k in 6:
						var width := 1.28 - k * 0.17
						_box(center + ray * (1.1 + k * 0.64), Vector3(0.61, 0.12, width), Color("667889") if i % 12 == 0 else Color("94a8bb"), 0, -a)
			for side in [-1, 1]:
				var at := center + Vector3(side * 8, 0, 0)
				if not _space(at, Vector2(1.6, 1.6)): continue
				_reserve(at, Vector2(1.6, 1.6))
				for i in 3:
					var w := 3.1 - i * 0.48
					_box(at + Vector3.UP * (0.1 + i * 0.2), Vector3(w, 0.2, w), _stone.darkened(i * 0.09))
				_frame = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.35), at + Vector3.UP * 0.6)
				_brazier()
				_frame = Transform3D.IDENTITY

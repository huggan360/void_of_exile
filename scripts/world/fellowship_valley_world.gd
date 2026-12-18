class_name FellowshipValleyWorld
extends GameWorld
## Shared, deterministic layout. No scene nodes or art are needed by the server.
## Metres throughout, except column() which returns quarter-metre voxel tops.

const PREFIX := "fvl_"
const PLOTS: Array = [
	{pos = Vector3(-62, 2, -94), yaw = 0.0},
	{pos = Vector3(0, 1.5, -94), yaw = 0.0},
	{pos = Vector3(62, 2.5, -94), yaw = 0.0},
	{pos = Vector3(94, 1.75, -31), yaw = -PI / 2.0},
	{pos = Vector3(94, 1, 31), yaw = -PI / 2.0},
	{pos = Vector3(62, 1.25, 94), yaw = PI},
	{pos = Vector3(0, 0.75, 94), yaw = PI},
	{pos = Vector3(-62, 1.5, 94), yaw = PI},
	{pos = Vector3(-94, 2, 31), yaw = PI / 2.0},
	{pos = Vector3(-94, 2.75, -31), yaw = PI / 2.0},
]
const SPAWN_POINT := Vector3(0, 0.75, 9)
const GATE_POS := Vector3(10, 0.75, 9)
## Like plot yaw, this rotates local +Z, the gate's facing direction.
const GATE_YAW := PI
const GREEN_HEIGHT := 0.75
const WATER_LEVEL := -0.5
const GRID_MIN := -176
const GRID_SIZE := 352
const ROAD: Array[Vector3] = [
	Vector3(-62, 2, -65), Vector3(-32, 1.75, -63), Vector3(0, 1.5, -65),
	Vector3(31, 1.5, -65), Vector3(62, 2.5, -65), Vector3(65, 2.25, -56),
	Vector3(65, 1.75, -31), Vector3(63, 1.5, 0), Vector3(65, 1, 31),
	Vector3(65, 1.25, 56), Vector3(62, 1.25, 65), Vector3(32, 1, 63),
	Vector3(0, 0.75, 65), Vector3(-32, 1, 67), Vector3(-62, 1.5, 65),
	Vector3(-65, 1.75, 56), Vector3(-65, 2, 31), Vector3(-63, 2.25, 0),
	Vector3(-65, 2.75, -31), Vector3(-65, 2.5, -56), Vector3(-62, 2, -65),
]
const FOOTPATHS: Array = [
	[Vector3(0, 1.5, -65), Vector3(0, 0.75, -44), Vector3(0, 0.75, 0)],
	[Vector3(-63, 2.25, 0), Vector3(-43, 0.75, 0), Vector3(0, 0.75, 0)],
	[Vector3(0, 0.75, 0), Vector3(0, 0.75, 65)],
	[Vector3(0, 0.75, 0), Vector3(34, 1, -6), Vector3(63, 1.5, 0)],
]
const DRIVE: Array[Vector3] = [Vector3(-8, 0, 4), Vector3(-5, 0, 12), Vector3(0, 0, 24), Vector3(0, 0, 29)]
const RIVER: Array[Vector2] = [Vector2(31, -129), Vector2(31, -116), Vector2(31, -88),
	Vector2(31, -65), Vector2(25, -45), Vector2(12, -32), Vector2(-12, -27),
	Vector2(-25, -8), Vector2(-25, 8), Vector2(-4, 28), Vector2(22, 38)]
const POND_CENTER := Vector2(28, 38)
const POND_RADII := Vector2(22, 16)
## Deck rectangles and heights. Water and collision use exactly these bounds.
const BRIDGES: Array = [
	{rect = Rect2(23, -68, 16, 6), height = 1.5, along_x = true},
	{rect = Rect2(-3, -37, 6, 16), height = 0.75, along_x = false},
	{rect = Rect2(-33, -3, 16, 6), height = 0.75, along_x = true},
	{rect = Rect2(-3, 21, 6, 16), height = 0.75, along_x = false},
]

var server_build := false
var waygate: Portal
var ambient_life: Node3D
var _plot_roots: Array[Node3D] = []
## The fellowships on the plots when we arrived: plot index -> wire (ValleyHousing.plot_wire).
var plot_wires := {}
## plot index -> FellowshipHouse
var houses := {}
var _biome: BiomeDef
static var _ready_grid := false
static var _heights := PackedFloat32Array()
static var _paths := PackedFloat32Array()
static var _blocks := PackedInt32Array()
static var _trees: Array = []
static var _furniture: Array = []
static var _solid_cells := {}
static var _noise := FastNoiseLite.new()
static var _ridges := FastNoiseLite.new()

## The playable valley ends at RIM (an invisible edge, like the Tavern's
## shore); the voxel ground reaches a little past it. Everything beyond is the
## mountain ring, scenery only (FellowshipValleyNature._mountains), on the
## same heights, so the two meet without a seam.
const RIM := 140.0
const VOXEL_EDGE := 152.0
## Silverfall leaps from a cliff in the north range into the river's head.
const FALLS_X := 31.0

static func is_valley(id: String) -> bool:
	return id == "fellowship_valley" or id.begins_with(PREFIX)


static func id_for(n: int) -> String:
	return PREFIX + str(n)


static func plot_transform(i: int) -> Transform3D:
	if i < 0 or i >= PLOTS.size(): return Transform3D.IDENTITY
	return Transform3D(Basis(Vector3.UP, PLOTS[i].yaw), PLOTS[i].pos)


static func plot_at(pos: Vector3) -> int:
	if not pos.is_finite(): return -1
	for i in PLOTS.size():
		var local := plot_transform(i).affine_inverse() * pos
		# Cardinal rotations introduce small floating-point errors at the edges.
		if absf(local.x) <= 24.001 and absf(local.z) <= 24.001: return i
	return -1


func plot_root(i: int) -> Node3D:
	return _plot_roots[i] if i >= 0 and i < _plot_roots.size() else null


func _init(record := {}) -> void:
	realm_id = str(record.get("id", "fellowship_valley"))
	plot_wires = record.get("plots", {}) if record.get("plots") is Dictionary else {}
	display_name = "Fellowship Valley"
	half_extent = 176
	spawn_point = SPAWN_POINT
	_water_surface = WATER_LEVEL
	build_grid()


func _ready() -> void:
	if server_build: return
	for i in PLOTS.size():
		var root := Node3D.new()
		root.name = "Plot_%02d" % i
		root.transform = plot_transform(i)
		add_child(root)
		_plot_roots.append(root)
	# Voxel ground for the valley and its rim only; the mountains are scenery.
	var e := int(VOXEL_EDGE * 4)
	_add_terrain(FellowshipValleyTerrain.new(),
		AABB(Vector3(-e, -48, -e), Vector3(e * 2, 400, e * 2)), "fellowship_valley",
		["res://scripts/world/fellowship_valley_world.gd"], SurfaceBlocks.mesher())
	terrain.scale = Vector3.ONE * 0.25
	terrain.mesh_block_size = 32
	terrain.max_view_distance = 480
	var format := VoxelFormat.new()
	format.set_channel_depth(VoxelBuffer.CHANNEL_TYPE, VoxelBuffer.DEPTH_8_BIT)
	terrain.format = format
	terrain.material_override = SurfaceBlocks.material()
	# The rim: an invisible edge, like the Tavern's shore.
	var rim := StaticBody3D.new()
	rim.name = "Rim"
	rim.collision_layer = Player.OBSTACLE_LAYER
	rim.collision_mask = 0
	for side: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var wall := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1, 80, RIM * 2 + 2) if side.x != 0 else Vector3(RIM * 2 + 2, 80, 1)
		wall.shape = box
		wall.position = side * (RIM + 0.5) + Vector3.UP * 30
		rim.add_child(wall)
	add_child(rim)
	waygate = _add_portal(GATE_POS, Basis(Vector3.UP, GATE_YAW) * Vector3.BACK,
		"map", Color("a5d6a0"), Color("ffe5ad"))
	waygate.name = "Waygate"
	var sign := SignBoard.make("Travel Waygate", "brass", "door", Color.TRANSPARENT, 0.7)
	sign.position = Vector3(0, 4.6, 0.06)
	waygate.add_child(sign)
	var dressing := preload("res://scripts/world/fellowship_valley_dressing.gd").new()
	add_child(dressing)
	dressing.build(self)
	var nature := preload("res://scripts/world/fellowship_valley_nature.gd").new()
	add_child(nature)
	nature.build(self)
	var life := preload("res://scripts/world/fellowship_valley_life.gd").new()
	ambient_life = life
	add_child(life)
	life.build(self)
	# The fellowships' houses on their plots, kept up to date by the server.
	for i: Variant in plot_wires: set_plot(int(i), plot_wires[i])
	FellowshipClient.events.plot.connect(func(realm: String, index: int, wire: Variant) -> void:
		if realm == realm_id: set_plot(index, wire))
	FellowshipClient.events.changed.connect(func() -> void:
		for h: FellowshipHouse in houses.values(): if is_instance_valid(h): h.apply(h.wire))


## A plot gets a fellowship's house (or is emptied: wire null).
func set_plot(index: int, wire: Variant) -> void:
	var root := plot_root(index)
	if root == null: return
	var house: FellowshipHouse = houses.get(index)
	if not wire is Dictionary or (wire as Dictionary).is_empty():
		if is_instance_valid(house): house.queue_free()
		houses.erase(index)
		return
	if is_instance_valid(house) and int(house.wire.get("fellowship_id", 0)) != int(wire.get("fellowship_id", 0)):
		house.queue_free()
		house = null
	if not is_instance_valid(house):
		house = FellowshipHouse.new(index)
		root.add_child(house)
		houses[index] = house
	house.apply(wire)


## Audio integration hook; safe to call on a server or before client ready.
func set_ambient_events(river_event := "", birds_event := "") -> void:
	if is_instance_valid(ambient_life): ambient_life.configure_ambience(river_event, birds_event)


static func _nearest(points: Array, p: Vector2) -> Vector3:
	var best := Vector3(INF, 0, 0) # distance, height, unused
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var v := Vector2(b.x - a.x, b.z - a.z)
		var t := clampf((p - Vector2(a.x, a.z)).dot(v) / v.length_squared(), 0, 1)
		var d := p.distance_to(Vector2(a.x, a.z) + v * t)
		if d < best.x: best = Vector3(d, lerpf(a.y, b.y, t), 0)
	return best


static func river_distance(p: Vector2) -> float:
	var d := INF
	for i in RIVER.size() - 1:
		d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, RIVER[i], RIVER[i + 1])) - 2.3)
	return minf(d, ((p - POND_CENTER) / POND_RADII).length() * 16.0 - 16.0)


static func bridge_at(x: float, z: float) -> int:
	for i in BRIDGES.size():
		if BRIDGES[i].rect.has_point(Vector2(x, z)): return i
	return -1


## The ground before paths, river, plots and the Green shape it: the valley's
## gentle swell, a soft grassy rise to the rim and the mountains past it.
static func surface_height(x: float, z: float) -> float:
	_init_noise()
	return 1.5 + _noise.get_noise_2d(x, z) * 2.0 + mountain_rise(x, z)


static func _init_noise() -> void:
	if _ridges.seed == 9127: return
	_noise.seed = 734219
	_noise.frequency = 0.025
	_noise.fractal_octaves = 3
	_ridges.seed = 9127
	_ridges.frequency = 0.0045
	_ridges.fractal_octaves = 4
	_ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED


## Height above the valley floor: a few metres of foothill to the rim, then
## ridged peaks of 70 to 160 m climbing over the next 150 m.
static func mountain_rise(x: float, z: float) -> float:
	_init_noise()
	var edge := pow(pow(absf(x), 8) + pow(absf(z), 8), 0.125)
	var foot := smoothstep(118.0, VOXEL_EDGE, edge) * 6.0
	var r := edge - RIM
	if r <= 0.0: return foot
	var angle := atan2(z, x)
	var peaks := 105.0 + 38.0 * sin(angle * 3.0 + 1.3) + 22.0 * cos(angle * 7.0 + 0.4)
	var ridge := 0.5 + 0.5 * _ridges.get_noise_2d(x, z)
	var rise := smoothstep(0.0, 150.0, r) * peaks * (0.55 + 0.6 * ridge)
	# The falls: a sheer cliff straight up from the rim in the north.
	var falls := (1.0 - smoothstep(8.0, 22.0, absf(x - FALLS_X))) * (1.0 - smoothstep(-0.5, 0.5, z + 120.0))
	rise = lerpf(rise, maxf(rise, smoothstep(2.0, 16.0, r) * 34.0), falls)
	return foot + rise


static func _sample(data: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf(x - GRID_MIN, 0, GRID_SIZE - 0.001)
	var fz := clampf(z - GRID_MIN, 0, GRID_SIZE - 0.001)
	var k := int(fz) * (GRID_SIZE + 1) + int(fx)
	var tx := fx - int(fx)
	var tz := fz - int(fz)
	return lerpf(lerpf(data[k], data[k + 1], tx), lerpf(data[k + GRID_SIZE + 1], data[k + GRID_SIZE + 2], tx), tz)


static func build_grid() -> void:
	if _ready_grid: return
	_init_noise()
	var count := (GRID_SIZE + 1) * (GRID_SIZE + 1)
	_heights.resize(count)
	_paths.resize(count)
	_blocks.resize(count)
	var drives: Array = []
	for i in PLOTS.size():
		var points: Array = []
		for p: Vector3 in DRIVE: points.append(plot_transform(i) * p)
		drives.append(points)
	for j in GRID_SIZE + 1:
		for i in GRID_SIZE + 1:
			var p := Vector2(GRID_MIN + i, GRID_MIN + j)
			var k := j * (GRID_SIZE + 1) + i
			var edge := pow(pow(absf(p.x), 8) + pow(absf(p.y), 8), 0.125)
			var n := _noise.get_noise_2d(p.x, p.y)
			var h := surface_height(p.x, p.y)
			var near := _nearest(ROAD, p)
			var path_width := 3.2
			for foot: Array in FOOTPATHS:
				var f := _nearest(foot, p)
				if f.x + 1.3 < near.x:
					near = f
					path_width = 1.9
			for drive: Array in drives:
				var d := _nearest(drive, p)
				if d.x < near.x:
					near = d
					path_width = 3.0
			h = lerpf(h, near.y, 1.0 - smoothstep(path_width, path_width + 3.0, near.x))
			var path := 1.0 - smoothstep(path_width - 0.4, path_width + 0.5, near.x)
			h = lerpf(h, GREEN_HEIGHT, 1.0 - smoothstep(17, 22, p.length()))
			var water := river_distance(p)
			h = lerpf(h, WATER_LEVEL - 1.5, 1.0 - smoothstep(-0.2, 3.5, water))
			var pad := false
			for plot: Dictionary in PLOTS:
				var center: Vector3 = plot.pos
				var distance := maxf(absf(p.x - center.x), absf(p.y - center.z))
				h = lerpf(h, center.y, 1.0 - smoothstep(25.0, 30.0, distance))
				if distance <= 25: pad = true
			var bridge := bridge_at(p.x, p.y)
			if bridge >= 0: h = BRIDGES[bridge].height
			_heights[k] = h
			_paths[k] = path
			var block := SurfaceBlocks.MEADOW
			if n > 0.18: block = SurfaceBlocks.FOREST_FLOOR
			elif n > -0.2: block = SurfaceBlocks.GRASS_LUSH
			if edge > 128: block = SurfaceBlocks.GRASS
			if water < 0: block = SurfaceBlocks.RIVERBED
			if pad: block = SurfaceBlocks.GRASS_LUSH
			if path > 0.45: block = SurfaceBlocks.GRAVEL_FINE
			if p.length() < 17: block = SurfaceBlocks.FAN_COBBLE
			if bridge >= 0: block = SurfaceBlocks.PLANKS
			_blocks[k] = block
	_ready_grid = true
	_build_furniture()
	_build_trees()
	for entry: Dictionary in _furniture:
		_register_solid(entry.xform * AABB(-Vector3(entry.size.x, 0, entry.size.z) * 0.5, entry.size))
	for tree: Dictionary in _trees:
		if tree.get("scenery", false): continue
		var s: float = tree.scale
		_register_solid(AABB(tree.pos - Vector3(0.45 * s, 0, 0.45 * s), Vector3(0.9 * s, 3, 0.9 * s)))


static func column(x: float, z: float) -> Vector2i:
	var cx := (floorf(x * 4) + 0.5) * 0.25
	var cz := (floorf(z * 4) + 0.5) * 0.25
	var k := clampi(roundi(cz) - GRID_MIN, 0, GRID_SIZE) * (GRID_SIZE + 1) + clampi(roundi(cx) - GRID_MIN, 0, GRID_SIZE)
	var bridge := bridge_at(cx, cz)
	if bridge >= 0: return Vector2i(roundi(float(BRIDGES[bridge].height) * 4), SurfaceBlocks.PLANKS)
	# A nearest grid material may straddle a deck edge; only the exact deck
	# rectangle creates suspended planks in the terrain generator.
	var block := _blocks[k]
	if block == SurfaceBlocks.PLANKS: block = SurfaceBlocks.GRAVEL_FINE
	return Vector2i(roundi(_sample(_heights, cx, cz) * 4), block)


static func path_weight(x: float, z: float) -> float:
	return _sample(_paths, x, z)


static func scenery_open(x: float, z: float, margin := 0.0) -> bool:
	for plot: Dictionary in PLOTS:
		if maxf(absf(x - plot.pos.x), absf(z - plot.pos.z)) < 26.0 + margin: return false
	if Vector2(x, z).length() < 23.0 + margin: return false
	if path_weight(x, z) > 0.03 or river_distance(Vector2(x, z)) < 3.5 + margin: return false
	return true


static func _build_trees() -> void:
	# The old oak belongs to the square, with a matching trunk on both builds.
	_trees.append({kind = "oak_tall", pos = Vector3(0, GREEN_HEIGHT, -3), yaw = 0.4, scale = 1.6})
	for z in range(-138, 139, 6):
		for x in range(-138, 139, 6):
			var px := x + SurfaceMap.hash01(x, z, 401) * 4
			var pz := z + SurfaceMap.hash01(x, z, 402) * 4
			if maxf(absf(px), absf(pz)) > RIM - 3.0 or not scenery_open(px, pz, 4): continue
			var h := column(px, pz).x * 0.25
			if h > 43 or SurfaceMap.hash01(x, z, 403) > 0.38: continue
			var kinds := ["oak_round", "maple", "blossom", "birch", "maple_gold", "maple_red"]
			if h > 6: kinds = ["fir", "pine_tall", "fir_tall", "birch"]
			var kind: String = kinds[int(SurfaceMap.hash01(x, z, 404) * kinds.size()) % kinds.size()]
			_trees.append({kind = kind, pos = Vector3(px, h, pz), yaw = SurfaceMap.hash01(x, z, 405) * TAU,
				scale = 0.8 + SurfaceMap.hash01(x, z, 406) * 0.45})
	# Firs on the mountains' lower slopes, below the tree line: scenery, no trunks to bump.
	for z in range(-330, 331, 9):
		for x in range(-330, 331, 9):
			var px := x + SurfaceMap.hash01(x, z, 411) * 6
			var pz := z + SurfaceMap.hash01(x, z, 412) * 6
			var edge := pow(pow(absf(px), 8) + pow(absf(pz), 8), 0.125)
			if edge < RIM + 8.0 or edge > RIM + 190.0: continue
			var rise := mountain_rise(px, pz)
			if rise > 62.0 or SurfaceMap.hash01(x, z, 413) > 0.62 - rise / 140.0: continue
			if absf(mountain_rise(px + 3, pz) - rise) > 3.2 or absf(mountain_rise(px, pz + 3) - rise) > 3.2: continue  # not on cliffs
			var kinds := ["fir", "pine_tall", "fir_tall"]
			_trees.append({kind = kinds[int(SurfaceMap.hash01(x, z, 414) * 3) % 3], pos = Vector3(px, surface_height(px, pz) - 0.3, pz),
				yaw = SurfaceMap.hash01(x, z, 415) * TAU, scale = 1.0 + SurfaceMap.hash01(x, z, 416) * 0.6, scenery = true})


static func _furnish(kind: String, xform: Transform3D, size: Vector3) -> void:
	_furniture.append({kind = kind, xform = xform, size = size})


static func _build_furniture() -> void:
	# A fellowship's plot is fenced by its house (PlotFence); free plots are open grass.
	for b: Dictionary in BRIDGES:
		var r: Rect2 = b.rect
		for side in [-1, 1]:
			var p := r.get_center()
			if b.along_x: p.y += side * (r.size.y * 0.5 - 0.15)
			else: p.x += side * (r.size.x * 0.5 - 0.15)
			_furnish("rail", Transform3D(Basis(), Vector3(p.x, b.height, p.y)),
				Vector3(r.size.x, 1.1, 0.25) if b.along_x else Vector3(0.25, 1.1, r.size.y))
	for entry in [[Vector3(-9, GREEN_HEIGHT, -8), 0.5], [Vector3(9, GREEN_HEIGHT, -7), -0.5],
		[Vector3(-10, GREEN_HEIGHT, 5), PI / 2]]:
		_furnish("bench", Transform3D(Basis(Vector3.UP, entry[1]), entry[0]), Vector3(3, 1.1, 0.9))
	_furnish("notice", Transform3D(Basis(), Vector3(-9, GREEN_HEIGHT, 11)), Vector3(3.2, 2.8, 0.5))
	var walked := 0.0
	var next := 9.0
	for i in ROAD.size() - 1:
		var a := ROAD[i]
		var b := ROAD[i + 1]
		var length := a.distance_to(b)
		while next < walked + length:
			var at := a.lerp(b, (next - walked) / length)
			var outward := Vector3(at.x, 0, at.z).normalized() * 4.5
			at += outward
			at.y = column(at.x, at.z).x * 0.25
			if plot_at(at) < 0 and bridge_at(at.x, at.z) < 0 and river_distance(Vector2(at.x, at.z)) > 1.0:
				_furnish("lantern", Transform3D(Basis(), at), Vector3(0.6, 3.5, 0.6))
			next += 18.0
		walked += length


static func _register_solid(box: AABB) -> void:
	for z in range(floori((box.position.z - 0.4) / 8), floori((box.end.z + 0.4) / 8) + 1):
		for x in range(floori((box.position.x - 0.4) / 8), floori((box.end.x + 0.4) / 8) + 1):
			var key := Vector2i(x, z)
			if not _solid_cells.has(key): _solid_cells[key] = []
			_solid_cells[key].append(box)


func ground_height(x: float, z: float) -> float:
	return column(x, z).x * 0.25


func is_walkable(pos: Vector3) -> bool:
	if not pos.is_finite() or maxf(absf(pos.x), absf(pos.z)) >= RIM - 1.0: return false
	for dx in [-0.35, 0.35]:
		for dz in [-0.35, 0.35]:
			if bridge_at(pos.x + dx, pos.z + dz) < 0 and river_distance(Vector2(pos.x + dx, pos.z + dz)) < 0: return false
	var h := ground_height(pos.x, pos.z)
	if h < WATER_LEVEL - 0.1: return false
	for offset in [Vector2(0.5, 0), Vector2(0, 0.5)]:
		if absf(h - ground_height(pos.x + offset.x, pos.z + offset.y)) > 0.75: return false
	for solid: AABB in _solid_cells.get(Vector2i(floori(pos.x / 8), floori(pos.z / 8)), []):
		if pos.y + 0.5 < solid.position.y or pos.y > solid.end.y: continue
		if pos.x > solid.position.x - 0.35 and pos.x < solid.end.x + 0.35 and pos.z > solid.position.z - 0.35 and pos.z < solid.end.z + 0.35: return false
	return true


func clear_segment(a: Vector3, b: Vector3) -> bool:
	var steps := maxi(1, ceili(a.distance_to(b) / 0.3))
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		p.y = ground_height(p.x, p.z)
		if not is_walkable(p): return false
	return true


func is_water(pos: Vector3) -> bool:
	return pos.is_finite() and bridge_at(pos.x, pos.z) < 0 and river_distance(Vector2(pos.x, pos.z)) < 0 and pos.y <= WATER_LEVEL + 0.1


func first_person_at(pos: Vector3) -> bool:
	return FellowshipHouse.inside_any(pos)


func is_road(pos: Vector3) -> bool:
	return path_weight(pos.x, pos.z) > 0.5 or Vector2(pos.x, pos.z).length() < 17 or bridge_at(pos.x, pos.z) >= 0


func region_at(pos: Vector3) -> String:
	if Vector2(pos.x, pos.z).length() < 20: return "Valley Green"
	var plot := plot_at(pos)
	if plot >= 0: return "Fellowship Plot %d" % (plot + 1)
	if ((Vector2(pos.x, pos.z) - POND_CENTER) / POND_RADII).length() < 1.3: return "Willow Pond"
	if pos.z < -122: return "Silverfall"
	return display_name


func map_color(x: int, z: int) -> Color:
	var c := column(x, z)
	if river_distance(Vector2(x, z)) < 0 and bridge_at(x, z) < 0: return WATER_COLOR
	match c.y:
		SurfaceBlocks.PLANKS: return Color("ae8959")
		SurfaceBlocks.GRAVEL_FINE, SurfaceBlocks.FAN_COBBLE: return Color("bcb49b")
		SurfaceBlocks.SNOW_FINE: return Color("edf1ed")
		SurfaceBlocks.MOSS_ROCK: return Color("82877b")
		SurfaceBlocks.FOREST_FLOOR: return Color("426936")
	return Color("7eaa55")


func biome_at(_pos: Vector3) -> BiomeDef:
	if _biome == null:
		_biome = Biomes.get_biome(Biomes.HALL).duplicate()
		_biome.biome_name = display_name
		_biome.indoor = false
		_biome.mood = 1.0
		_biome.sky_top_color = Color("7ba8bc")
		_biome.sky_horizon_color = Color("f6dfb4")
		_biome.sun_color = Color("ffe0ab")
		_biome.sun_energy = 0.95
		_biome.sun_pitch = 32.0
		_biome.ambient_energy = 0.72
		_biome.fog_color = Color("d2d9bf")
		_biome.fog_density = 0.0025
		_biome.volumetric_fog_density = 0.006
		_biome.fog_of_war_enabled = false
	return _biome

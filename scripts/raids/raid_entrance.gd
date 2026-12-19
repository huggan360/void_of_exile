class_name RaidEntrance
extends Node3D
## A raid place's way in on the Surface (RaidSites): a building in 0.25 m voxels that
## belongs to its biome. Some stand above ground, the Catacombs go down into it. Its
## plinth runs well under the ground so it sits on any slope. The front faces +z
## (towards the nearest town); the door is RaidSites.door. Clients only.
##
## Each style is drawn with box fills in voxels (`_fill`), two shades per material
## picked by a hash so stone and timber read as blocks, not flat paint.

const VOXEL := 0.25
const W := 76  # voxels across (x and z)
const H := 60  # voxels tall
const BELOW := 10  # plinth voxels under the ground line

var site_id := ""
var site := {}
var target: InteractionTarget
var _palette := VoxelColorPalette.new()
var _buffer := VoxelBuffer.new()
var _next := 1
var _shades := {}  # name -> [index a, index b]
var _solids: Array[AABB] = []  # collision boxes in voxels
var _glows: Array = []  # [voxel position, size, color]


func _init(p_site_id := "") -> void:
	site_id = p_site_id
	site = RaidSites.site(site_id)


func _ready() -> void:
	position = RaidSites.position(site_id)
	rotation.y = RaidSites.facing(site_id)
	var made: Array = [null]
	var style := str(site.get("style", "manor"))
	var task := WorkerThreadPool.add_task(func() -> void:
		_buffer.create(W, H + BELOW, W)
		match style:
			"maze": _maze()
			"fortress": _fortress()
			"catacombs": _catacombs()
			"observatory": _observatory()
			_: _manor()
		made[0] = VoxModel.mesh_from_buffer(_buffer, _palette))
	while not WorkerThreadPool.is_task_completed(task): await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	if not is_inside_tree(): return
	var mesh := MeshInstance3D.new()
	mesh.mesh = made[0]
	mesh.material_override = VoxModel.material()
	mesh.scale = Vector3.ONE * VOXEL
	# Voxel (0, BELOW, 0) of the box is the ground under its centre.
	mesh.position = Vector3(-W * 0.5 - 1, -BELOW - 1, -W * 0.5 - 1) * VOXEL
	add_child(mesh)
	_add_collision()
	for g: Array in _glows: _glow(g[0], g[1], g[2])
	_add_target()


# --- Building blocks --------------------------------------------------------------

func _shade(key: String, a: Color, b: Color) -> void:
	_palette.set_color(_next, a)
	_palette.set_color(_next + 1, b)
	_shades[key] = [_next, _next + 1]
	_next += 2


## Fills voxels from (x0, y0, z0) to (x1, y1, z1) inclusive; x and z from the centre
## line, y from the ground (negative goes under it). "" clears.
func _fill(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, key: String) -> void:
	var pair: Array = _shades.get(key, [0, 0])
	for y in range(mini(y0, y1), maxi(y0, y1) + 1):
		for z in range(mini(z0, z1), maxi(z0, z1) + 1):
			for x in range(mini(x0, x1), maxi(x0, x1) + 1):
				var vx := x + W / 2
				var vy := y + BELOW
				var vz := z + W / 2
				if vx < 0 or vy < 0 or vz < 0 or vx >= W or vy >= H + BELOW or vz >= W: continue
				var v := 0
				if key != "":
					var h := ((x * 73856093) ^ (y * 19349663) ^ (z * 83492791)) & 0xffff
					v = pair[0] if (h % 7) < 4 else pair[1]
				_buffer.set_voxel(v, vx, vy, vz, VoxelBuffer.CHANNEL_COLOR)


func _solid(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int) -> void:
	var a := Vector3(mini(x0, x1), mini(y0, y1), mini(z0, z1))
	var b := Vector3(maxi(x0, x1) + 1, maxi(y0, y1) + 1, maxi(z0, z1) + 1)
	_solids.append(AABB(a, b - a))


## Fill and collide.
func _wall(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, key: String) -> void:
	_fill(x0, y0, z0, x1, y1, z1, key)
	_solid(x0, y0, z0, x1, y1, z1)


func _add_collision() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Player.TERRAIN_LAYER
	body.collision_mask = 0
	add_child(body)
	for box in _solids:
		var shape := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = box.size * VOXEL
		shape.shape = b
		shape.position = (box.position + box.size * 0.5) * VOXEL
		body.add_child(shape)


## A self-lit patch (a window, a doorway's glow, the seal's light) and its light.
func _glow(at: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size * VOXEL
	mesh.mesh = box
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	mesh.material_override = m
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.position = at * VOXEL
	add_child(mesh)
	if color.v > 0.3:
		var light := OmniLight3D.new()
		light.light_color = color
		light.light_energy = 1.2
		light.omni_range = 6.0
		light.distance_fade_enabled = true
		light.distance_fade_begin = 60.0
		light.distance_fade_length = 20.0
		light.position = at * VOXEL + Vector3(0, 0, 0.6)
		add_child(light)


func _add_target() -> void:
	var definition := Dungeons.definition(str(site.get("dungeon", "")))
	target = InteractionTarget.new()
	target.title = str(definition.get("name", "Raid"))
	target.description = "%s\n[b]Hoards[/b] take a Hoard Key. Put out the %s first, or they wake the keepers." % [
		str(site.get("blurb", "")), str(site.get("wards", "wards"))]
	target.response = ""
	target.action_text = "Enter"
	target.difficulty = float(definition.get("rating", 5.0))
	target.large = true
	target.reach = RaidSites.ENTRANCE_REACH
	target.position = Vector3(0, 1.0, 5.0)
	target.activated.connect(func(_p: Node3D) -> void:
		if Net.is_client(): Net.client.send_action("raid", ["enter", site_id]))
	add_child(target)


## The dark of a doorway, inset so the frame shows round it.
func _doorway(x0: int, y0: int, x1: int, y1: int, z: int, depth := 6) -> void:
	_fill(x0, y0, z - depth, x1, y1, z, "")
	_fill(x0, y0, z - depth - 1, x1, y1, z - depth - 1, "void")


# --- The five places --------------------------------------------------------------

## A wizard's manor the forest took back: stone foot, timber-framed plaster, a steep
## broken roof, a round corner tower, steps up to a dark door. Faint light upstairs.
func _manor() -> void:
	_shade("stone", Color("6a6660"), Color("5a5650"))
	_shade("moss", Color("4e6a34"), Color("5c7a3c"))
	_shade("plaster", Color("cfc3a8"), Color("bfb398"))
	_shade("timber", Color("4a3424"), Color("3e2c1e"))
	_shade("roof", Color("3a3c46"), Color("30323a"))
	_shade("void", Color("0a0808"), Color("0c0a0a"))
	_wall(-24, -BELOW, -16, 24, 3, 14, "stone")
	_fill(-25, 0, -17, 25, 1, 15, "moss")
	_fill(-24, 2, -16, 24, 3, 14, "stone")
	# Walls: two floors of plaster in a timber frame.
	_wall(-22, 4, -14, 22, 30, 12, "plaster")
	_fill(-21, 5, -13, 21, 29, 11, "")
	for x in [-22, -11, 0, 11, 22]: _fill(x, 4, 12, x + 1, 30, 12, "timber")
	for y in [4, 16, 17, 30]: _fill(-22, y, 12, 22, y, 12, "timber")
	for x in [-22, 22]: _fill(x, 4, -14, x, 30, 12, "timber")
	# A steep roof with a flat ridge, a hole broken through its right slope; gables at both ends.
	for i in 16:
		_fill(-23 + i, 31 + i, -15, -23 + i, 31 + i, 13, "roof")
		_fill(23 - i, 31 + i, -15, 23 - i, 31 + i, 13, "roof")
		_fill(-22 + i, 31 + i, -14, 22 - i, 31 + i, -14, "plaster")
		_fill(-22 + i, 31 + i, 12, 22 - i, 31 + i, 12, "plaster")
	_fill(-8, 46, -15, 8, 46, 13, "roof")
	_fill(10, 34, -5, 18, 43, 5, "")
	# The round tower on the left corner.
	for y in range(4, 46):
		for z in range(-6, 7):
			for x in range(-6, 7):
				var d := Vector2(x, z).length()
				if d <= 6.2 and d > 4.8: _fill(-26 + x, y, 10 + z, -26 + x, y, 10 + z, "stone" if y < 8 else "plaster")
	_solid(-32, 0, 4, -20, 45, 16)
	for y in range(46, 58):
		var r := 7.0 - (y - 46) * 0.6
		for z in range(-7, 8):
			for x in range(-7, 8):
				if Vector2(x, z).length() <= r: _fill(-26 + x, y, 10 + z, -26 + x, y, 10 + z, "roof")
	# Door, steps and windows.
	_doorway(-4, 4, 4, 16, 12, 6)
	_fill(-5, 17, 12, 5, 18, 13, "timber")
	for s in 4: _fill(-7 + s, 3 - s, 13 + s * 2, 7 - s, 3 - s, 14 + s * 2, "stone")
	for x in [-16, 12]:
		_doorway(x, 8, x + 4, 13, 12, 2)
		_doorway(x, 21, x + 4, 26, 12, 2)
	_glows.append([Vector3(-14, 23.5, 11.0), Vector3(3, 4, 0.4), Color("ffb070")])
	# Ivy and roots up the walls.
	for k in 18:
		var x := (k * 37) % 44 - 22
		var top := 6 + (k * 13) % 20
		_fill(x, 4, 13, x, top, 13, "moss")


## A wall of hedge with a stone arch in it; two worn statues keep the way in.
func _maze() -> void:
	_shade("hedge", Color("2f5a26"), Color("3a6a2e"))
	_shade("leaf", Color("4c7d36"), Color("588c3e"))
	_shade("stone", Color("8a8678"), Color("7a7668"))
	_shade("moss", Color("5a7a3a"), Color("6a8a44"))
	_shade("void", Color("0c140a"), Color("0e160c"))
	_shade("flower", Color("e0d070"), Color("e8a0c0"))
	_wall(-36, -BELOW, -6, 36, 0, 6, "hedge")
	_wall(-36, 1, -4, -7, 18, 4, "hedge")
	_wall(7, 1, -4, 36, 18, 4, "hedge")
	# Leafy, uneven tops and faces.
	for x in range(-36, 37, 2):
		if absi(x) < 7: continue
		var bump := 18 + ((x * 31) % 3)
		_fill(x, 18, -4, x + 1, bump, 4, "leaf")
		_fill(x, 2 + absi(x * 7) % 12, 5, x, 2 + absi(x * 7) % 12, 5, "flower")
	# The arch.
	_wall(-10, 1, -5, -7, 22, 5, "stone")
	_wall(7, 1, -5, 10, 22, 5, "stone")
	for i in 8:
		_fill(-7 + i, 18 + i / 2, -5, 7 - i, 18 + i / 2, 5, "stone")
	_fill(-10, 22, -5, 10, 25, 5, "stone")
	_fill(-11, 26, -6, 11, 26, 6, "moss")
	_doorway(-6, 1, 6, 17, 5, 10)
	# Statues: a cloaked watcher either side.
	for side in [-1, 1]:
		var cx: int = side * 16
		_wall(cx - 3, 1, 8, cx + 3, 3, 14, "stone")
		_wall(cx - 2, 4, 9, cx + 2, 15, 13, "stone")
		_fill(cx - 2, 16, 9, cx + 2, 19, 13, "moss")
		_fill(cx - 1, 20, 10, cx + 1, 22, 12, "stone")
	_glows.append([Vector3(0, 9, -6), Vector3(10, 14, 0.4), Color("1a3a16")])


## A frost-bitten gatehouse: two square towers, a battlemented wall, a raised
## portcullis over a dark gate, snow on every ledge.
func _fortress() -> void:
	_shade("stone", Color("5c6670"), Color("4e5862"))
	_shade("dark", Color("3a424a"), Color("343c44"))
	_shade("snow", Color("eef4fa"), Color("dfe8f0"))
	_shade("iron", Color("22262a"), Color("1a1e22"))
	_shade("void", Color("06080a"), Color("080a0c"))
	_shade("banner", Color("2a4a7a"), Color("22406c"))
	_wall(-30, -BELOW, -10, 30, 0, 10, "dark")
	_wall(-20, 1, -6, 20, 30, 6, "stone")
	for side in [-1, 1]:
		var cx: int = side * 22
		_wall(cx - 8, 1, -9, cx + 8, 44, 9, "stone")
		for x in range(cx - 8, cx + 9, 4): _fill(x, 45, -9, x + 1, 48, 9, "stone")
		_fill(cx - 8, 44, -9, cx + 8, 44, 9, "snow")
		for y in [16, 30]: _doorway(cx - 1, y, cx + 1, y + 5, 9, 2)
		_fill(side * 14 - 2, 12, 7, side * 14 + 2, 26, 7, "banner")
	for x in range(-20, 21, 4): _fill(x, 31, -6, x + 1, 34, 6, "stone")
	_fill(-20, 30, -6, 20, 30, 6, "snow")
	_doorway(-8, 1, 8, 20, 6, 11)
	for i in 4: _fill(-8 + i * 2, 21 - i, 6, 8 - i * 2, 21 - i, 6, "stone")
	# The portcullis, raised two thirds.
	for x in range(-8, 9, 3): _fill(x, 14, 7, x, 20, 7, "iron")
	_fill(-8, 14, 7, 8, 14, 7, "iron")
	for x in range(-28, 29, 5): _fill(x, 1, 9, x + 2, 1, 10, "snow")
	_glows.append([Vector3(0, 6, -6), Vector3(14, 10, 0.4), Color("ffb060").darkened(0.7)])


## The way down to the dead: a crypt on a low mound of old stone, three broad steps up
## to its pillared door, and inside the door a stair going down into the dark.
## (The Surface's own ground can't be cut here, so the stair sinks into the mound.)
func _catacombs() -> void:
	_shade("stone", Color("b8b0a0"), Color("a8a090"))
	_shade("dark", Color("6a6458"), Color("5a5448"))
	_shade("bone", Color("e0d8c0"), Color("d0c8b0"))
	_shade("void", Color("040304"), Color("060506"))
	_shade("moss", Color("5a5a44"), Color("4a4a38"))
	_wall(-26, -BELOW, -26, 26, 6, 10, "dark")
	_fill(-26, 6, -26, 26, 6, 10, "moss")
	for s in 3: _wall(-12 + s, 0, 11 + s * 3, 12 - s, 5 - s * 2, 13 + s * 3, "stone")
	# The crypt house: thick walls, pillars before the door, a heavy lintel and a pediment.
	_wall(-12, 7, -22, 12, 22, -20, "stone")
	_wall(-12, 7, -22, -10, 22, 6, "stone")
	_wall(10, 7, -22, 12, 22, 6, "stone")
	for x in [-9, 7]: _wall(x, 7, 7, x + 2, 22, 9, "stone")
	_fill(-12, 23, -22, 12, 25, 9, "stone")
	for i in 8: _fill(-12 + i, 26 + i, -22, 12 - i, 26 + i, 9, "dark")
	_fill(-2, 28, 9, 2, 31, 9, "bone")
	# The stair: cut down through the mound, step by step, into the dark.
	_fill(-6, 1, -19, 6, 22, 5, "")
	for s in 6: _fill(-6, 1, 5 - s * 4, 6, 6 - s, 2 - s * 4, "stone")
	_fill(-6, 1, -20, 6, 22, -20, "void")
	_fill(-6, 1, -19, 6, 1, -19, "void")
	# Bones and candle stubs on the mound.
	for k in 14:
		var x := (k * 29) % 48 - 24
		var z := (k * 17) % 32 - 22
		if absi(x) < 14 and z > -24: continue
		_fill(x, 7, z, x + 1, 7, z, "bone")
	for side in [-1, 1]:
		_fill(side * 14, 1, 14, side * 14, 4, 14, "bone")
		_glows.append([Vector3(side * 14, 5, 14), Vector3(1, 1.5, 1), Color("c8f0a0")])


## A round stone tower crowned with a dome split by a glowing slit, a brass telescope
## pointing at the sky, a tall door at its foot.
func _observatory() -> void:
	_shade("marble", Color("d8d4e4"), Color("c8c4d4"))
	_shade("dark", Color("8a84a0"), Color("7a7490"))
	_shade("dome", Color("4a4878"), Color("40406c"))
	_shade("brass", Color("c8a050"), Color("b89040"))
	_shade("void", Color("06060c"), Color("08080e"))
	_wall(-20, -BELOW, -20, 20, 2, 20, "dark")
	for y in range(3, 44):
		for z in range(-15, 16):
			for x in range(-15, 16):
				var d := Vector2(x, z).length()
				if d <= 14.5 and d > 12.5: _fill(x, y, z, x, y, z, "marble" if y % 8 != 0 else "dark")
	_solid(-14, 3, -14, 14, 43, 14)
	for y in range(44, 58):
		var r := sqrt(maxf(0.0, 16.0 * 16.0 - pow((y - 44) * 1.15, 2)))
		for z in range(-16, 17):
			for x in range(-16, 17):
				var d := Vector2(x, z).length()
				if d <= r and d > r - 2.0: _fill(x, y, z, x, y, z, "dome")
	_fill(-1, 46, -16, 1, 58, 16, "")
	_glows.append([Vector3(0, 52, 0), Vector3(1.5, 12, 30), Color("bca8ff")])
	# The telescope through the slit.
	for i in 18: _fill(-1, 48 + i / 2, -2 + i, 1, 50 + i / 2, -2 + i, "brass")
	_doorway(-4, 3, 4, 20, 14, 4)
	for i in 3: _fill(-6 + i, 21 + i, 14, 6 - i, 21 + i, 14, "marble")
	for s in 3: _fill(-7, 2 - s, 15 + s * 2, 7, 2 - s, 16 + s * 2, "marble")
	_glows.append([Vector3(0, 11, 9.4), Vector3(7, 16, 0.4), Color("3a3070")])

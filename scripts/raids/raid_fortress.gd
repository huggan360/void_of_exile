class_name RaidFortress
extends RefCounted
## Ironhold Fortress, built to its concept art (~/tmp/raid_concepts/fortress_1/2):
## a snowy courtyard ringed by stone-and-timber halls under steep snowy slate roofs
## with dormers, a crenellated curtain wall with round corner towers, a twin-towered
## gatehouse with fire baskets, barracks, cells, a treasury heaped with gold, and
## plank doors that open (RaidDoor). The plan (RaidPlans) and its collision are
## unchanged: this only decides how every cell looks. Boxes go through
## RaidInterior's batches, so the whole place stays a few hundred draw calls.

const STONE_F := 0
const TIMBER_F := 1
const WEAVE_F := 2
const METAL_F := 3
const STONES := [Color("959aa4"), Color("838893"), Color("a3a7ae"), Color("767b86"), Color("8b8f97")]
const MORTAR := Color("3c3e47")
const CAP := Color("858a93")
const SLATE := Color("4a5571")
const SLATE_B := Color("3f4963")
const SLATE_C := Color("55607b")
const SNOW := Color("eef3fa")
const SNOW_SHADE := Color("d3deec")
const ICE := Color("c6e4f4")
const TIMBER := Color("74502f")
const TIMBER_DARK := Color("4e3322")
const PLANK := Color("8d5e39")
const RED := Color("962c2c")
const RED_DARK := Color("6e1f24")
const GOLD := Color("e8b43a")
const GOLD_DEEP := Color("c98f25")
const SILVER := Color("c9d0d8")
const STEEL := Color("aab3bf")
const IRON := Color("33363f")
const GLOW := Color("ffc56a")
const FIRE := Color("ff9a2e")
const LAMP := Color("ffb260")
const PINE := Color("2f5b40")
const FLOOR_Y := 1.0
const EAVE := 6.0  # hall walls and roof eaves (world y)
const CURTAIN := 8.2  # wall-walk of the curtain and the gate wall
const SECTION := 3.18  # the closed cut under the game camera's roof section (below its dark rim band)
# Halls in plan cells, inclusive: x0, z0, x1, z1, ridge runs along x.
const HALLS := [
	[2, 1, 15, 13, true], [16, 1, 37, 13, true], [38, 1, 51, 13, true],
	[2, 14, 15, 31, false], [38, 14, 51, 31, false],
	[2, 32, 15, 41, true], [16, 34, 37, 41, true], [38, 32, 51, 41, true],
]
const PATTERNS := [[1.0, 1.0], [0.5, 1.0, 0.5], [0.7, 0.6, 0.7], [1.2, 0.8], [0.8, 1.2], [0.6, 0.8, 0.6]]
const DIRECTIONS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var b: RaidInterior
var rows: Array
var _hall_index := 0


func _init(builder: RaidInterior) -> void:
	b = builder
	rows = builder.rows


func build() -> void:
	b._section_filter()
	_treasury_gate()  # the first moving part: the winch follows _motion[0]
	b._chest_settings()
	_reserve_lanes()
	_floors()
	_walls()
	_curtain()
	_gatehouse()
	for i in HALLS.size():
		_hall_index = i
		_roof(HALLS[i])
	_keep_front()
	_doors()
	_courtyard()
	_barracks()
	_jail()
	_treasury()
	_keep_hall()
	_armory()
	_stores()
	_woodshed()
	_mess()
	_entry_hall()
	_outside()
	b._frame = Transform3D.IDENTITY


# --- helpers -----------------------------------------------------------------

func bx(at: Vector3, size: Vector3, color: Color, finish := STONE_F, mode := 0, yaw := 0.0) -> void:
	b._box(at, size, color, mode, yaw, finish)

func open(x: int, z: int) -> bool:
	return RaidInterior.is_open(rows, Vector2i(x, z))

func cell_at(x: int, z: int) -> Vector3:
	return b._at(Vector2i(x, z))

static func wx(x: float) -> float:
	return (x - 27.0) * 2.0

static func wz(z: float) -> float:
	return (z - 22.0) * 2.0

func outdoor(x: int, z: int) -> bool:
	return RaidInterior.outdoors("fortress", Vector2i(x, z))

func curtain_cell(x: int, z: int) -> bool:
	return x <= 1 or x >= 52 or z == 0 or z >= 42

func gate_band(x: int, z: int) -> bool:
	return z in [32, 33] and x >= 16 and x <= 37

func zone(x: int, z: int) -> String:
	if outdoor(x, z): return "yard"
	if Rect2i(2, 17, 10, 12).has_point(Vector2i(x, z)): return "barracks"
	if Rect2i(42, 17, 10, 12).has_point(Vector2i(x, z)): return "jail"
	if Rect2i(23, 1, 8, 5).has_point(Vector2i(x, z)): return "treasury"
	if Rect2i(20, 6, 14, 8).has_point(Vector2i(x, z)): return "keep"
	if Rect2i(2, 2, 9, 9).has_point(Vector2i(x, z)) or Rect2i(11, 2, 9, 5).has_point(Vector2i(x, z)): return "armory"
	if Rect2i(34, 2, 18, 9).has_point(Vector2i(x, z)): return "stores"
	if Rect2i(2, 33, 9, 9).has_point(Vector2i(x, z)): return "woodshed"
	if Rect2i(43, 33, 9, 9).has_point(Vector2i(x, z)): return "mess"
	return "hall"

func lamp(local: Vector3, tint := LAMP, energy := 3.2, reach := 8.0) -> void:
	b._light(b._frame * local, tint, energy, reach)

## Places a prop authored round its own origin (back at -z) if the floor is free.
func put(pos: Vector3, yaw: float, half: Vector2, prop: Callable) -> bool:
	var h := half if absf(sin(yaw)) < 0.7 else Vector2(half.y, half.x)
	if not b._space(pos, h): return false
	b._reserve(pos, h)
	b._frame = Transform3D(Basis(Vector3.UP, yaw), pos)
	prop.call()
	b._frame = Transform3D.IDENTITY
	return true

func n_of(a: int, c: int, d := 0) -> int:
	return posmod(hash(Vector3i(a, c, d)), 1000)


# --- lanes, floors ---------------------------------------------------------------

## Walking lanes stay clear of furniture: the cross passage, the corridors,
## the yard's two paths and the way from the entry to the treasury.
func _reserve_lanes() -> void:
	b._reserve(Vector3(0, 1, 2), Vector2(50, 1.4))
	b._reserve(Vector3(0, 1, 2), Vector2(1.6, 40))
	b._reserve(Vector3(0, 1, 32), Vector2(50, 1.2))
	for x: float in [-40.0, 40.0]:
		b._reserve(Vector3(x, 1, -16), Vector2(1.5, 7))
		b._reserve(Vector3(x, 1, 18), Vector2(1.5, 5))

func _floors() -> void:
	for z in rows.size():
		for x in rows[z].length():
			if not open(x, z): continue
			var at := cell_at(x, z)
			var n := n_of(x, z, 3)
			match zone(x, z):
				"yard": _snow(x, z, at, n)
				"barracks", "keep", "stores", "mess": _planks(at, n, zone(x, z) in ["keep", "stores"])
				"treasury": _flags(at, n, Color("4f4a52"))
				_: _flags(at, n, Color("5d606a"))

func _snow(x: int, z: int, at: Vector3, n: int) -> void:
	var lane := absf(at.x) < 2.5 or (at.z > -0.5 and at.z < 4.5)
	bx(at, Vector3(2, 0.06, 2), (Color("c9d6e6") if lane else SNOW_SHADE).darkened(n % 5 * 0.018))
	if lane:
		# Trodden snow with footprints along the paths.
		for i in 3:
			var p := Vector3(0.35 * (1 if i % 2 else -1), 0.04, -0.6 + i * 0.6)
			if absf(at.x) >= 2.5: p = Vector3(p.z, 0.04, p.x)
			bx(at + p, Vector3(0.2, 0.012, 0.32), Color("9fb2c8"), STONE_F, 0, 0.15 * (n % 3))
		return
	# Drifts and buried paving.
	if n % 4 == 0:
		for i in 3:
			bx(at + Vector3(cos(i * 2.3 + n) * 0.55, 0.05 + i * 0.03, sin(i * 2.3 + n) * 0.55), Vector3(0.9 - i * 0.15, 0.1 + i * 0.05, 0.8 - i * 0.12), SNOW)
	elif n % 4 == 1:
		for i in 2:
			bx(at + Vector3(i - 0.5, 0.035, (n % 3 - 1) * 0.4), Vector3(0.9, 0.05, 0.9), Color("7c8593").lightened(i * 0.06))
	if not open(x - 1, z) or not open(x + 1, z) or not open(x, z - 1) or not open(x, z + 1):
		bx(at + Vector3(0, 0.12, 0), Vector3(1.6, 0.2, 1.6), SNOW)

func _planks(at: Vector3, n: int, across: bool) -> void:
	for i in 5:
		var shade := PLANK.darkened(((n + i * 3) % 7) * 0.035)
		var lift := 0.03 + (n + i) % 5 * 0.008
		if across: bx(at + Vector3(i * 0.4 - 0.8, 0, 0), Vector3(0.38, lift, 1.98), shade, TIMBER_F)
		else: bx(at + Vector3(0, 0, i * 0.4 - 0.8), Vector3(1.98, lift, 0.38), shade, TIMBER_F)

func _flags(at: Vector3, n: int, tone: Color) -> void:
	for i in 4:
		var h := 0.03 + posmod(n + i * 7, 5) * 0.009
		bx(at + Vector3(i % 2 - 0.5, 0, i / 2 - 0.5), Vector3(0.95, h, 0.95), tone.lightened(((n + i * 5) % 7) * 0.02))


# --- walls -----------------------------------------------------------------------

## Courses of big grey blocks on one face, from y0 to y1 (world). Local x runs
## along the face, +z out of it; origin is the face itself.
func _masonry(origin: Vector3, yaw: float, y0: float, y1: float, seed: int, width := 2.0) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var course := 0
	var y := y0
	while y < y1 - 0.06:
		var h := minf(0.5, y1 - y)
		var pattern: Array = PATTERNS[posmod(seed + course * 3, PATTERNS.size())]
		var scale := width / 2.0
		var x := -width * 0.5
		for i in pattern.size():
			var w: float = pattern[i] * scale
			var n := n_of(seed, course, i)
			var shade: Color = STONES[n % STONES.size()].darkened((n / 7 % 5) * 0.028)
			var depth := 0.16
			if course == 0 and y0 <= FLOOR_Y + 0.1:
				shade = shade.darkened(0.18)
				depth = 0.26
			var out := (n / 31 % 4) * 0.014
			bx(origin + basis * Vector3(x + w * 0.5, y + h * 0.5 - origin.y, out - depth * 0.5 + 0.08), Vector3(w - 0.05, h - 0.05, depth), shade, STONE_F, 0, yaw)
			x += w
		y += 0.5
		course += 1

func _walls() -> void:
	for z in rows.size():
		for x in rows[z].length():
			if open(x, z) or curtain_cell(x, z): continue
			var at := cell_at(x, z)
			var top := CURTAIN if gate_band(x, z) else EAVE
			# The closed cut the game camera's roof section shows.
			for i in 4:
				bx(Vector3(at.x + (i % 2 - 0.5), SECTION, at.z + (i / 2 - 0.5)), Vector3(0.97, 0.2 + (n_of(x, z, i) % 3) * 0.015, 0.97), CAP.darkened(n_of(x, z, i) % 5 * 0.035))
			var faces: Array[Vector2i] = []
			for dir: Vector2i in DIRECTIONS:
				if open(x + dir.x, z + dir.y): faces.append(dir)
			var above_hall := gate_band(x, z) and not open(x, z + 1) and not gate_band(x, z + 1)
			if faces.is_empty() and not above_hall: continue
			bx(Vector3(at.x, (FLOOR_Y + top) * 0.5, at.z), Vector3(1.9, top - FLOOR_Y, 1.9), MORTAR)
			bx(Vector3(at.x, top + 0.06, at.z), Vector3(2.02, 0.14, 2.02), CAP)
			if above_hall:
				_masonry(Vector3(at.x, 0, at.z + 1.0), 0.0, EAVE - 0.5, CURTAIN, x * 97 + z * 13)
			for dir: Vector2i in faces:
				var yaw := atan2(float(dir.x), float(dir.y))
				var face := Vector3(at.x + dir.x, 0, at.z + dir.y)
				_masonry(face, yaw, FLOOR_Y, top, x * 131 + z * 17 + dir.x * 5 + dir.y * 3)
				b._frame = Transform3D(Basis(Vector3.UP, yaw), face)
				if outdoor(x + dir.x, z + dir.y): _facade(x, z, top)
				else: _room_face(x, z, zone(x + dir.x, z + dir.y))
				b._frame = Transform3D.IDENTITY

## A hall wall inside: timber posts and a beam round the room, lanterns,
## banners and shields; chains in the cells.
func _room_face(x: int, z: int, where: String) -> void:
	var post := (x + z) % 2 == 0
	var n := n_of(x, z, 11)
	bx(Vector3(0, EAVE - 0.6, 0.14), Vector3(2.02, 0.36, 0.26), TIMBER_DARK, TIMBER_F)
	bx(Vector3(0, FLOOR_Y + 1.6, 0.1), Vector3(2.02, 0.12, 0.14), TIMBER_DARK, TIMBER_F)
	if post:
		bx(Vector3(0, (FLOOR_Y + EAVE) * 0.5 - 0.3, 0.17), Vector3(0.36, EAVE - FLOOR_Y - 0.6, 0.3), TIMBER, TIMBER_F)
		for i in 2: bx(Vector3(0, EAVE - 0.95 - i * 0.22, 0.32 + i * 0.1), Vector3(0.34, 0.2, 0.3 - i * 0.1), TIMBER_DARK, TIMBER_F)
		if n % 2 == 0: _wall_lantern(Vector3(0, FLOOR_Y + 2.25, 0.32))
		return
	match where:
		"jail":
			if n % 3 == 0: _shackles(Vector3(0, FLOOR_Y + 2.2, 0.08))
		"barracks", "keep", "hall", "treasury":
			if n % 5 == 0: _banner(Vector3(0, FLOOR_Y + 4.3, 0.12), 2.4)
			elif n % 5 == 2 and where != "treasury": _shield(Vector3(0, FLOOR_Y + 2.5, 0.12))
		"armory":
			if n % 3 == 0: _shield(Vector3(0, FLOOR_Y + 2.5, 0.12))
		_:
			if n % 7 == 0: _banner(Vector3(0, FLOOR_Y + 4.3, 0.12), 2.2)

## A wall seen from the yard: stone below, a timber storey above with lit windows.
func _facade(x: int, z: int, top: float) -> void:
	var n := n_of(x, z, 5)
	bx(Vector3(0, FLOOR_Y + 0.2, 0.55), Vector3(2.02, 0.22 + (n % 3) * 0.08, 0.9), SNOW)
	if top > EAVE: return  # the gate wall stays bare stone
	bx(Vector3(0, 3.45, 0.14), Vector3(2.04, 0.32, 0.3), TIMBER_DARK, TIMBER_F)
	bx(Vector3(0, 3.66, 0.3), Vector3(2.04, 0.1, 0.5), SNOW)
	bx(Vector3(0, EAVE - 0.3, 0.12), Vector3(2.04, 0.3, 0.26), TIMBER_DARK, TIMBER_F)
	bx(Vector3(-0.95, 4.7, 0.16), Vector3(0.28, 2.3, 0.26), TIMBER, TIMBER_F)
	if (x + z) % 2 == 1:
		# A lit window with shutters, mullions and a snowy sill.
		bx(Vector3(0, 4.55, 0.06), Vector3(0.95, 1.05, 0.08), GLOW, STONE_F, 1)
		bx(Vector3(0, 4.55, 0.13), Vector3(0.08, 1.05, 0.08), IRON, METAL_F)
		bx(Vector3(0, 4.55, 0.13), Vector3(0.95, 0.08, 0.08), IRON, METAL_F)
		for side: float in [-1.0, 1.0]: bx(Vector3(side * 0.66, 4.55, 0.16), Vector3(0.36, 1.15, 0.08), TIMBER, TIMBER_F)
		bx(Vector3(0, 3.98, 0.24), Vector3(1.15, 0.12, 0.34), TIMBER_DARK, TIMBER_F)
		bx(Vector3(0, 4.08, 0.24), Vector3(1.1, 0.08, 0.3), SNOW)
		lamp(Vector3(0, 4.5, 1.0), Color("ffc27a"), 1.6, 5.0)
	elif n % 3 == 0:
		_banner(Vector3(0, 5.5, 0.16), 2.6)
	if n % 4 == 1: _wall_lantern(Vector3(-0.95, 3.0, 0.32))


# --- curtain wall, towers, gatehouse -----------------------------------------------

func _curtain() -> void:
	# Each side: inner face, outer face, wall-walk, merlons on the outer edge.
	var sides := [
		[Vector3(0, 0, -44), Vector3(1, 0, 0), 108.0, 4.0, Vector2i(0, 1)],  # north, inner faces +z
		[Vector3(0, 0, 42), Vector3(1, 0, 0), 108.0, 4.0, Vector2i(0, -1)],  # south
		[Vector3(-52, 0, 0), Vector3(0, 0, 1), 84.0, 4.0, Vector2i(1, 0)],  # west
		[Vector3(52, 0, 0), Vector3(0, 0, 1), 84.0, 4.0, Vector2i(-1, 0)],  # east
	]
	for s: Array in sides:
		var mid: Vector3 = s[0]
		var along: Vector3 = s[1]
		var length: float = s[2]
		var thick: float = s[3]
		var inward: Vector2i = s[4]
		var inn := Vector3(inward.x, 0, inward.y)
		var yaw_in := atan2(inn.x, inn.z)
		var yaw_out := atan2(-inn.x, -inn.z)
		var size := along * length + inn.abs() * (thick - 0.2) + Vector3(0, CURTAIN - 0.4, 0)
		bx(mid + Vector3(0, (CURTAIN + 0.4) * 0.5, 0), size, MORTAR)
		var segments := int(length / 2.0)
		for k in segments:
			var t := -length * 0.5 + 1.0 + k * 2.0
			var p := mid + along * t
			# Inner face: hidden behind hall walls up to the eaves.
			var cell := Vector2i(floori(p.x * 0.5 + 27 + inn.x * 1.2), floori(p.z * 0.5 + 22 + inn.z * 1.2))
			var y0 := FLOOR_Y if open(cell.x, cell.y) else EAVE - 0.5
			_masonry(p + inn * thick * 0.5, yaw_in, y0, CURTAIN, k * 41 + int(mid.x + mid.z))
			_masonry(p - inn * thick * 0.5, yaw_out, 0.4, CURTAIN, k * 53 + int(mid.x - mid.z) + 7)
			# Wall-walk, snow and the merlons.
			bx(p + Vector3(0, CURTAIN + 0.05, 0), along * 2.0 + inn.abs() * thick + Vector3(0, 0.14, 0), CAP)
			bx(p + Vector3(0, CURTAIN + 0.16, 0) + inn * 0.3, along * 1.9 + inn.abs() * (thick - 1.4) + Vector3(0, 0.1, 0), SNOW.darkened((k % 3) * 0.03))
			var merlon := p - inn * (thick * 0.5 - 0.4) + Vector3(0, CURTAIN + 0.7, 0)
			bx(merlon, along * 1.15 + inn.abs() * 0.8 + Vector3(0, 1.3, 0), STONES[k % STONES.size()])
			bx(merlon + Vector3(0, 0.72, 0), along * 1.25 + inn.abs() * 0.9 + Vector3(0, 0.16, 0), SNOW)
			bx(p + inn * (thick * 0.5 - 0.25) + Vector3(0, CURTAIN + 0.35, 0), along * 2.0 + inn.abs() * 0.5 + Vector3(0, 0.6, 0), STONES[(k + 2) % STONES.size()].darkened(0.08))
			bx(p + inn * (thick * 0.5 - 0.25) + Vector3(0, CURTAIN + 0.7, 0), along * 2.0 + inn.abs() * 0.6 + Vector3(0, 0.1, 0), SNOW)
			b._frame = Transform3D(Basis(Vector3.UP, yaw_out), p - inn * thick * 0.5)
			if k % 6 == 3: _slit(Vector3(0, 5.0, 0.05))
			if k % 7 == 1:
				_banner(Vector3(0, CURTAIN - 0.4, 0.16), 3.4)
			if k % 12 == 6:
				for i in 5:
					var w := 1.8 - i * 0.22
					bx(Vector3(0, 0.4 + i * 1.4, 0.5 - i * 0.06), Vector3(w, 1.4, 1.0 - i * 0.14), STONES[i % STONES.size()].darkened(0.06))
			b._frame = Transform3D.IDENTITY
	for corner: Vector3 in [Vector3(-52, 0, -44), Vector3(52, 0, -44), Vector3(-52, 0, 42), Vector3(52, 0, 42)]:
		_tower(corner, 5.2, 14.5, -corner.normalized())

## A round tower of block rings with a corbelled parapet, merlons and a fire basket.
func _tower(center: Vector3, radius: float, top: float, facing: Vector3) -> void:
	var core := Vector3(radius * 1.38, top - 1.7, radius * 1.38)
	bx(center + Vector3(0, core.y * 0.5 + 0.4, 0), core, MORTAR)
	bx(center + Vector3(0, core.y * 0.5 + 0.4, 0), core, MORTAR, STONE_F, 0, PI * 0.25)
	var count := maxi(12, roundi(TAU * radius / 1.15))
	var course := 0
	var y := 0.4
	while y < top - 1.6:
		for i in count:
			var a := (i + (course % 2) * 0.5) * TAU / count
			var n := n_of(int(center.x), course, i)
			var shade: Color = STONES[n % STONES.size()].darkened((n / 5 % 4) * 0.03)
			bx(center + Vector3(cos(a) * radius, y + 0.25, sin(a) * radius), Vector3(0.62, 0.46, TAU * radius / count * 0.97), shade, STONE_F, 0, -a)
		y += 0.5
		course += 1
	# Corbels, parapet and merlons.
	var ring := radius + 0.45
	for i in count:
		var a := i * TAU / count
		bx(center + Vector3(cos(a) * (radius + 0.2), top - 1.45, sin(a) * (radius + 0.2)), Vector3(0.7, 0.3, 0.5), STONES[i % 3].darkened(0.12), STONE_F, 0, -a)
		bx(center + Vector3(cos(a) * ring, top - 0.85, sin(a) * ring), Vector3(0.6, 1.0, TAU * ring / count), STONES[(i + 1) % STONES.size()], STONE_F, 0, -a)
		if i % 2 == 0:
			bx(center + Vector3(cos(a) * ring, top + 0.05, sin(a) * ring), Vector3(0.6, 0.8, TAU * ring / count * 0.9), STONES[i % STONES.size()], STONE_F, 0, -a)
			bx(center + Vector3(cos(a) * ring, top + 0.52, sin(a) * ring), Vector3(0.68, 0.16, TAU * ring / count), SNOW, STONE_F, 0, -a)
		else:
			bx(center + Vector3(cos(a) * ring, top - 0.3, sin(a) * ring), Vector3(0.66, 0.12, TAU * ring / count), SNOW, STONE_F, 0, -a)
	bx(center + Vector3(0, top - 1.2, 0), Vector3(radius * 1.8, 0.3, radius * 1.8), CAP)
	bx(center + Vector3(0, top - 1.0, 0), Vector3(radius * 1.5, 0.12, radius * 1.5), SNOW_SHADE)
	b._frame = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.6), center + Vector3(0, top - 1.0, 0))
	_fire_basket()
	b._frame = Transform3D.IDENTITY
	# Slit windows and a banner on the side that faces in.
	var yaw := atan2(facing.x, facing.z)
	b._frame = Transform3D(Basis(Vector3.UP, yaw), center + facing * (radius + 0.36))
	for h: float in [4.5, 8.5]: _slit(Vector3(0, h, 0))
	_banner(Vector3(0, top - 2.2, 0.12), 3.8)
	b._frame = Transform3D.IDENTITY

func _gatehouse() -> void:
	# The passage from the entry hall into the yard, between two towers.
	for side: float in [-1.0, 1.0]:
		_tower(Vector3(side * 10.0, 0, 23.0), 3.9, 13.0, Vector3(0, 0, -1))
	# A bridge over the passage carrying the wall-walk, and a raised portcullis.
	for k in 6:
		var x := -5.0 + k * 2.0
		_masonry(Vector3(x, 0, 20.0), PI, 5.4, CURTAIN, k * 7 + 3)
		_masonry(Vector3(x, 0, 24.0), 0.0, 5.4, CURTAIN, k * 11 + 5)
	bx(Vector3(0, (5.4 + CURTAIN) * 0.5, 22), Vector3(12, CURTAIN - 5.4, 3.8), MORTAR)
	bx(Vector3(0, 5.3, 22), Vector3(12.2, 0.25, 4.2), STONES[2].darkened(0.1))
	bx(Vector3(0, CURTAIN + 0.1, 22), Vector3(12, 0.16, 4), SNOW)
	for side: float in [-1.0, 1.0]:
		for i in 4:
			# Voussoirs stepping in at the corners of the opening.
			bx(Vector3(side * (5.6 - i * 0.35), 5.0 - i * 0.35, 22), Vector3(0.8, 0.45, 4.1), STONES[(i + 1) % STONES.size()])
		for k in 6:
			var mz := 20.4 if side < 0 else 23.6
			bx(Vector3(-5.0 + k * 2.0, CURTAIN + 0.7, mz), Vector3(1.15, 1.3, 0.8), STONES[k % STONES.size()])
			bx(Vector3(-5.0 + k * 2.0, CURTAIN + 1.42, mz), Vector3(1.25, 0.16, 0.9), SNOW)
	for i in 23:
		bx(Vector3(-5.5 + i * 0.5, 5.05, 22), Vector3(0.1, 0.9, 0.12), IRON, METAL_F)
		bx(Vector3(-5.5 + i * 0.5, 4.5, 22), Vector3(0.14, 0.2, 0.14), IRON, METAL_F)
	bx(Vector3(0, 5.2, 22), Vector3(11.6, 0.12, 0.14), IRON, METAL_F)
	# Merlons along the gate wall on both sides of the passage.
	for x0: float in [-22.0, 6.0]:
		for k in 8:
			var x := x0 + 1.0 + k * 2.0
			if absf(x) > 6.5 and absf(x) < 13.8: continue
			for mz: float in [20.4, 23.6]:
				bx(Vector3(x, CURTAIN + 0.7, mz), Vector3(1.15, 1.3, 0.8), STONES[(k + 1) % STONES.size()])
				bx(Vector3(x, CURTAIN + 1.42, mz), Vector3(1.25, 0.16, 0.9), SNOW)
			bx(Vector3(x, CURTAIN + 0.18, 22), Vector3(2, 0.1, 2.4), SNOW)
	for side: float in [-1.0, 1.0]:
		b._frame = Transform3D(Basis(Vector3.UP, PI), Vector3(side * 6.8, 0, 19.9))
		_wall_lantern(Vector3(0, 3.6, 0.3))
		b._frame = Transform3D.IDENTITY


# --- roofs -------------------------------------------------------------------------

## A steep stepped slate roof over a hall, with snow, icicles, dormers, timber
## gables and the beams the cut-away shows.
func _roof(hall: Array) -> void:
	var x0 := wx(hall[0])
	var z0 := wz(hall[1])
	var x1 := wx(hall[2] + 1)
	var z1 := wz(hall[3] + 1)
	var along_x: bool = hall[4]
	var center := Vector3((x0 + x1) * 0.5, 0, (z0 + z1) * 0.5)
	var length := (x1 - x0) if along_x else (z1 - z0)
	var width := (z1 - z0) if along_x else (x1 - x0)
	b._frame = Transform3D(Basis(Vector3.UP, 0.0 if along_x else PI * 0.5), center)
	var over := 0.9
	var half := width * 0.5 + over
	var pitch := minf(0.66, 9.0 / half)
	var step := 0.5
	var n := ceili(half / step)
	var rise := step * pitch
	var h := maxf(0.55, rise + 0.32)
	var run := length + 1.3
	var base := EAVE + 0.3 - over * pitch
	var id := _hall_index * 1000
	for side: float in [-1.0, 1.0]:
		for i in n:
			var zc := side * (half - (i + 0.5) * step)
			var top := base + (i + 1) * rise
			var xs := -run * 0.5
			var k := 0
			while xs < run * 0.5 - 0.01:
				var r := n_of(id + i, k, int(side))
				var seg := minf(run * 0.5 - xs, 1.8 + (r % 4) * 0.55)
				var shade: Color = [SLATE, SLATE_B, SLATE_C][(i + r) % 3].darkened((r / 7 % 4) * 0.02)
				bx(Vector3(xs + seg * 0.5, top - h * 0.5, zc), Vector3(seg - 0.05, h, step + 0.03), shade)
				if i == 0 or _snowy(xs + seg * 0.5, i, n, id + int(side) * 17):
					bx(Vector3(xs + seg * 0.5, top + 0.07, zc - side * 0.03), Vector3(seg - 0.02, 0.15, step * (1.15 if i == 0 else 1.04)), SNOW if r % 4 else SNOW_SHADE)
				if i == 0:
					var icicle := 0.0
					while icicle < seg - 0.2:
						var ri := n_of(id + k, int(icicle * 10), int(side) + 5)
						if ri % 100 < 55:
							var len := 0.18 + (ri % 7) * 0.11
							bx(Vector3(xs + icicle + 0.15, top - h - len * 0.5 + 0.05, side * (half - 0.05)), Vector3(0.09, len, 0.09), ICE, STONE_F, 0)
						icicle += 0.45
				xs += seg
				k += 1
	var ridge := base + n * rise
	bx(Vector3(0, ridge - 0.05, 0), Vector3(run + 0.2, 0.34, 0.9), SLATE_B)
	bx(Vector3(0, ridge + 0.18, 0), Vector3(run + 0.3, 0.3, 1.1), SNOW)
	# Wall plates, tie beams, king posts, purlins and the ridge beam.
	for side: float in [-1.0, 1.0]:
		bx(Vector3(0, EAVE + 0.15, side * (width * 0.5 - 0.4)), Vector3(length, 0.45, 0.7), TIMBER_DARK, TIMBER_F)
		bx(Vector3(0, base + (half - width * 0.25) * pitch - 0.55, side * width * 0.25), Vector3(length, 0.32, 0.32), TIMBER_DARK, TIMBER_F)
	bx(Vector3(0, ridge - 0.75, 0), Vector3(length, 0.42, 0.42), TIMBER_DARK, TIMBER_F)
	var ties := maxi(2, int(length / 4.0))
	for t in ties:
		var x := -length * 0.5 + (t + 0.5) * length / ties
		bx(Vector3(x, EAVE - 0.15, 0), Vector3(0.38, 0.38, width), TIMBER_DARK, TIMBER_F)
		bx(Vector3(x, (EAVE + ridge) * 0.5 - 0.4, 0), Vector3(0.3, ridge - EAVE - 0.6, 0.3), TIMBER, TIMBER_F)
	# Gables: stepped timber boarding with studs and a lit window.
	for end: float in [-1.0, 1.0]:
		var gx := end * (length * 0.5 - 0.2)
		for i in n:
			var w := width - 2.0 * i * step
			if w < 0.3: break
			bx(Vector3(gx, EAVE + (i + 0.5) * rise + 0.15, 0), Vector3(0.4, rise + 0.02, w), TIMBER_DARK.darkened((i % 2) * 0.06), TIMBER_F)
		bx(Vector3(gx + end * 0.12, EAVE + 0.25, 0), Vector3(0.3, 0.4, width), TIMBER, TIMBER_F)
		var stud := -width * 0.5 + 1.5
		while stud < width * 0.5 - 1.0:
			var sh := (width * 0.5 - absf(stud)) * pitch
			bx(Vector3(gx + end * 0.14, EAVE + sh * 0.5 + 0.15, stud), Vector3(0.24, sh, 0.26), TIMBER, TIMBER_F)
			stud += 2.2
		var wy := EAVE + (width * 0.5) * pitch * 0.38
		bx(Vector3(gx + end * 0.2, wy, 0), Vector3(0.08, 1.1, 1.1), GLOW, STONE_F, 1)
		bx(Vector3(gx + end * 0.26, wy, 0), Vector3(0.08, 1.2, 0.1), IRON, METAL_F)
		bx(Vector3(gx + end * 0.26, wy, 0), Vector3(0.08, 0.1, 1.2), IRON, METAL_F)
		bx(Vector3(gx + end * 0.24, wy, 0), Vector3(0.1, 1.35, 1.35), TIMBER, TIMBER_F)
	# Dormers on both slopes.
	var dormers := int(length / 11.0)
	for j in dormers:
		var dx := -length * 0.5 + (j + 0.5) * length / dormers
		for side: float in [-1.0, 1.0]:
			_dormer(Vector3(dx, 0, 0), side, half, base, pitch)
	b._frame = Transform3D.IDENTITY

## Snow lies in drifts: a few broad patches low down, most of the roof near the ridge.
func _snowy(x: float, row: int, rows_n: int, id: int) -> bool:
	var t := float(row) / rows_n
	var v := sin(x * 0.33 + row * 0.55 + id) + sin(x * 0.12 - row * 0.27 + id * 1.7) + sin((x + row * 2.3) * 0.7 + id * 0.3) * 0.45
	return v > 1.0 - t * 1.9


func _dormer(at: Vector3, side: float, half: float, base: float, pitch: float) -> void:
	var front := (half - 0.9) * 0.5
	var floor_y := base + (half - front) * pitch
	var depth := 2.6
	var zc := side * (front - depth * 0.5)
	# Front part down to the slates, back part stepping up with the roof (no box hangs inside).
	bx(Vector3(at.x, floor_y + 0.85, side * (front - 0.45)), Vector3(2.3, 1.8, 0.9), TIMBER_DARK, TIMBER_F)
	bx(Vector3(at.x, floor_y + 1.25, side * (front - 1.6)), Vector3(2.3, 1.0, 1.5), TIMBER_DARK, TIMBER_F)
	for s: float in [-1.0, 1.0]: bx(Vector3(at.x + s * 1.05, floor_y + 0.85, side * (front - 0.1)), Vector3(0.22, 1.8, 0.24), TIMBER, TIMBER_F)
	bx(Vector3(at.x, floor_y + 0.9, side * (front + 0.02)), Vector3(1.0, 1.0, 0.08), GLOW, STONE_F, 1)
	bx(Vector3(at.x, floor_y + 0.9, side * (front + 0.07)), Vector3(0.08, 1.0, 0.06), IRON, METAL_F)
	bx(Vector3(at.x, floor_y + 0.9, side * (front + 0.07)), Vector3(1.0, 0.08, 0.06), IRON, METAL_F)
	bx(Vector3(at.x, floor_y + 0.9, side * (front + 0.04)), Vector3(1.3, 1.3, 0.08), TIMBER, TIMBER_F)
	bx(Vector3(at.x, floor_y + 0.28, side * (front + 0.15)), Vector3(1.4, 0.12, 0.3), SNOW)
	for s: float in [-1.0, 1.0]:
		for r in 3:
			bx(Vector3(at.x + s * (1.25 - r * 0.42), floor_y + 1.85 + r * 0.32, zc + side * 0.15), Vector3(0.48, 0.42, depth + 0.4), [SLATE, SLATE_B, SLATE_C][r])
			bx(Vector3(at.x + s * (1.25 - r * 0.42), floor_y + 2.1 + r * 0.32, zc + side * 0.15), Vector3(0.4, 0.1, depth + 0.3), SNOW)
	bx(Vector3(at.x, floor_y + 2.88, zc + side * 0.15), Vector3(0.6, 0.3, depth + 0.45), SNOW)


## The treasury's portcullis rises when the place wakes; its winch turns with it.
func _treasury_gate() -> void:
	var gate_at := cell_at(26, 4) + Vector3(1, 0, 0)
	b._arch(gate_at, 4.0, 0.0)
	b._gate = b._moving(gate_at + Vector3(0, 3.0, 0), "gate", 0.0)
	for i in 9: bx(Vector3(-1.8 + i * 0.45, 1.1, 0), Vector3(0.12, 2.2, 0.15), IRON, METAL_F)
	for y: float in [0.2, 1.2, 2.1]: bx(Vector3(0, y, 0), Vector3(4, 0.18, 0.22), IRON, METAL_F)
	for i in 9: bx(Vector3(-1.8 + i * 0.45, -0.05, 0), Vector3(0.16, 0.25, 0.18), IRON, METAL_F)
	b._end_moving()
	b._gear(gate_at + Vector3(2.5, 1.1, 0), 12, 0.3, true)
	b._motion.back().kind = "winch"


func _keep_front() -> void:
	# The keep hall opens on the yard under its eaves: posts, a beam, lanterns.
	bx(Vector3(0, EAVE - 0.35, -16.2), Vector3(28.4, 0.45, 0.5), TIMBER_DARK, TIMBER_F)
	for i in 8:
		var x := -14.0 + i * 4.0
		bx(Vector3(x, (FLOOR_Y + EAVE) * 0.5, -16.2), Vector3(0.5, EAVE - FLOOR_Y, 0.5), TIMBER, TIMBER_F)
		bx(Vector3(x, FLOOR_Y + 0.2, -16.2), Vector3(0.8, 0.4, 0.8), STONES[i % STONES.size()].darkened(0.1))
		bx(Vector3(x, EAVE - 0.75, -16.2), Vector3(0.9, 0.3, 0.7), TIMBER_DARK, TIMBER_F)
		if i % 2 == 1:
			b._frame = Transform3D(Basis.IDENTITY, Vector3(x, 0, -16.2))
			_wall_lantern(Vector3(0, FLOOR_Y + 2.3, 0.35))
			b._frame = Transform3D.IDENTITY

func _doors() -> void:
	var list := []
	for x: float in [-40.0, 40.0]:
		for z: float in [-22.0, -10.0, 14.0, 22.0]: list.append([Vector3(x, FLOOR_Y, z), 0.0])
	list.append([Vector3(-22, FLOOR_Y, 2), PI * 0.5])
	list.append([Vector3(22, FLOOR_Y, 2), PI * 0.5])
	for d: Array in list:
		var at: Vector3 = d[0]
		var yaw: float = d[1]
		b.add_child(RaidDoor.new(at, yaw, 4.0))
		b._reserve(at, Vector2(2.4, 2.4))
		# Lintel and a stone header filling the opening above the door.
		b._frame = Transform3D(Basis(Vector3.UP, yaw), at)
		var y0 := RaidDoor.HEIGHT + 0.44
		var y1 := EAVE - FLOOR_Y
		bx(Vector3(0, RaidDoor.HEIGHT + 0.22, 0), Vector3(4.6, 0.44, 0.6), TIMBER_DARK, TIMBER_F)
		for s: float in [-1.0, 1.0]:
			bx(Vector3(s * 2.05, RaidDoor.HEIGHT * 0.5, 0), Vector3(0.22, RaidDoor.HEIGHT, 0.5), TIMBER, TIMBER_F)
		_masonry(Vector3(0, 0, 0.25), 0.0, y0, y1, int(at.x * 3 + at.z), 4.0)
		_masonry(Vector3(0, 0, -0.25), PI, y0, y1, int(at.x * 5 - at.z), 4.0)
		bx(Vector3(0, (y0 + y1) * 0.5, 0), Vector3(3.9, y1 - y0, 0.4), MORTAR)
		b._frame = Transform3D.IDENTITY


# --- the yard ----------------------------------------------------------------------

func _courtyard() -> void:
	for spot: Vector3 in [Vector3(-8, 1, 8), Vector3(8, 1, 8), Vector3(-8, 1, -6), Vector3(8, 1, -6)]:
		if put(spot, 0.0, Vector2(2.6, 2.6), _firepit): break
	var props := [
		[Vector3(-19.6, 1, -6), PI * 0.5, Vector2(1.8, 1.2), _woodshed_lean],
		[Vector3(19.6, 1, 12), -PI * 0.5, Vector2(1.6, 1.0), _crate_stack],
		[Vector3(13, 1, 13), 0.4, Vector2(1.6, 1.4), _cart],
		[Vector3(-14, 1, 15), 0.0, Vector2(1.2, 0.8), _water_barrels],
		[Vector3(-19.6, 1, 13), PI * 0.5, Vector2(1.6, 1.0), _crate_stack],
		[Vector3(19.6, 1, -6), -PI * 0.5, Vector2(1.5, 0.5), _weapon_rack],
		[Vector3(-12, 1, -13), 0.0, Vector2(1.5, 0.5), _bench],
		[Vector3(12, 1, -13), 0.0, Vector2(1.6, 1.0), _crate_stack],
		[Vector3(-5, 1, 15), 0.0, Vector2(0.8, 0.8), _banner_pole],
		[Vector3(5, 1, -11), 0.0, Vector2(1.2, 0.8), _water_barrels],
		[Vector3(-16, 1, 8), 0.0, Vector2(1.0, 1.0), _pine_small],
		[Vector3(16, 1, -2), 0.0, Vector2(1.0, 1.0), _pine_small],
		[Vector3(-16, 1, -10), 0.0, Vector2(1.0, 1.0), _pine_small],
	]
	for p: Array in props: put(p[0], p[1], p[2], p[3])

func _firepit() -> void:
	for i in 16:
		var a := i * TAU / 16
		bx(Vector3(cos(a) * 2.3, 0.04, sin(a) * 2.3), Vector3(1.0, 0.07, 0.8), Color("7b8492").lightened((i % 3) * 0.05), STONE_F, 0, -a)
	for i in 10:
		var a := i * TAU / 10
		bx(Vector3(cos(a) * 1.15, 0.3, sin(a) * 1.15), Vector3(0.55, 0.55, 0.62), STONES[i % STONES.size()].darkened(0.05), STONE_F, 0, -a)
		bx(Vector3(cos(a) * 1.15, 0.62, sin(a) * 1.15), Vector3(0.5, 0.1, 0.56), SNOW, STONE_F, 0, -a)
	for i in 4: bx(Vector3(0, 0.35, 0), Vector3(1.5, 0.22, 0.24), TIMBER_DARK, TIMBER_F, 0, i * PI / 4)
	for i in 9:
		var p := Vector3(sin(i * 2.4) * 0.35, 0.55 + i * 0.09, cos(i * 2.4) * 0.35)
		bx(p, Vector3(0.3, 0.4 + (i % 3) * 0.2, 0.3) * (1.0 - i * 0.07), FIRE.lightened((i % 3) * 0.15), STONE_F, 1)
	lamp(Vector3(0, 1.8, 0), Color("ff9a45"), 6.0, 12.0)

func _woodshed_lean() -> void:
	# A lean-to on two posts over a stack of split logs, a block and an axe.
	for x: float in [-1.6, 1.6]: bx(Vector3(x, 1.2, 0.7), Vector3(0.22, 2.4, 0.22), TIMBER, TIMBER_F)
	for i in 4:
		bx(Vector3(0, 2.45 + i * 0.12, 0.85 - i * 0.45), Vector3(3.8, 0.16, 0.5), SLATE_B if i % 2 else SLATE)
		bx(Vector3(0, 2.57 + i * 0.12, 0.85 - i * 0.45), Vector3(3.6, 0.1, 0.42), SNOW)
	for r in 4:
		for i in 6 - r:
			var x := -1.3 + i * 0.52 + r * 0.26
			bx(Vector3(x, 0.24 + r * 0.42, -0.1), Vector3(0.44, 0.42, 1.1), Color("8a6542").darkened((i + r) % 3 * 0.06), TIMBER_F)
			bx(Vector3(x, 0.24 + r * 0.42, 0.46), Vector3(0.3, 0.3, 0.02), Color("c9a473"), TIMBER_F)
	bx(Vector3(2.4, 0.3, 0.6), Vector3(0.6, 0.6, 0.6), Color("7a5636"), TIMBER_F)
	bx(Vector3(2.4, 0.95, 0.6), Vector3(0.08, 0.7, 0.08), TIMBER_DARK, TIMBER_F)
	bx(Vector3(2.5, 1.25, 0.6), Vector3(0.25, 0.16, 0.06), STEEL, METAL_F)

func _cart() -> void:
	bx(Vector3(0, 0.95, 0), Vector3(2.6, 0.14, 1.5), TIMBER, TIMBER_F)
	for s: float in [-1.0, 1.0]:
		bx(Vector3(0, 1.25, s * 0.72), Vector3(2.6, 0.45, 0.1), TIMBER_DARK, TIMBER_F)
		for w: float in [-0.7, 0.7]:
			bx(Vector3(w, 0.55, s * 0.85), Vector3(1.0, 1.0, 0.12), TIMBER_DARK, TIMBER_F)
			bx(Vector3(w, 0.55, s * 0.93), Vector3(0.2, 0.2, 0.06), IRON, METAL_F)
	for s: float in [-1.0, 1.0]: bx(Vector3(-2.2, 0.75, s * 0.45), Vector3(1.8, 0.1, 0.1), TIMBER, TIMBER_F)
	b._frame = b._frame * Transform3D(Basis.IDENTITY, Vector3(0.3, 1.0, 0))
	_crate(Vector3(-0.5, 0, 0), 0.8)
	_crate(Vector3(0.45, 0, 0.1), 0.7)
	_sack(Vector3(0.6, 0.7, -0.2))
	bx(Vector3(-0.5, 0.86, 0), Vector3(0.8, 0.1, 0.8), SNOW)

func _water_barrels() -> void:
	for x: float in [-0.5, 0.5]:
		b._barrel(Vector3(x, 0, 0))
		bx(Vector3(x, 0.93, 0), Vector3(0.5, 0.03, 0.5), Color("5c8fb4"), STONE_F, 1)

func _banner_pole() -> void:
	bx(Vector3(0, 0.3, 0), Vector3(0.9, 0.6, 0.9), STONES[1])
	bx(Vector3(0, 2.4, 0), Vector3(0.18, 4.2, 0.18), TIMBER_DARK, TIMBER_F)
	bx(Vector3(0.6, 4.3, 0), Vector3(1.4, 0.1, 0.1), TIMBER_DARK, TIMBER_F)
	_banner(Vector3(0.75, 4.25, 0), 2.0, 1.0)

func _pine_small() -> void:
	_pine(Vector3.ZERO, 0.7)


# --- rooms -------------------------------------------------------------------------

## Props along the walls of a room: picks cycle in order wherever they fit.
func _along_walls(rect: Rect2i, picks: Array, fits: Array) -> void:
	var count := 0
	for z in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if not open(x, z): continue
			for dir: Vector2i in DIRECTIONS:
				if open(x + dir.x, z + dir.y) or not open(x - dir.x, z - dir.y): continue
				var k := count % picks.size()
				var half: Vector2 = fits[k]
				var at := cell_at(x, z) + Vector3(dir.x, 0, dir.y) * (1.0 - half.y - 0.04)
				if put(at, atan2(float(-dir.x), float(-dir.y)), half, picks[k]): count += 1
				break

func _barracks() -> void:
	# Rows of bunks down the hall, either side of the cross passage.
	for x: float in [-45.5, -34.5]:
		for z: float in [-7.6, -4.2, 7.2, 10.6]:
			put(Vector3(x, 1, z), 0.0, Vector2(1.5, 0.72), _bunk)
	for spot: Vector3 in [Vector3(-40, 1, -5), Vector3(-40, 1, 9)]:
		if put(spot, 0.0, Vector2(1.8, 1.4), _mess_table):
			_rug(spot, Vector2(5.0, 3.6))
	_along_walls(Rect2i(2, 17, 10, 12), [_bunk, _armor_stand, _bunk, _weapon_rack, _bunk, _foot_chests],
		[Vector2(1.5, 0.72), Vector2(0.45, 0.45), Vector2(1.5, 0.72), Vector2(1.3, 0.4), Vector2(1.5, 0.72), Vector2(1.0, 0.45)])

func _jail() -> void:
	# A row of barred cells against the east wall, each with hay and shackles.
	for z0: float in [-9.6, -5.0, 5.4, 9.8]:
		put(Vector3(31.8, 1, z0 + 2.0), PI * 0.5, Vector2(2.1, 1.7), _cell)
	_along_walls(Rect2i(42, 17, 10, 12), [_guard_table, _barrel_pair, _weapon_rack, _bench],
		[Vector2(1.3, 0.8), Vector2(0.9, 0.45), Vector2(1.3, 0.4), Vector2(1.4, 0.45)])
	put(Vector3(41, 1, -5), 0.0, Vector2(1.3, 0.8), _guard_table)

func _treasury() -> void:
	var spots := [
		[Vector3(-6.4, 1, -40.6), 0.0, _gold_heap], [Vector3(6.4, 1, -40.6), 0.0, _gold_heap],
		[Vector3(-6.2, 1, -37.4), PI * 0.5, _open_chest], [Vector3(6.2, 1, -37.4), -PI * 0.5, _open_chest],
		[Vector3(-3.6, 1, -41.0), 0.0, _silver_bars], [Vector3(4.0, 1, -41.0), 0.0, _closed_chests],
		[Vector3(-4.5, 1, -37.0), 0.3, _coin_scatter], [Vector3(5.0, 1, -36.8), -0.3, _coin_scatter],
	]
	for s: Array in spots: put(s[0], s[1], Vector2(1.0, 0.8), s[2])
	# A red runner from the portcullis to the hoard, a star chart on the back wall.
	for i in 6:
		var z := -32.6 - i * 1.0
		bx(Vector3(0, 1.045, z), Vector3(2.0, 0.025, 1.02), RED, WEAVE_F)
		for s: float in [-1.0, 1.0]: bx(Vector3(s * 0.85, 1.06, z), Vector3(0.12, 0.02, 1.02), GOLD, WEAVE_F)
	b._frame = Transform3D(Basis.IDENTITY, Vector3(1.0, 0, -41.9))
	_star_chart()
	b._frame = Transform3D.IDENTITY
	for x: float in [-4.0, 5.0]: _chandelier(Vector3(x, 5.2, -38.5))

func _keep_hall() -> void:
	for spot: Array in [[Vector3(7, 1, -23), PI * 0.5], [Vector3(-7, 1, -23), PI * 0.5], [Vector3(6, 1, -20), 0.0]]:
		if put(spot[0], spot[1], Vector2(1.9, 1.3), _war_table):
			_rug(spot[0], Vector2(4.4, 6.0) if spot[1] != 0.0 else Vector2(6.0, 4.4))
			break
	for x: float in [-3.6, 3.6]: put(Vector3(x, 1, -30.9), 0.0, Vector2(0.45, 0.45), _armor_stand)
	_along_walls(Rect2i(20, 6, 14, 8), [_weapon_rack, _armor_stand, _barrel_pair, _armor_stand],
		[Vector2(1.3, 0.4), Vector2(0.45, 0.45), Vector2(0.9, 0.45), Vector2(0.45, 0.45)])
	for x: float in [-8.0, 8.0]: _chandelier(Vector3(x, 5.0, -24.0))

func _armory() -> void:
	put(Vector3(-40, 1, -38.8), 0.0, Vector2(1.8, 1.1), _forge)
	put(Vector3(-40, 1, -34.5), 0.0, Vector2(0.7, 0.5), _anvil)
	put(Vector3(-36.5, 1, -34.5), 0.0, Vector2(0.7, 0.5), _grindstone)
	_along_walls(Rect2i(2, 2, 18, 9), [_weapon_rack, _armor_stand, _barrel_pair, _weapon_rack, _crate_stack],
		[Vector2(1.3, 0.4), Vector2(0.45, 0.45), Vector2(0.9, 0.45), Vector2(1.3, 0.4), Vector2(1.6, 1.0)])

func _stores() -> void:
	_along_walls(Rect2i(34, 2, 18, 9), [_crate_stack, _sacks, _barrel_pair, _shelf_jars, _crate_stack, _sacks],
		[Vector2(1.6, 1.0), Vector2(1.0, 0.6), Vector2(0.9, 0.45), Vector2(1.5, 0.45), Vector2(1.6, 1.0), Vector2(1.0, 0.6)])
	put(Vector3(41, 1, -32), 0.3, Vector2(1.6, 1.0), _crate_stack)

func _woodshed() -> void:
	_along_walls(Rect2i(2, 33, 9, 9), [_log_stack, _hay, _crate_stack, _log_stack, _hay],
		[Vector2(1.5, 0.7), Vector2(1.0, 0.7), Vector2(1.6, 1.0), Vector2(1.5, 0.7), Vector2(1.0, 0.7)])
	put(Vector3(-41, 1, 30), 0.5, Vector2(1.6, 1.4), _cart)

func _mess() -> void:
	put(Vector3(48.9, 1, 30), -PI * 0.5, Vector2(1.6, 1.0), _hearth)
	for spot: Vector3 in [Vector3(39, 1, 26), Vector3(39, 1, 36)]:
		put(spot, 0.0, Vector2(1.9, 1.4), _mess_table)
	_along_walls(Rect2i(43, 33, 9, 9), [_sacks, _barrel_pair, _shelf_jars, _crate_stack],
		[Vector2(1.0, 0.6), Vector2(0.9, 0.45), Vector2(1.5, 0.45), Vector2(1.6, 1.0)])

func _entry_hall() -> void:
	_along_walls(Rect2i(11, 36, 32, 6), [_bench, _weapon_rack, _barrel_pair, _armor_stand],
		[Vector2(1.4, 0.45), Vector2(1.3, 0.4), Vector2(0.9, 0.45), Vector2(0.45, 0.45)])


# --- props -------------------------------------------------------------------------

func _wall_lantern(at: Vector3) -> void:
	bx(at + Vector3(0, 0.3, -0.16), Vector3(0.08, 0.08, 0.36), IRON, METAL_F)
	bx(at, Vector3(0.34, 0.46, 0.34), IRON, METAL_F)
	bx(at, Vector3(0.26, 0.34, 0.36), GLOW, STONE_F, 1)
	bx(at, Vector3(0.36, 0.34, 0.26), GLOW, STONE_F, 1)
	bx(at + Vector3(0, 0.28, 0), Vector3(0.4, 0.1, 0.4), IRON, METAL_F)
	bx(at + Vector3(0, 0.36, 0), Vector3(0.18, 0.08, 0.18), IRON, METAL_F)
	lamp(at + Vector3(0, 0, 0.5), LAMP, 3.0, 8.0)

## A red banner with gold trim and a pointed foot, hanging from its rod at the top.
func _banner(at: Vector3, length: float, width := 1.1) -> void:
	bx(at + Vector3(0, 0.05, 0), Vector3(width + 0.3, 0.09, 0.09), GOLD_DEEP, METAL_F)
	bx(at + Vector3(0, -length * 0.5, 0), Vector3(width, length, 0.06), RED, WEAVE_F)
	for s: float in [-1.0, 1.0]: bx(at + Vector3(s * (width * 0.5 - 0.06), -length * 0.5, 0.02), Vector3(0.08, length, 0.04), GOLD, WEAVE_F)
	for i in 3:
		var w := width * (0.7 - i * 0.25)
		bx(at + Vector3(0, -length - 0.1 - i * 0.12, 0), Vector3(w, 0.13, 0.06), RED, WEAVE_F)
	bx(at + Vector3(0, -length * 0.4, 0.04), Vector3(width * 0.38, width * 0.38, 0.03), GOLD, WEAVE_F, 0, 0.0)
	bx(at + Vector3(0, -length * 0.4, 0.05), Vector3(width * 0.2, width * 0.2, 0.03), RED_DARK, WEAVE_F)

func _shield(at: Vector3) -> void:
	bx(at, Vector3(0.8, 0.9, 0.08), RED, STONE_F)
	bx(at + Vector3(0, -0.5, 0), Vector3(0.5, 0.14, 0.08), RED, STONE_F)
	bx(at + Vector3(0, 0, 0.04), Vector3(0.12, 0.9, 0.04), GOLD, METAL_F)
	bx(at + Vector3(0, 0.1, 0.04), Vector3(0.8, 0.12, 0.04), GOLD, METAL_F)
	bx(at + Vector3(0, 0.1, 0.07), Vector3(0.2, 0.2, 0.05), STEEL, METAL_F)

func _slit(at: Vector3) -> void:
	bx(at, Vector3(0.26, 1.1, 0.1), Color("ffb860"), STONE_F, 1)
	bx(at + Vector3(0, 0.62, 0.04), Vector3(0.5, 0.14, 0.12), STONES[2])
	bx(at + Vector3(0, -0.62, 0.06), Vector3(0.5, 0.12, 0.18), SNOW)

func _shackles(at: Vector3) -> void:
	for s: float in [-0.35, 0.35]:
		bx(at + Vector3(s, 0.2, 0.02), Vector3(0.12, 0.12, 0.08), IRON, METAL_F)
		for i in 4: bx(at + Vector3(s, 0.05 - i * 0.16, 0.05), Vector3(0.06, 0.12, 0.06), IRON, METAL_F)
		bx(at + Vector3(s, -0.62, 0.05), Vector3(0.22, 0.2, 0.08), IRON, METAL_F)

func _fire_basket() -> void:
	for i in 8:
		var a := i * TAU / 8
		bx(Vector3(cos(a) * 0.62, 0.85, sin(a) * 0.62), Vector3(0.12, 0.5, 0.48), IRON, METAL_F, 0, -a)
	for i in 3:
		var a := i * TAU / 3
		bx(Vector3(cos(a) * 0.4, 0.3, sin(a) * 0.4), Vector3(0.1, 0.6, 0.1), IRON, METAL_F)
	bx(Vector3(0, 0.62, 0), Vector3(1.0, 0.1, 1.0), IRON, METAL_F)
	for i in 9:
		var p := Vector3(sin(i * 2.4) * 0.3, 0.85 + i * 0.1, cos(i * 2.4) * 0.3)
		bx(p, Vector3(0.32, 0.45 + (i % 3) * 0.2, 0.32) * (1.0 - i * 0.07), FIRE.lightened((i % 3) * 0.15), STONE_F, 1)
	lamp(Vector3(0, 1.6, 0), Color("ff9440"), 7.0, 14.0)

func _bunk() -> void:
	b._bed(Vector3.ZERO, true)
	bx(Vector3(1.6, 1.3, 0.55), Vector3(0.1, 2.6, 0.12), TIMBER, TIMBER_F)
	for i in 6: bx(Vector3(1.62, 0.3 + i * 0.4, 0.62), Vector3(0.14, 0.06, 0.06), TIMBER_DARK, TIMBER_F)

func _foot_chests() -> void:
	for x: float in [-0.5, 0.5]: _chest(Vector3(x, 0, 0), 0.8, false)

func _armor_stand() -> void:
	bx(Vector3(0, 0.06, 0), Vector3(0.75, 0.12, 0.6), TIMBER_DARK, TIMBER_F)
	for s: float in [-0.13, 0.13]:
		bx(Vector3(s, 0.55, 0), Vector3(0.17, 0.85, 0.2), STEEL, METAL_F)
		bx(Vector3(s, 0.16, 0.05), Vector3(0.2, 0.12, 0.3), STEEL.darkened(0.2), METAL_F)
	bx(Vector3(0, 1.05, 0), Vector3(0.5, 0.25, 0.3), STEEL.darkened(0.15), METAL_F)
	bx(Vector3(0, 1.42, 0), Vector3(0.56, 0.55, 0.34), STEEL, METAL_F)
	bx(Vector3(0, 1.42, 0.17), Vector3(0.12, 0.5, 0.04), STEEL.lightened(0.2), METAL_F)
	for s: float in [-1.0, 1.0]:
		bx(Vector3(s * 0.38, 1.6, 0), Vector3(0.26, 0.2, 0.36), STEEL.lightened(0.1), METAL_F)
		bx(Vector3(s * 0.36, 1.2, 0), Vector3(0.14, 0.55, 0.16), STEEL.darkened(0.1), METAL_F)
	bx(Vector3(0, 1.96, 0), Vector3(0.34, 0.4, 0.36), STEEL, METAL_F)
	bx(Vector3(0, 1.98, 0.18), Vector3(0.24, 0.05, 0.02), IRON, METAL_F)
	bx(Vector3(0, 2.22, 0), Vector3(0.06, 0.14, 0.3), RED, WEAVE_F)
	bx(Vector3(0.36, 1.05, 0.22), Vector3(0.5, 0.62, 0.07), RED, STONE_F)
	bx(Vector3(0.36, 1.05, 0.26), Vector3(0.1, 0.6, 0.03), GOLD, METAL_F)

func _weapon_rack() -> void:
	for s: float in [-1.15, 1.15]: bx(Vector3(s, 0.9, -0.1), Vector3(0.14, 1.8, 0.14), TIMBER, TIMBER_F)
	bx(Vector3(0, 1.55, -0.1), Vector3(2.4, 0.12, 0.16), TIMBER_DARK, TIMBER_F)
	bx(Vector3(0, 0.3, 0.05), Vector3(2.4, 0.12, 0.3), TIMBER_DARK, TIMBER_F)
	for i in 5:
		var x := -0.9 + i * 0.45
		if i == 2:
			bx(Vector3(x, 1.0, 0.0), Vector3(0.07, 1.6, 0.07), TIMBER_DARK, TIMBER_F)
			bx(Vector3(x + 0.12, 1.65, 0.0), Vector3(0.28, 0.3, 0.05), STEEL, METAL_F)
			bx(Vector3(x - 0.12, 1.65, 0.0), Vector3(0.28, 0.3, 0.05), STEEL, METAL_F)
		else:
			bx(Vector3(x, 1.15, 0.0), Vector3(0.06, 2.0, 0.06), TIMBER_DARK, TIMBER_F)
			bx(Vector3(x, 2.25, 0.0), Vector3(0.1, 0.26, 0.05), STEEL, METAL_F)

func _bench() -> void:
	bx(Vector3(0, 0.45, 0), Vector3(2.4, 0.12, 0.5), TIMBER, TIMBER_F)
	for s: float in [-1.0, 1.0]: bx(Vector3(s, 0.2, 0), Vector3(0.14, 0.4, 0.42), TIMBER_DARK, TIMBER_F)

func _mess_table() -> void:
	b._table(Vector3.ZERO, 3.2)
	for s: float in [-1.0, 1.0]:
		bx(Vector3(0, 0.45, s * 1.05), Vector3(3.0, 0.1, 0.42), TIMBER, TIMBER_F)
		for x: float in [-1.2, 1.2]: bx(Vector3(x, 0.2, s * 1.05), Vector3(0.12, 0.4, 0.36), TIMBER_DARK, TIMBER_F)
	for i in 5:
		var p := Vector3(-1.1 + i * 0.55, 1.15, 0.25 * (1 if i % 2 else -1))
		bx(p, Vector3(0.16, 0.22, 0.16), Color("8b8e96"), METAL_F)
		bx(p + Vector3(0.1, 0, 0), Vector3(0.05, 0.12, 0.05), Color("8b8e96"), METAL_F)
	bx(Vector3(0.15, 1.2, 0), Vector3(0.24, 0.34, 0.24), Color("a0673b"), STONE_F)
	b._candle(Vector3(-0.3, 1.05, 0.05))

func _war_table() -> void:
	b._table(Vector3.ZERO, 3.6)
	bx(Vector3(0, 1.06, 0), Vector3(2.6, 0.02, 0.9), Color("d9c59a"), WEAVE_F)
	for i in 6:
		bx(Vector3(-1.0 + i * 0.4, 1.08, sin(i * 1.7) * 0.3), Vector3(0.08, 0.02, 0.08), RED if i % 2 else Color("3d4c7a"), STONE_F)
	for i in 4:
		bx(Vector3(-0.7 + i * 0.45, 1.075, -0.15 + (i % 2) * 0.25), Vector3(0.36, 0.008, 0.03), Color("6b4a2e"), STONE_F, 0, i * 0.7)
	for s: float in [-1.0, 1.0]:
		for x: float in [-1.0, 0.0, 1.0]:
			bx(Vector3(x, 0.45, s * 1.0), Vector3(0.5, 0.1, 0.5), TIMBER, TIMBER_F)
			bx(Vector3(x, 0.2, s * 1.0), Vector3(0.36, 0.4, 0.36), TIMBER_DARK, TIMBER_F)
	b._candle(Vector3(1.3, 1.05, 0.3))
	b._candle(Vector3(-1.3, 1.05, -0.3))

func _guard_table() -> void:
	b._table(Vector3.ZERO, 2.0)
	bx(Vector3(-0.4, 1.15, 0), Vector3(0.16, 0.22, 0.16), Color("8b8e96"), METAL_F)
	bx(Vector3(0.3, 1.08, 0.1), Vector3(0.3, 0.04, 0.22), Color("cdbb8f"), WEAVE_F)
	bx(Vector3(0.1, 1.25, -0.2), Vector3(0.3, 0.4, 0.3), IRON, METAL_F)
	bx(Vector3(0.1, 1.25, -0.2), Vector3(0.22, 0.3, 0.32), GLOW, STONE_F, 1)
	lamp(Vector3(0.1, 1.6, 0.3), LAMP, 2.5, 6.0)
	bx(Vector3(0, 0.45, 0.8), Vector3(0.5, 0.1, 0.5), TIMBER, TIMBER_F)
	bx(Vector3(0, 0.2, 0.8), Vector3(0.36, 0.4, 0.36), TIMBER_DARK, TIMBER_F)

func _barrel_pair() -> void:
	b._barrel(Vector3(-0.45, 0, 0))
	b._barrel(Vector3(0.45, 0, 0.05))

func _crate(at: Vector3, size: float) -> void:
	bx(at + Vector3(0, size * 0.5, 0), Vector3.ONE * size, Color("94683f"), TIMBER_F)
	for s: float in [-1.0, 1.0]:
		bx(at + Vector3(s * size * 0.38, size * 0.5, 0), Vector3(0.08, size + 0.02, size + 0.02), Color("5e3f25"), TIMBER_F)
	bx(at + Vector3(0, size * 0.5, 0), Vector3(size + 0.02, 0.08, size + 0.03), IRON, METAL_F)

func _crate_stack() -> void:
	_crate(Vector3(-0.5, 0, 0), 0.9)
	_crate(Vector3(0.45, 0, 0.05), 0.85)
	_crate(Vector3(-0.1, 0.88, 0), 0.8)
	_sack(Vector3(0.9, 0, 0.45))

func _sack(at: Vector3) -> void:
	bx(at + Vector3(0, 0.28, 0), Vector3(0.55, 0.55, 0.45), Color("c9ad7c"), WEAVE_F)
	bx(at + Vector3(0, 0.6, 0), Vector3(0.3, 0.12, 0.25), Color("b89b6a"), WEAVE_F)
	bx(at + Vector3(0, 0.68, 0), Vector3(0.18, 0.06, 0.16), Color("7a5a35"), WEAVE_F)

func _sacks() -> void:
	for i in 4: _sack(Vector3(-0.6 + (i % 2) * 0.6, (i / 2) * 0.5, (i / 2) * 0.1 - 0.1))
	bx(Vector3(0.75, 0.25, 0.2), Vector3(0.5, 0.5, 0.5), Color("94683f"), TIMBER_F)
	for i in 5: bx(Vector3(0.65 + (i % 3) * 0.1, 0.55, 0.1 + (i / 3) * 0.15), Vector3(0.12, 0.12, 0.12), Color("c33b2c"), STONE_F)

func _shelf_jars() -> void:
	for s: float in [-1.4, 1.4]: bx(Vector3(s, 1.1, 0), Vector3(0.12, 2.2, 0.6), TIMBER_DARK, TIMBER_F)
	for level in 4:
		bx(Vector3(0, 0.3 + level * 0.6, 0), Vector3(2.9, 0.08, 0.6), TIMBER, TIMBER_F)
		for i in 7:
			var h := 0.22 + (i + level) % 3 * 0.06
			var colors := [Color("8e6a45"), Color("b9a07a"), Color("6c7f8f"), Color("9a4d36")]
			bx(Vector3(-1.15 + i * 0.38, 0.34 + level * 0.6 + h * 0.5, 0.02), Vector3(0.22, h, 0.22), colors[(i + level) % 4], STONE_F)

func _log_stack() -> void:
	for r in 3:
		for i in 5 - r:
			var x := -1.0 + i * 0.5 + r * 0.25
			bx(Vector3(x, 0.24 + r * 0.42, 0), Vector3(0.44, 0.42, 1.2), Color("8a6542").darkened((i + r) % 3 * 0.06), TIMBER_F)
			bx(Vector3(x, 0.24 + r * 0.42, 0.61), Vector3(0.3, 0.3, 0.02), Color("c9a473"), TIMBER_F)

func _hay() -> void:
	for i in 3:
		var p := Vector3(-0.45 + (i % 2) * 0.9, (i / 2) * 0.7 + 0.35, 0)
		if i == 2: p.x = 0
		bx(p, Vector3(0.9, 0.68, 1.2), Color("d4b45a").darkened(i * 0.05), WEAVE_F)
		bx(p, Vector3(0.92, 0.08, 1.22), Color("8a6a2a"), WEAVE_F)

func _chest(at: Vector3, size: float, gold: bool) -> void:
	bx(at + Vector3(0, size * 0.3, 0), Vector3(size, size * 0.6, size * 0.6), Color("7a4d2a"), TIMBER_F)
	bx(at + Vector3(0, size * 0.66, 0), Vector3(size + 0.02, size * 0.14, size * 0.62), Color("6a4022"), TIMBER_F)
	for s: float in [-1.0, 1.0]:
		bx(at + Vector3(s * size * 0.4, size * 0.36, 0), Vector3(0.07, size * 0.74, size * 0.64), GOLD_DEEP, METAL_F)
	bx(at + Vector3(0, size * 0.48, size * 0.31), Vector3(0.14, 0.18, 0.04), GOLD, METAL_F)
	if gold:
		for i in 9:
			bx(at + Vector3(sin(i * 2.1) * size * 0.32, size * 0.66 + (i % 3) * 0.06, cos(i * 2.1) * size * 0.16), Vector3(0.18, 0.12, 0.18), GOLD, STONE_F, 1 if i % 4 == 0 else 0, i)

func _closed_chests() -> void:
	_chest(Vector3(-0.5, 0, 0), 1.0, false)
	_chest(Vector3(0.6, 0, 0.1), 0.9, false)
	_chest(Vector3(-0.2, 0.8, 0), 0.8, false)

func _open_chest() -> void:
	bx(Vector3(0, 0.33, 0), Vector3(1.3, 0.66, 0.8), Color("7a4d2a"), TIMBER_F)
	bx(Vector3(0, 0.95, -0.42), Vector3(1.32, 0.66, 0.14), Color("6a4022"), TIMBER_F)
	for s: float in [-1.0, 1.0]:
		bx(Vector3(s * 0.52, 0.34, 0), Vector3(0.1, 0.7, 0.84), GOLD_DEEP, METAL_F)
		bx(Vector3(s * 0.52, 0.95, -0.42), Vector3(0.1, 0.68, 0.18), GOLD_DEEP, METAL_F)
	for i in 22:
		var p := Vector3(sin(i * 2.4) * (0.15 + (i % 4) * 0.12), 0.68 + (i % 5) * 0.05, cos(i * 2.4) * 0.22)
		bx(p, Vector3(0.18, 0.1, 0.18), GOLD if i % 7 else Color("49d6c0"), STONE_F, 1 if i % 5 == 0 else 0, i)
	_gold_spill(Vector3(0, 0, 0.75), 0.6)

func _gold_heap() -> void:
	# A stepped mound of coins with cups and a few gems on top.
	for layer in 5:
		var r := 1.0 - layer * 0.19
		var count := 10 - layer
		for i in count:
			var a := i * TAU / count + layer
			var p := Vector3(cos(a) * r * 0.75, 0.08 + layer * 0.17, sin(a) * r * 0.5)
			bx(p, Vector3(0.5, 0.2, 0.42) * (1.0 - layer * 0.1), GOLD.darkened((i + layer) % 3 * 0.06), STONE_F, 1 if (i + layer) % 6 == 0 else 0, a)
		bx(Vector3(0, 0.08 + layer * 0.17, 0), Vector3(r * 1.4, 0.2, r * 0.9), GOLD_DEEP)
	bx(Vector3(0.1, 1.0, 0), Vector3(0.18, 0.26, 0.18), GOLD, METAL_F)
	bx(Vector3(-0.25, 0.85, 0.1), Vector3(0.16, 0.16, 0.16), Color("e0445a"), STONE_F, 1, 0.6)
	bx(Vector3(0.3, 0.8, -0.1), Vector3(0.14, 0.14, 0.14), Color("4fd3ff"), STONE_F, 1, 0.3)
	_gold_spill(Vector3(0, 0, 0.6), 0.9)
	lamp(Vector3(0, 1.4, 0.6), Color("ffbf45"), 3.5, 6.0)

func _gold_spill(at: Vector3, spread: float) -> void:
	for i in 14:
		var p := at + Vector3(sin(i * 2.7) * spread, 0.03, cos(i * 1.9) * spread * 0.5)
		bx(p, Vector3(0.12, 0.04, 0.12), GOLD, STONE_F, 0, i)

func _coin_scatter() -> void:
	_gold_spill(Vector3.ZERO, 0.8)
	bx(Vector3(0, 0.15, 0), Vector3(0.4, 0.3, 0.4), GOLD_DEEP, METAL_F)
	bx(Vector3(0, 0.33, 0), Vector3(0.3, 0.06, 0.3), GOLD, METAL_F)

func _silver_bars() -> void:
	for layer in 4:
		for i in 4 - layer:
			var x := -0.55 + i * 0.37 + layer * 0.18
			bx(Vector3(x, 0.08 + layer * 0.15, 0), Vector3(0.34, 0.14, 0.7), SILVER.darkened((i + layer) % 2 * 0.08), METAL_F)
	for layer in 3:
		for i in 3 - layer:
			bx(Vector3(0.95 + i * 0.3 + layer * 0.15, 0.08 + layer * 0.15, 0.1), Vector3(0.28, 0.14, 0.55), GOLD.darkened(i % 2 * 0.08), METAL_F)

func _star_chart() -> void:
	bx(Vector3(0, 4.0, 0.1), Vector3(4.6, 2.8, 0.06), Color("1f2a4e"), WEAVE_F)
	bx(Vector3(0, 5.45, 0.12), Vector3(4.9, 0.12, 0.12), GOLD_DEEP, METAL_F)
	for i in 4:
		var r := 0.4 + i * 0.3
		for k in 12:
			var a := k * TAU / 12
			bx(Vector3(cos(a) * r, 4.0 + sin(a) * r, 0.14), Vector3(0.06, 0.06, 0.02), GOLD, STONE_F, 1 if i == 0 else 0)
	for k in 8:
		var a := k * TAU / 8
		bx(Vector3(cos(a) * 0.35, 4.0 + sin(a) * 0.35, 0.15), Vector3(0.6, 0.06, 0.02), GOLD, STONE_F, 1, 0.0)
	for i in 18:
		bx(Vector3(sin(i * 3.7) * 2.0, 4.0 + cos(i * 2.3) * 1.2, 0.14), Vector3(0.07, 0.07, 0.02), Color("fff0b8"), STONE_F, 1)

func _chandelier(at: Vector3) -> void:
	b._light(at + Vector3.DOWN * 0.6, Color("ffbf69"), 5.0, 10.0)
	bx(at + Vector3(0, 1.0, 0), Vector3(0.08, 2.0, 0.08), IRON, METAL_F, 3)
	for i in 8:
		var a := i * TAU / 8
		var p := at + Vector3(cos(a), 0, sin(a)) * 0.9
		bx(p, Vector3(0.14, 0.14, 0.75), IRON, METAL_F, 3, -a)
		bx(p + Vector3(0, 0.2, 0), Vector3(0.1, 0.26, 0.1), Color("e9dfc5"), STONE_F, 3)
		bx(p + Vector3(0, 0.4, 0), Vector3(0.12, 0.16, 0.12), GLOW, STONE_F, 4)

func _forge() -> void:
	bx(Vector3(0, 0.55, -0.1), Vector3(3.2, 1.1, 1.8), STONES[3].darkened(0.1))
	bx(Vector3(0, 1.12, 0), Vector3(2.4, 0.06, 1.2), Color("ff7a1e"), STONE_F, 1)
	for i in 8: bx(Vector3(-1.0 + i * 0.28, 1.18, sin(i * 2.0) * 0.4), Vector3(0.24, 0.12, 0.24), Color("2b2422"), STONE_F)
	for i in 5:
		var w := 3.4 - i * 0.5
		bx(Vector3(0, 2.6 + i * 0.35, -0.4 - i * 0.05), Vector3(w, 0.36, 1.5 - i * 0.18), STONES[i % STONES.size()].darkened(0.12))
	bx(Vector3(0, 4.6, -0.6), Vector3(0.9, 2.4, 0.9), STONES[1].darkened(0.1))
	for s: float in [-1.0, 1.0]: bx(Vector3(s * 1.5, 1.85, -0.3), Vector3(0.3, 1.5, 0.3), STONES[2])
	bx(Vector3(1.9, 0.35, 0.4), Vector3(0.7, 0.7, 0.7), TIMBER, TIMBER_F)
	lamp(Vector3(0, 1.8, 0.8), Color("ff7d30"), 5.0, 9.0)

func _anvil() -> void:
	bx(Vector3(0, 0.3, 0), Vector3(0.6, 0.6, 0.6), Color("6a4a30"), TIMBER_F)
	bx(Vector3(0, 0.75, 0), Vector3(0.36, 0.3, 0.3), IRON, METAL_F)
	bx(Vector3(0.05, 0.98, 0), Vector3(0.95, 0.18, 0.36), IRON, METAL_F)
	bx(Vector3(0.6, 0.98, 0), Vector3(0.3, 0.12, 0.2), IRON, METAL_F)
	bx(Vector3(-0.2, 1.12, 0.05), Vector3(0.4, 0.08, 0.08), TIMBER_DARK, TIMBER_F)
	bx(Vector3(0.0, 1.12, 0.05), Vector3(0.12, 0.14, 0.14), IRON, METAL_F)

func _grindstone() -> void:
	for s: float in [-0.3, 0.3]: bx(Vector3(s, 0.45, 0), Vector3(0.12, 0.9, 0.5), TIMBER, TIMBER_F)
	for i in 3: bx(Vector3(0, 0.75, 0), Vector3(0.16, 0.8 - i * 0.0, 0.33), Color("9c958a"), STONE_F, 0, i * PI / 6)
	bx(Vector3(0, 0.75, 0), Vector3(0.8, 0.06, 0.06), IRON, METAL_F)

func _hearth() -> void:
	bx(Vector3(0, 0.25, -0.1), Vector3(3.0, 0.5, 1.6), STONES[3])
	for s: float in [-1.0, 1.0]: bx(Vector3(s * 1.3, 1.5, -0.3), Vector3(0.5, 2.5, 1.0), STONES[1])
	bx(Vector3(0, 2.9, -0.35), Vector3(3.2, 0.5, 1.2), STONES[2].darkened(0.08))
	for i in 7:
		bx(Vector3(sin(i * 2.4) * 0.35, 0.6 + i * 0.07, cos(i * 2.4) * 0.25 - 0.2), Vector3(0.3, 0.35, 0.3) * (1.0 - i * 0.08), FIRE, STONE_F, 1)
	bx(Vector3(0, 1.35, -0.2), Vector3(0.9, 0.7, 0.9), IRON, METAL_F)
	bx(Vector3(0, 1.72, -0.2), Vector3(0.7, 0.06, 0.7), Color("8a9a56"), STONE_F, 1)
	bx(Vector3(0, 2.2, -0.2), Vector3(0.06, 0.9, 0.06), IRON, METAL_F)
	lamp(Vector3(0, 1.4, 0.8), Color("ff8a3a"), 5.0, 9.0)

## A barred cell: bars across the front with a door, hay, a bucket and shackles.
func _cell() -> void:
	var half_w := 2.0
	for i in 21:
		var x := -half_w + i * 0.2
		if i % 2 == 0: bx(Vector3(x, 1.5, 1.6), Vector3(0.07, 3.0, 0.07), IRON, METAL_F)
	for y: float in [0.1, 1.6, 3.0]: bx(Vector3(0, y, 1.6), Vector3(half_w * 2, 0.12, 0.12), IRON, METAL_F)
	for s: float in [-1.0, 1.0]:
		for i in 9:
			bx(Vector3(s * half_w, 1.5, 1.6 - i * 0.4), Vector3(0.07, 3.0, 0.07), IRON, METAL_F)
		bx(Vector3(s * half_w, 3.0, 0), Vector3(0.12, 0.12, 3.3), IRON, METAL_F)
	bx(Vector3(0.8, 1.2, 1.62), Vector3(0.16, 0.26, 0.14), Color("5a5d66"), METAL_F)
	for i in 3:
		bx(Vector3(-0.9 + i * 0.35, 0.18 + (i % 2) * 0.1, -0.7), Vector3(1.2, 0.3, 1.2), Color("c7a85a").darkened(i * 0.06), WEAVE_F, 0, i * 0.4)
	bx(Vector3(1.2, 0.22, -0.4), Vector3(0.4, 0.44, 0.4), Color("6a4a30"), TIMBER_F)
	b._frame = b._frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, -1.6))
	_shackles(Vector3(0, 2.2, 0.05))
	b._frame = b._frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, 1.6))

func _rug(at: Vector3, size: Vector2) -> void:
	bx(at + Vector3(0, 0.05, 0), Vector3(size.x, 0.025, size.y), RED, WEAVE_F)
	for s: float in [-1.0, 1.0]:
		bx(at + Vector3(0, 0.066, s * (size.y * 0.5 - 0.25)), Vector3(size.x - 0.3, 0.012, 0.1), GOLD, WEAVE_F)
		bx(at + Vector3(s * (size.x * 0.5 - 0.25), 0.066, 0), Vector3(0.1, 0.012, size.y - 0.3), GOLD, WEAVE_F)

func _pine(at: Vector3, s: float) -> void:
	bx(at + Vector3(0, 0.8 * s, 0), Vector3(0.4, 1.6, 0.4) * s, Color("5a3e2a"), TIMBER_F)
	for i in 5:
		var w := (3.2 - i * 0.55) * s
		var y := (1.4 + i * 1.0) * s
		bx(at + Vector3(0, y, 0), Vector3(w, 1.0 * s, w), PINE.darkened((i % 2) * 0.08), STONE_F, 0, (i % 2) * PI * 0.25)
		bx(at + Vector3(0, y + 0.52 * s, 0), Vector3(w * 0.8, 0.18 * s, w * 0.8), SNOW, STONE_F, 0, (i % 2) * PI * 0.25)
	bx(at + Vector3(0, 6.6 * s, 0), Vector3(0.5, 0.6, 0.5) * s, SNOW)


# --- outside ---------------------------------------------------------------------

## Snowfields and pines beyond the curtain, as seen from above.
func _outside() -> void:
	for side in 4:
		var horizontal := side < 2
		var sgn := -1.0 if side % 2 == 0 else 1.0
		var at := Vector3(0, 0.45, sgn * 78.0) if horizontal else Vector3(sgn * 92.0, 0.45, 0)
		var size := Vector3(260, 0.9, 64) if horizontal else Vector3(76, 0.9, 92)
		bx(at, size, SNOW_SHADE)
	for i in 60:
		var a := i * 2.399
		var r := 66.0 + (i * 37 % 40)
		var p := Vector3(cos(a) * r * 1.15, 0.9, sin(a) * r)
		if absf(p.x) < 60 and absf(p.z) < 50: continue
		_pine(p, 0.9 + (i % 5) * 0.15)
		if i % 3 == 0: bx(p + Vector3(2.5, 0.3, 1.5), Vector3(1.6, 0.8, 1.2), Color("7d8592"), STONE_F, 0, a)

class_name FineDungeonGenerator
extends VoxelGeneratorScript
## Dungeon terrain in the Surface's 0.25 m voxels and blocks (SurfaceBlocks;
## the terrain node is scaled by 1 / FINE, so this works in voxels).
##
## The rooms stay DungeonLayout's 1 m grid, so walking, spawning and the map
## don't change. Walls follow a smoothed outline of that grid with a little
## noise: caves get rounded corners, uneven faces and rock that climbs away from
## the room in ledges; built halls (`round = false`) keep straight walls.
##
## The look comes from the theme's `fine` entry (Dungeons.THEMES):
##   floor   [main, second, third] blocks, picked by noise
##   wall    [main, second] blocks; top: the block on wall tops; foot: optional
##           block at the foot of walls (moss, snowdrifts)
##   pool    optional block for flat pools in rooms; rug: optional carpet down
##           the middle of halls; crack: block for the layout's lava cracks
##   round   rounded cave walls (true) or built ones; jitter: how much noise
##           moves the walls (m); slope: how low a cave wall's face starts
##           (share of its height); top_jitter: wall-top variation in voxels

const FINE := 4
const FLOOR := 4  # floor voxels: the floor's top is at 1 m, like the old dungeons
const DEPTH := 8  # voxels of floor below 0

var layout: DungeonLayout
var spec: Dictionary
var _open := PackedFloat32Array()
var _min := Vector2i.ZERO
var _size := Vector2i.ZERO
var _wall_top := 24
var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _pools := FastNoiseLite.new()


func _init(p_layout: DungeonLayout, theme: Dictionary) -> void:
	layout = p_layout
	spec = theme.get("fine", {})
	_wall_top = layout.wall_height * FINE
	_noise.seed = layout.seed_value + 11
	_noise.frequency = 0.045
	_noise.fractal_octaves = 3
	_detail.seed = layout.seed_value + 23
	_detail.frequency = 0.21
	_pools.seed = layout.seed_value + 37
	_pools.frequency = 0.035
	# How open each meter is, averaged with its neighbours: the walls are
	# traced where it crosses one half.
	var e := layout.extent + 3
	_min = Vector2i(-e, -e)
	_size = Vector2i(e * 2 + 1, e * 2 + 1)
	var raw := PackedFloat32Array()
	raw.resize(_size.x * _size.y)
	for cell: Vector2i in layout.floor_cells:
		var i := cell - _min
		if i.x >= 0 and i.y >= 0 and i.x < _size.x and i.y < _size.y:
			raw[i.y * _size.x + i.x] = 1.0
	if not bool(spec.get("round", true)):
		_open = raw
		return
	_open.resize(raw.size())
	for z in range(1, _size.y - 1):
		for x in range(1, _size.x - 1):
			var sum := 0.0
			for dz in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					sum += raw[(z + dz) * _size.x + x + dx]
			_open[z * _size.x + x] = sum / 9.0


func _get_used_channels_mask() -> int:
	return 1 << VoxelBuffer.CHANNEL_TYPE


## 0 deep in rock, 1 in the middle of a room (meters, bilinear between cell centers).
func openness(x: float, z: float) -> float:
	var fx := x - 0.5 - _min.x
	var fz := z - 0.5 - _min.y
	var ix := floori(fx)
	var iz := floori(fz)
	if ix < 0 or iz < 0 or ix >= _size.x - 1 or iz >= _size.y - 1:
		return 0.0
	var tx := fx - ix
	var tz := fz - iz
	var row := iz * _size.x
	var a := lerpf(_open[row + ix], _open[row + ix + 1], tx)
	var b := lerpf(_open[row + _size.x + ix], _open[row + _size.x + ix + 1], tx)
	return lerpf(a, b, tz)


func _generate_block(buffer: VoxelBuffer, origin: Vector3i, lod: int) -> void:
	if lod != 0: return
	var size := buffer.get_size()
	var y0 := origin.y
	var y1 := origin.y + size.y
	if y1 <= -DEPTH or y0 >= _wall_top + 12:
		return
	var floors: Array = spec.get("floor", [SurfaceBlocks.SOIL])
	var walls: Array = spec.get("wall", [SurfaceBlocks.STRATA_GREY])
	var top_block: int = spec.get("top", walls[0])
	var foot: int = spec.get("foot", -1)
	var pool: int = spec.get("pool", -1)
	var rug: int = spec.get("rug", -1)
	var crack: int = spec.get("crack", -1)
	var wainscot: int = spec.get("wainscot", -1)
	var wainscot_rail: int = spec.get("wainscot_rail", SurfaceBlocks.CARPET_SAFFRON)
	var jitter: float = spec.get("jitter", 0.12)
	var slope: float = spec.get("slope", 0.6)
	var top_jitter: float = spec.get("top_jitter", 3.0)
	var round_walls: bool = spec.get("round", true)
	for z in size.z:
		for x in size.x:
			var vx := origin.x + x
			var vz := origin.z + z
			var mx := (vx + 0.5) / FINE
			var mz := (vz + 0.5) / FINE
			var shape := _noise.get_noise_2d(vx, vz)
			var v := openness(mx, mz) + shape * jitter
			var block: int
			var top: int
			if v >= 0.5:
				# Floor.
				top = FLOOR
				var pick := _detail.get_noise_2d(vx, vz) + shape * 0.6
				block = floors[0] if pick < 0.18 else floors[1 % floors.size()] if pick < 0.42 else floors[2 % floors.size()]
				if pool >= 0 and v > 0.85 and _pools.get_noise_2d(vx, vz) > 0.42:
					block = pool
				var carpet := _rug(mx, mz, rug)
				if carpet < 0: carpet = _royal_carpet(mx, mz)
				if carpet >= 0:
					block = carpet
				if crack >= 0 and layout.is_crack(floori(mx), floori(mz)) and absf(_detail.get_noise_2d(vx * 0.6, vz * 0.6)) < 0.35:
					block = crack
				_fill(buffer, x, z, y0, y1, -DEPTH, top, block)
			elif bool(spec.get("floor_only", false)):
				_fill(buffer, x, z, y0, y1, -DEPTH, FLOOR, floors[0])
			else:
				# Wall: the face starts lower on caves and climbs into the rock.
				var into := clampf((0.5 - v) * 4.0, 0.0, 1.0)
				var height := float(_wall_top) * (lerpf(slope, 1.0, into) if round_walls else 1.0)
				top = int(height + _detail.get_noise_2d(vx * 0.5, vz * 0.5) * top_jitter)
				top = maxi(top, FLOOR + 4)
				var windows := int(spec.get("glass_every", 0))
				block = walls[0] if windows > 0 or shape < 0.15 else walls[1 % walls.size()]
				_fill(buffer, x, z, y0, y1, -DEPTH, top - 1, block)
				_fill(buffer, x, z, y0, y1, top - 1, top, top_block)
				# Built halls: tall windows at even steps along the wall face.
				if windows > 0 and into < 0.3 and posmod(floori(mx) + floori(mz), windows) == 0:
					_fill(buffer, x, z, y0, y1, FLOOR + 6, top - 6, walls[1 % walls.size()])
				# Built halls: dark oak panelling along the foot of the wall, a gold rail on top.
				if wainscot >= 0 and into < 0.3:
					_fill(buffer, x, z, y0, y1, FLOOR, FLOOR + 5, wainscot)
					_fill(buffer, x, z, y0, y1, FLOOR + 5, FLOOR + 6, wainscot_rail)
				if foot >= 0 and into < 0.25:
					_fill(buffer, x, z, y0, y1, FLOOR, FLOOR + 2 + int(absf(shape) * 6.0), foot)


func _fill(buffer: VoxelBuffer, x: int, z: int, y0: int, y1: int, from: int, to: int, block: int) -> void:
	var a := maxi(from, y0)
	var b := mini(to, y1)
	if b <= a: return
	buffer.fill_area(block, Vector3i(x, a - y0, z), Vector3i(x + 1, b - y0, z + 1), VoxelBuffer.CHANNEL_TYPE)


## The carpet block at (x, z), or -1: a strip down the middle of each big hall
## (rooms may carry their own `rug` block and `rug_axis` "x" or "z").
func _rug(x: float, z: float, fallback: int) -> int:
	for room: Dictionary in layout.rooms:
		var block: int = room.get("rug", fallback)
		if block < 0: continue
		var c: Vector2i = room.center
		var r := float(room.radius)
		if r < 7.0: continue
		var dx := x - c.x - 0.5
		var dz := z - c.y - 0.5
		var length := float(room.get("rz", r)) if str(room.get("rug_axis", "z")) == "z" else float(room.get("rx", r))
		if str(room.get("rug_axis", "z")) == "x":
			if absf(dx) < length - 1.5:
				var b := _carpet_pattern(block, absf(dz), dx, 2.0)
				if b >= 0: return b
		elif absf(dz) < length - 1.5:
			var b := _carpet_pattern(block, absf(dx), dz, 2.0)
			if b >= 0: return b
	return -1


## Runners and round rugs from the layout (royal halls), or -1.
func _royal_carpet(x: float, z: float) -> int:
	var p := Vector2(x, z)
	for runner: Dictionary in layout.runners:
		var a: Vector2 = runner.a
		var b: Vector2 = runner.b
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(0.001, ab.length_squared()), 0.0, 1.0)
		var across := p.distance_to(a + ab * t)
		var half: float = runner.half
		if across < half and t > 0.0 and t < 1.0:
			return _carpet_pattern(int(runner.block), across, t * ab.length(), half)
	for rug: Dictionary in layout.round_rugs:
		var d := p.distance_to(rug.center)
		var r: float = rug.radius
		if d < r:
			var trim := _trim_for(int(rug.block))
			if d > r - 0.3 or (d > r - 1.1 and d < r - 0.85) or (d > 2.0 and d < 2.25): return trim
			# Eight gold spokes between the rings.
			var off := absf(fposmod(atan2(p.y - rug.center.y, p.x - rug.center.x) / TAU * 8.0, 1.0) - 0.5)
			if d > 2.25 and d < r - 1.1 and off * d * TAU / 8.0 < 0.14: return trim
			return int(rug.block)
	return -1


## A royal carpet: its colour, a gold border and a gold diamond every 3 m.
## `across` from its middle line, `along` it (metres), `half` its half width.
func _carpet_pattern(block: int, across: float, along: float, half: float) -> int:
	if across >= half: return -1
	var trim := _trim_for(block)
	if across > half - 0.3: return trim
	if across > half - 0.55: return block
	if across > half - 0.8 and half > 1.4: return trim
	var diamond := absf(fposmod(along, 3.0) - 1.5) + across
	if diamond < 0.7 and diamond > 0.4: return trim
	if diamond < 0.15: return trim
	return block


func _trim_for(block: int) -> int:
	return SurfaceBlocks.CARPET_CRIMSON if block == SurfaceBlocks.CARPET_SAFFRON else SurfaceBlocks.CARPET_SAFFRON

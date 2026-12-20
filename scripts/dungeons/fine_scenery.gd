class_name FineScenery
extends RefCounted
## The fine dungeons' dressing (DungeonScenery calls it): six props per theme
## for the room corners, a lamp for each lamp spot, and glowing growth that
## climbs the walls. Glowing voxels go through DungeonScenery.glow() and take
## part in the theme's blinking and ripples (GlowRipples); their bases are the
## points the plants "talk" from.

const THEMES := ["sporewomb", "shipwreck", "jade_temple", "afterlife", "ice_barrow", "glass_maze", "cathedral", "starless", "reliquary", "hollow_heart",
	"moonhollow", "thornhall", "sundered_throne", "lion_temple", "lost_vaults", "forgotten"]
## Themes whose big rooms get a ring of their first prop (pillars, candles...).
const RINGED := ["forgotten", "jade_temple", "ice_barrow", "glass_maze", "cathedral", "hollow_heart", "sundered_throne", "lion_temple", "lost_vaults"]
## How much of the wall gets growth.
const GROWTH := {sporewomb = 0.16, shipwreck = 0.14, jade_temple = 0.12, afterlife = 0.34, ice_barrow = 0.1,
	glass_maze = 0.12, cathedral = 0.1, starless = 0.12, reliquary = 0.14, hollow_heart = 0.1,
	moonhollow = 0.14, thornhall = 0.14, sundered_throne = 0.12, lion_temple = 0.14, lost_vaults = 0.12, forgotten = 0.3}

var s: DungeonScenery
var rng: RandomNumberGenerator
var theme := ""


func _init(p_scenery: DungeonScenery, p_rng: RandomNumberGenerator, p_theme: String) -> void:
	s = p_scenery
	rng = p_rng
	theme = p_theme


func props() -> Array[Callable]:
	match theme:
		"sporewomb": return [_giant_mushroom, _puffballs, _fungus_log, _giant_mushroom, _spore_rock, _puffballs]
		"shipwreck": return [_hull, _barrels, _mast, _anchor, _barnacle_rock, _skeleton_chest]
		"jade_temple": return [_jade_pillar, _serpent_statue, _orchids, _stone_head, _jade_pillar, _altar]
		"afterlife": return [_bulb_stalks, _soul_ferns, _lotus_pool, _pale_arch, _bulb_stalks, _soul_stones]
		"ice_barrow": return [_runestone, _cairn, _ice_spikes, _frozen_warrior, _runestone, _shield_rack]
		"glass_maze": return [_glass_obelisk, _prisms, _mirror, _glass_dune, _glass_obelisk, _lens_stand]
		"cathedral": return [_candelabra, _pews, _angel, _organ, _candelabra, _fallen_bell]
		"reliquary": return [_cask_rack, _wine_rack, _reliquary_shelves, _tasting_table, _broken_wine, _cellar_pillar]
		"hollow_heart": return [_heart_column, _heart_brazier, _courtier_statue, _heart_urn, _fallen_column, _teal_shard]
		"moonhollow": return [_cottage_front, _lantern_string, _moon_well, _village_cart, _moon_graves, _paper_lanterns]
		"thornhall": return [_wicker_idol, _harvest_candles, _banquet_table, _straw_pile, _manor_portrait, _harvest_altar]
		"sundered_throne": return [_slate_pillar, _throne_crystals, _slate_statue, _broken_banner, _chained_brazier, _shattered_throne]
		"lion_temple": return [_sandstone_column, _lion_statue, _lion_brazier, _turquoise_pool, _sun_disc, _lapis_urns]
		"lost_vaults": return [_marble_column, _floor_void, _vault_candles, _marble_statue, _vault_reliquary, _split_altar]
		"forgotten": return [_dead_tree, _iron_cage, _stone_tiles, _puddle_reeds, _dead_tree, _broken_cart]
		_: return [_floating_pillar, _star_cluster, _mended_statue, _void_crystal, _floating_pillar, _halo_piece]


func lamp(at: Vector3) -> void:
	match theme:
		"sporewomb": _lamp_mushrooms(at)
		"shipwreck": _ship_lantern(at)
		"jade_temple": _green_brazier(at)
		"afterlife": _soul_lantern(at)
		"ice_barrow": _cold_brazier(at)
		"glass_maze": _lens_lamp(at)
		"cathedral": _candle_tree(at)
		"reliquary": _cellar_chandelier(at)
		"hollow_heart": _heart_lamp(at)
		"moonhollow": _moon_lamp(at)
		"thornhall": _harvest_lamp(at)
		"sundered_throne": _throne_lamp(at)
		"lion_temple": _lion_lamp(at)
		"lost_vaults": _vault_lamp(at)
		"forgotten": _grey_lantern(at)
		_: _star_brazier(at)


## Growth up the walls beside the floor (`cell` is the floor cell, `n` the
## direction of the wall, `t` along it).
func wall_growth(base: Vector3, n: Vector3, t: Vector3) -> void:
	match theme:
		"sporewomb": _shelf_fungus(base, n, t)
		"shipwreck": _kelp_strand(base, n, t)
		"jade_temple": _vines(base, n, t)
		"afterlife": _soul_vine(base, n, t)
		"ice_barrow": _icicles(base, n, t)
		"glass_maze": _wall_prisms(base, n, t)
		"cathedral": _wall_candles(base, n, t)
		"reliquary": _cellar_wall(base, n, t)
		"hollow_heart": _heart_wall(base, n, t)
		"moonhollow": _village_wall(base, n, t)
		"thornhall": _manor_wall(base, n, t)
		"sundered_throne": _slate_wall(base, n, t)
		"lion_temple": _lion_wall(base, n, t)
		"lost_vaults": _vault_wall(base, n, t)
		"forgotten": _dead_roots(base, n, t)
		_: _gold_seam(base, n, t)


# --- helpers ---------------------------------------------------------------------------

func _blob(at: Vector3, r: float, step: float, color: Color, glow := 0.0, rate := 0.4, rest := 0.5) -> void:
	var n := ceili(r / step)
	for y in range(-n, n + 1):
		for z in range(-n, n + 1):
			for x in range(-n, n + 1):
				var p := Vector3(x, y, z) * step
				if p.length() > r: continue
				# Only the shell: nothing inside shows.
				if (p + Vector3(step, 0, 0)).length() <= r and (p - Vector3(step, 0, 0)).length() <= r \
						and (p + Vector3(0, step, 0)).length() <= r and (p - Vector3(0, step, 0)).length() <= r \
						and (p + Vector3(0, 0, step)).length() <= r and (p - Vector3(0, 0, step)).length() <= r:
					continue
				if glow > 0.0: s.glow(at + p, Vector3.ONE * step, color, glow, rate, rest)
				else: s._voxel(at + p, Vector3.ONE * step, color.darkened(rng.randf() * 0.08))


func _stack(at: Vector3, height: int, step: float, width: float, color: Color, taper := 0.0) -> void:
	for y in height:
		var w := width * (1.0 - taper * float(y) / height)
		s._voxel(at + Vector3(0, y * step + step * 0.5, 0), Vector3(w, step, w), color.darkened(0.06 if y % 3 == 0 else 0.0))


func _jit(r: float) -> Vector3:
	return Vector3(rng.randf_range(-r, r), 0, rng.randf_range(-r, r))


# --- The Sporewomb ------------------------------------------------------------------

func _giant_mushroom(at: Vector3) -> void:
	var p := at + _jit(0.4)
	var height := rng.randf_range(2.0, 3.6)
	var stem := Color("d8cdb0")
	var lean := Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25))
	var steps := int(height / 0.2)
	for y in steps:
		var k := float(y) / steps
		s._voxel(p + lean * k * k + Vector3(0, y * 0.2 + 0.1, 0), Vector3(0.38 - k * 0.1, 0.2, 0.38 - k * 0.1), stem.darkened(0.05 * (y % 2)))
	var top := p + lean + Vector3(0, height, 0)
	var cap := Color("c47a2c")
	var r := rng.randf_range(1.0, 1.6)
	for z in range(-8, 9):
		for x in range(-8, 9):
			var d := Vector2(x, z).length() * 0.2
			if d > r: continue
			var h := (1.0 - (d / r) * (d / r)) * 0.55
			s._voxel(top + Vector3(x * 0.2, h + 0.1, z * 0.2), Vector3(0.2, 0.2, 0.2), cap.lightened(0.12 if (x + z) % 3 == 0 else 0.0))
			# Teal gills glow under the brim.
			if d > r * 0.35: s.glow(top + Vector3(x * 0.2, h - 0.06, z * 0.2), Vector3(0.2, 0.05, 0.2), Color("6fe8d6"), 1.0, 0.25, 0.45)
			if rng.randf() < 0.05: s.glow(top + Vector3(x * 0.2, h + 0.22, z * 0.2), Vector3.ONE * 0.08, Color("ffe8a0"), 1.0, 0.6, 0.6)
	s.glow_point(top)


func _puffballs(at: Vector3) -> void:
	for k in rng.randi_range(3, 5):
		var p := at + _jit(1.0)
		var r := rng.randf_range(0.25, 0.5)
		_blob(p + Vector3(0, r, 0), r, 0.12, Color("e6dcc4"))
		for d in 3:
			s.glow(p + Vector3(rng.randf_range(-r, r) * 0.7, r * 1.6, rng.randf_range(-r, r) * 0.7), Vector3.ONE * 0.08, Color("ffc04a"), 1.0, 0.5, 0.4)
		s.glow_point(p + Vector3.UP * r)


func _fungus_log(at: Vector3) -> void:
	var dir := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
	for i in 12:
		var p := at + dir * (i - 6) * 0.22 + Vector3.UP * 0.25
		s._voxel(p, Vector3(0.24, 0.45, 0.45), Color("4a3424").lightened(0.06 * (i % 2)))
		if i % 3 == 1:
			s.glow(p + Vector3.UP * 0.3, Vector3(0.3, 0.08, 0.3), Color("ffb347"), 0.8, 0.3, 0.4)
	s.glow_point(at + Vector3.UP * 0.5)


func _spore_rock(at: Vector3) -> void:
	_blob(at + Vector3(0, 0.3, 0), 0.7, 0.2, Color("5a4a3c"))
	for k in 6:
		s.glow(at + _jit(0.6) + Vector3(0, 0.75 + rng.randf() * 0.2, 0), Vector3(0.12, 0.06, 0.12), Color("6fe8d6"), 1.0, 0.5, 0.5)


func _lamp_mushrooms(at: Vector3) -> void:
	for k in 4:
		var p := at + _jit(0.5)
		var h := rng.randf_range(0.6, 1.5)
		_stack(p, int(h / 0.15), 0.15, 0.14, Color("d8cdb0"))
		_blob(p + Vector3(0, h + 0.1, 0), 0.32, 0.11, Color("ffb347"), 1.0, 0.35, 0.9)
	s.glow_point(at + Vector3.UP)


func _shelf_fungus(base: Vector3, n: Vector3, t: Vector3) -> void:
	var y := 0.3
	for k in rng.randi_range(2, 5):
		y += rng.randf_range(0.3, 0.7)
		var w := rng.randf_range(0.3, 0.6)
		var p := base + Vector3.UP * y + t * rng.randf_range(-0.2, 0.2)
		for i in range(-2, 3):
			s._voxel(p + t * i * w * 0.2 - n * 0.1, Vector3(0.14, 0.08, 0.14) + (t.abs() * w * 0.2), Color("c98a3c"))
		s.glow(p - n * 0.18 - Vector3.UP * 0.06, Vector3(0.1, 0.04, 0.1) + t.abs() * w * 0.7, Color("6fe8d6"), 1.0, 0.3, 0.4)
	s.glow_point(base + Vector3.UP * y)


# --- Saltbone Wreck -----------------------------------------------------------------

func _hull(at: Vector3) -> void:
	var dir := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
	var side := dir.cross(Vector3.UP)
	var plank := Color("4c3828")
	for i in 9:
		var along := (i - 4) * 0.35
		var ribs := i % 3 == 0
		for h in 8:
			var a := h / 7.0 * PI * 0.5
			var p := at + dir * along + side * (cos(a) * 1.4 - 0.6) + Vector3.UP * (sin(a) * 1.8 + 0.1)
			if not ribs and rng.randf() < 0.25: continue  # holes stove in
			s._voxel(p, Vector3(0.36, 0.25, 0.14) if not ribs else Vector3(0.12, 0.26, 0.2), plank.darkened(0.15) if ribs else plank.lightened(0.05 * (h % 2)))
	for k in 4:
		s._voxel(at + _jit(1.0) + Vector3.UP * 0.05, Vector3(0.12, 0.08, 0.12), Color("e0dccb"))


func _barrels(at: Vector3) -> void:
	for k in rng.randi_range(2, 4):
		var p := at + _jit(0.9)
		for y in 5:
			var w := 0.45 if y in [1, 2, 3] else 0.38
			s._voxel(p + Vector3(0, y * 0.16 + 0.08, 0), Vector3(w, 0.16, w), Color("2a2a2c") if y in [1, 3] else Color("6a4a30"))


func _mast(at: Vector3) -> void:
	_stack(at, 18, 0.2, 0.3, Color("4a3424"))
	s._voxel(at + Vector3(0, 3.0, 0), Vector3(2.0, 0.14, 0.14), Color("4a3424"))
	for y in 8:
		for x in range(-4, 5):
			if rng.randf() < 0.3 + y * 0.06: continue
			s._voxel(at + Vector3(x * 0.2, 2.85 - y * 0.2, 0.1), Vector3(0.2, 0.2, 0.04), Color("cfc4a8").darkened(y * 0.04))


func _anchor(at: Vector3) -> void:
	var iron := Color("3a3c40")
	_stack(at, 9, 0.2, 0.14, iron)
	s._voxel(at + Vector3(0, 1.55, 0), Vector3(0.7, 0.12, 0.12), iron)
	for i in 5:
		var a := PI + i * PI / 4.0
		s._voxel(at + Vector3(cos(a) * 0.55, 0.3 + sin(a) * 0.3 + 0.3, 0), Vector3(0.14, 0.14, 0.14), iron.lightened(0.1))
	s._voxel(at + Vector3(0, 1.85, 0), Vector3(0.3, 0.3, 0.06), Color("8a6a3a"))


func _barnacle_rock(at: Vector3) -> void:
	_blob(at + Vector3(0, 0.35, 0), 0.8, 0.2, Color("4a5450"))
	for k in 8:
		s._voxel(at + _jit(0.7) + Vector3(0, 0.75 + rng.randf() * 0.3, 0), Vector3.ONE * 0.1, Color("e0dccb"))
	for k in 3:
		s.glow(at + _jit(0.6) + Vector3(0, 0.95, 0), Vector3.ONE * 0.12, Color("3fd8c8"), 1.0, 0.4, 0.5)
	s.glow_point(at + Vector3.UP)


func _skeleton_chest(at: Vector3) -> void:
	var p := at + _jit(0.3)
	s._voxel(p + Vector3(0, 0.25, 0), Vector3(0.8, 0.5, 0.5), Color("5a3a24"))
	s._voxel(p + Vector3(0, 0.55, -0.05), Vector3(0.82, 0.12, 0.55), Color("6a4a30"))
	for k in 6:
		s.glow(p + _jit(0.5) + Vector3(0, 0.05, 0.4), Vector3(0.1, 0.04, 0.1), Color("ffd060"), 0.6, 0.7, 0.3)
	s._voxel(p + Vector3(0.7, 0.15, 0.3), Vector3(0.27, 0.25, 0.23), DungeonScenery.BONE)


func _ship_lantern(at: Vector3) -> void:
	_stack(at, 12, 0.2, 0.12, Color("4a3424"))
	s._voxel(at + Vector3(0.25, 2.35, 0), Vector3(0.5, 0.08, 0.08), Color("2a2a2c"))
	var lamp := at + Vector3(0.45, 2.05, 0)
	s._voxel(lamp + Vector3(0, 0.22, 0), Vector3(0.3, 0.06, 0.3), Color("2a2a2c"))
	s.glow(lamp, Vector3(0.22, 0.32, 0.22), Color("ffb860"), 1.0, 2.2, 0.9)
	s.glow_point(lamp)


func _kelp_strand(base: Vector3, n: Vector3, t: Vector3) -> void:
	var h := rng.randi_range(8, 20)
	for k in h:
		var p := base + Vector3.UP * (k * 0.18 + 0.1) + t * sin(k * 0.6 + base.x) * 0.12 - n * 0.05
		s._voxel(p, Vector3(0.1, 0.2, 0.1), Color("2f4a2a").lightened(0.08 * (k % 3)))
		if k % 6 == 3: s._voxel(p + t * 0.1, Vector3(0.18, 0.06, 0.08), Color("3a5a30"))
	if rng.randf() < 0.5:
		s.glow(base + Vector3.UP * 0.1 - n * 0.15, Vector3(0.18, 0.12, 0.18), Color("3fd8c8"), 1.0, 0.5, 0.6)
		s.glow_point(base)


# --- The Jade Ziggurat -------------------------------------------------------------

func _jade_pillar(at: Vector3) -> void:
	for y in 22:
		var band := y % 6 == 0
		var w := 0.85 if y in [0, 21] else 0.65
		if band: s.glow(at + Vector3(0, y * 0.25 + 0.125, 0), Vector3(w + 0.04, 0.12, w + 0.04), Color("ffd060"), 0.7, 0.2, 0.3)
		else: s._voxel(at + Vector3(0, y * 0.25 + 0.125, 0), Vector3(w, 0.25, w), Color("4a9a74").darkened(0.08 * (y % 2)))
	s.glow_point(at + Vector3.UP * 1.5)


func _serpent_statue(at: Vector3) -> void:
	var jade := Color("3f8a6a")
	for i in 30:
		var a := i * 0.45
		var p := at + Vector3(cos(a) * 0.5, i * 0.08 + 0.15, sin(a) * 0.5)
		s._voxel(p, Vector3.ONE * 0.3, jade.lightened(0.1 * (i % 2)))
	var head := at + Vector3(0, 2.7, -0.3)
	s._voxel(head, Vector3(0.45, 0.35, 0.6), jade)
	for side in [-1.0, 1.0]:
		s.glow(head + Vector3(side * 0.16, 0.12, -0.25), Vector3.ONE * 0.08, Color("ffd060"), 1.0, 0.3, 0.8)
	for k in 5:
		s._voxel(head + Vector3((k - 2) * 0.12, 0.3, 0.15), Vector3(0.08, 0.3, 0.08), Color("d8b04a"))


func _orchids(at: Vector3) -> void:
	for k in 6:
		var p := at + _jit(0.9)
		var h := rng.randi_range(3, 7)
		for y in h:
			s._voxel(p + Vector3(0, y * 0.14 + 0.07, 0), Vector3(0.06, 0.14, 0.06), Color("3f7a2e"))
		s.glow(p + Vector3(0, h * 0.14 + 0.08, 0), Vector3(0.2, 0.12, 0.2), [Color("ff7ab0"), Color("ffd060"), Color("c87aff")][k % 3], 0.8, 0.3, 0.35)
	s.glow_point(at + Vector3.UP * 0.6)


func _stone_head(at: Vector3) -> void:
	_blob(at + Vector3(0, 0.6, 0), 0.65, 0.18, Color("a8a088"))
	for side in [-1.0, 1.0]:
		s.glow(at + Vector3(side * 0.22, 0.75, -0.55), Vector3(0.14, 0.08, 0.06), Color("6af0a0"), 1.0, 0.25, 0.5)
	s._voxel(at + Vector3(0, 0.4, -0.58), Vector3(0.4, 0.06, 0.06), Color("2a2a22"))


func _altar(at: Vector3) -> void:
	s._voxel(at + Vector3(0, 0.3, 0), Vector3(1.4, 0.6, 0.9), Color("9a927a"))
	s._voxel(at + Vector3(0, 0.65, 0), Vector3(1.5, 0.1, 1.0), Color("d8b04a"))
	s.glow(at + Vector3(0, 0.8, 0), Vector3(0.3, 0.2, 0.3), Color("6af0a0"), 1.0, 0.4, 0.8)
	s.glow_point(at + Vector3.UP)


func _green_brazier(at: Vector3) -> void:
	_stack(at, 6, 0.2, 0.3, Color("d8b04a"), 0.4)
	s._voxel(at + Vector3(0, 1.25, 0), Vector3(0.7, 0.15, 0.7), Color("b8902a"))
	for k in 6:
		s.glow(at + _jit(0.2) + Vector3(0, 1.4 + k * 0.1, 0), Vector3.ONE * (0.24 - k * 0.025), Color("6af0a0").lerp(Color("e0ffd0"), k / 6.0), 1.0, 1.6, 0.9)
	s.glow_point(at + Vector3.UP * 1.5)


func _vines(base: Vector3, n: Vector3, t: Vector3) -> void:
	var h := rng.randi_range(10, 24)
	for k in h:
		var p := base + Vector3.UP * (k * 0.15 + 0.1) + t * sin(k * 0.5) * 0.1 - n * 0.04
		s._voxel(p, Vector3(0.08, 0.16, 0.08), Color("3e7a32").lightened(0.06 * (k % 2)))
		if k % 3 == 0: s._voxel(p + t * 0.12, Vector3(0.14, 0.05, 0.1), Color("5c9a42"))
		if k % 7 == 5: s.glow(p - n * 0.06, Vector3.ONE * 0.1, Color("ff7ab0"), 0.7, 0.3, 0.25)
	if rng.randf() < 0.3:
		s.glow(base + Vector3.UP * rng.randf_range(1.2, 2.4) - n * 0.02, Vector3(0.3, 0.3, 0.04) + t.abs() * 0.0, Color("ffd060"), 1.0, 0.15, 0.25)
	s.glow_point(base + Vector3.UP)


# --- Afterlife -----------------------------------------------------------------------

const SOUL := [Color("5ff0ff"), Color("e070ff"), Color("ffd27a")]


func _bulb_stalks(at: Vector3) -> void:
	for k in rng.randi_range(4, 7):
		var p := at + _jit(1.0)
		var h := rng.randi_range(6, 16)
		var bend := Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
		for y in h:
			var q := float(y) / h
			s._voxel(p + bend * q * q + Vector3(0, y * 0.15 + 0.07, 0), Vector3(0.07, 0.15, 0.07), Color("2a3158").lightened(q * 0.15))
		var tip := p + bend + Vector3(0, h * 0.15 + 0.1, 0)
		_blob(tip, rng.randf_range(0.12, 0.22), 0.08, SOUL[rng.randi() % 3], 1.0, rng.randf_range(0.15, 0.5), 0.55)
		s.glow_point(tip)


func _soul_ferns(at: Vector3) -> void:
	for k in rng.randi_range(3, 5):
		var p := at + _jit(0.9)
		for f in 5:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, f * TAU / 5.0 + rng.randf())
			for i in 7:
				var q := i / 6.0
				var at2 := p + dir * q * 0.9 + Vector3.UP * (sin(q * PI * 0.8) * 0.7 + 0.05)
				if i == 6: s.glow(at2, Vector3.ONE * 0.1, Color("5ff0ff"), 1.0, 0.35, 0.6)
				else: s._voxel(at2, Vector3(0.1, 0.06, 0.1), Color("1f3a44").lightened(q * 0.25))
		s.glow_point(p + Vector3.UP * 0.5)


func _lotus_pool(at: Vector3) -> void:
	for z in range(-6, 7):
		for x in range(-6, 7):
			if Vector2(x, z).length() > 6.0: continue
			s.glow(at + Vector3(x * 0.2, 0.02, z * 0.2), Vector3(0.2, 0.03, 0.2), Color("123048"), 0.4, 0.1, 0.4)
	for k in 6:
		var p := at + _jit(0.9) + Vector3.UP * 0.06
		s._voxel(p, Vector3(0.36, 0.03, 0.36), Color("1f4a3a"))
		if k % 2 == 0:
			for petal in 5:
				var d := Vector3.FORWARD.rotated(Vector3.UP, petal * TAU / 5.0) * 0.1
				s.glow(p + d + Vector3.UP * 0.1, Vector3(0.08, 0.12, 0.08), Color("f0b0ff"), 1.0, 0.3, 0.7)
			s.glow_point(p)


func _pale_arch(at: Vector3) -> void:
	var dir := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * PI)
	var stone := Color("8f8ca8")
	for i in 15:
		var a := i / 14.0 * PI
		var p := at + dir * cos(a) * 1.1 + Vector3.UP * (sin(a) * 2.0 + 0.2)
		s._voxel(p, Vector3(0.32, 0.32, 0.32), stone.lightened(0.1 * (i % 2)))
		if i == 7: s.glow(p + Vector3.UP * 0.05, Vector3(0.14, 0.14, 0.36), Color("c8f8ff"), 1.0, 0.2, 0.7)
	for side in [-1.0, 1.0]:
		_stack(at + dir * side * 1.1, 2, 0.2, 0.4, stone)


func _soul_stones(at: Vector3) -> void:
	for k in 4:
		var p := at + _jit(0.8) + Vector3.UP * rng.randf_range(0.6, 1.6)
		_blob(p, rng.randf_range(0.18, 0.3), 0.1, Color("34314f"))
		s.glow(p + Vector3.UP * 0.25, Vector3.ONE * 0.08, SOUL[k % 3], 1.0, 0.4, 0.8)
		s.glow_point(p)


func _soul_lantern(at: Vector3) -> void:
	var wood := Color("2c2a44")
	for y in 12:
		s._voxel(at + Vector3(sin(y * 0.3) * 0.08, y * 0.2 + 0.1, 0), Vector3(0.12, 0.2, 0.12), wood)
	var lamp := at + Vector3(0.3, 2.2, 0)
	s._voxel(lamp + Vector3(-0.15, 0.25, 0), Vector3(0.3, 0.06, 0.06), wood)
	for c in [Vector3(-0.12, 0, -0.12), Vector3(0.12, 0, -0.12), Vector3(-0.12, 0, 0.12), Vector3(0.12, 0, 0.12)]:
		s._voxel(lamp + c, Vector3(0.04, 0.34, 0.04), Color("c8c4d8"))
	s.glow(lamp, Vector3(0.18, 0.22, 0.18), Color("5ff0ff"), 1.0, 0.5, 1.0)
	s.glow_point(lamp)


## Vines up the wall with glowing nodes: the network the light runs through.
func _soul_vine(base: Vector3, n: Vector3, t: Vector3) -> void:
	var h := rng.randi_range(10, 30)
	var color: Color = SOUL[rng.randi() % 3]
	var drift := rng.randf_range(-0.4, 0.4)
	for k in h:
		var p := base + Vector3.UP * (k * 0.14 + 0.08) + t * (sin(k * 0.45 + base.z) * 0.14 + drift * k * 0.02) - n * 0.03
		s._voxel(p, Vector3(0.07, 0.15, 0.07), Color("1f2a44").lightened(0.05 * (k % 2)))
		if k % 4 == 2:
			s.glow(p - n * 0.05 + t * 0.06, Vector3.ONE * 0.09, color, 1.0, rng.randf_range(0.1, 0.4), 0.35)
		if k % 5 == 0:
			s.glow(p + t * 0.12, Vector3(0.12, 0.04, 0.1), Color("2a6a7a"), 0.6, 0.2, 0.3)
	for k in 3:  # glowing moss at the foot
		s.glow(base + t * rng.randf_range(-0.35, 0.35) + Vector3.UP * 0.03 - n * 0.2, Vector3(0.18, 0.05, 0.18), Color("1f5a66"), 0.7, 0.15, 0.35)
	s.glow_point(base + Vector3.UP * h * 0.07)


# --- Rimewake Barrow -------------------------------------------------------------------

func _runestone(at: Vector3) -> void:
	var stone := Color("4a5262")
	for y in 12:
		var w := 0.7 - absf(y - 5) * 0.025
		s._voxel(at + Vector3(0, y * 0.22 + 0.11, 0), Vector3(w, 0.22, 0.3), stone.lightened(0.05 * (y % 2)))
	for y in [3, 5, 7, 9]:
		s.glow(at + Vector3(rng.randf_range(-0.15, 0.15), y * 0.22 + 0.11, -0.16), Vector3(0.14, 0.14, 0.04), Color("6ad0ff"), 1.0, 0.15, 0.6)
	s._voxel(at + Vector3(0, 2.7, 0), Vector3(0.6, 0.06, 0.32), Color("e8f0f8"))
	s.glow_point(at + Vector3.UP * 1.4)


func _cairn(at: Vector3) -> void:
	for y in 4:
		for k in 7 - y * 2:
			var a := k * TAU / maxf(1, 7 - y * 2) + y
			var r := 0.6 - y * 0.15
			s._voxel(at + Vector3(cos(a) * r, y * 0.25 + 0.15, sin(a) * r), Vector3(0.3, 0.25, 0.3), Color("5a6474").darkened(rng.randf() * 0.2))
	s._voxel(at + Vector3(0, 1.15, 0), Vector3(0.5, 0.06, 0.5), Color("e8f0f8"))


func _ice_spikes(at: Vector3) -> void:
	for k in 4:
		var p := at + _jit(0.8)
		var h := rng.randi_range(5, 12)
		for y in h:
			var w := 0.36 * (1.0 - float(y) / h) + 0.06
			s.glow(p + Vector3(0, y * 0.2 + 0.1, 0), Vector3(w, 0.2, w), Color("8ac4ec").lerp(Color("e0f8ff"), float(y) / h), 0.35, 0.1, 0.4)
		s.glow_point(p + Vector3.UP * 0.6)


func _frozen_warrior(at: Vector3) -> void:
	# A dark figure inside a block of ice.
	for y in 10:
		for x in range(-2, 3):
			s.glow(at + Vector3(x * 0.25, y * 0.25 + 0.125, 0.3), Vector3(0.25, 0.25, 0.04), Color("7ab4dc"), 0.25, 0.05, 0.5)
	_stack(at, 6, 0.2, 0.3, Color("1a2230"))
	s._voxel(at + Vector3(0, 1.4, 0), Vector3(0.28, 0.3, 0.28), Color("1a2230"))
	s.glow(at + Vector3(0, 1.45, -0.15), Vector3(0.16, 0.05, 0.04), Color("6ad0ff"), 1.0, 0.1, 0.6)
	for x in [-0.3, 0.3]:
		s._voxel(at + Vector3(x, 0.9, 0), Vector3(0.12, 0.6, 0.12), Color("1a2230"))


func _shield_rack(at: Vector3) -> void:
	s._voxel(at + Vector3(0, 0.7, 0), Vector3(1.6, 0.1, 0.1), Color("4a3424"))
	for i in 3:
		var p := at + Vector3((i - 1) * 0.5, 0.65, -0.1)
		_blob(p, 0.24, 0.08, [Color("6a2a2a"), Color("2a3a6a"), Color("6a6a2a")][i])
		s._voxel(p + Vector3(0, 0, -0.08), Vector3(0.1, 0.1, 0.06), Color("8a8a90"))


func _cold_brazier(at: Vector3) -> void:
	_stack(at, 6, 0.2, 0.22, Color("3a3c44"))
	s._voxel(at + Vector3(0, 1.25, 0), Vector3(0.8, 0.12, 0.8), Color("2a2c34"))
	for k in 6:
		s.glow(at + _jit(0.25) + Vector3(0, 1.4 + k * 0.12, 0), Vector3.ONE * (0.26 - k * 0.03), Color("6ad0ff").lerp(Color("e0f8ff"), k / 6.0), 1.0, 1.4, 0.9)
	s.glow_point(at + Vector3.UP * 1.5)


func _icicles(base: Vector3, n: Vector3, t: Vector3) -> void:
	var top := base + Vector3.UP * rng.randf_range(2.6, 3.6) - n * 0.05
	for k in rng.randi_range(2, 5):
		var p := top + t * rng.randf_range(-0.4, 0.4)
		var h := rng.randi_range(3, 8)
		for y in h:
			s.glow(p - Vector3.UP * y * 0.14, Vector3.ONE * (0.14 - y * 0.012), Color("b8e4ff"), 0.3, 0.05, 0.4)
	if rng.randf() < 0.4:
		s.glow(base + Vector3.UP * rng.randf_range(1.0, 2.0) + n * 0.04, Vector3(0.2, 0.26, 0.04) + t.abs() * 0.06, Color("6ad0ff"), 1.0, 0.12, 0.3)
		s.glow_point(base + Vector3.UP * 1.5)
	for k in 3:
		s._voxel(base + t * rng.randf_range(-0.4, 0.4) + Vector3.UP * 0.04 - n * 0.15, Vector3(0.3, 0.08, 0.3), Color("eef3f8"))


# --- The Glass Labyrinth ---------------------------------------------------------------

const RAINBOW := [Color("ff8af0"), Color("7af0ff"), Color("fff07a"), Color("8aff9a"), Color("ffb07a")]


func _glass_obelisk(at: Vector3) -> void:
	for y in 18:
		var w := 0.6 * (1.0 - y / 22.0)
		var c: Color = RAINBOW[(y / 3) % RAINBOW.size()]
		s.glow(at + Vector3(0, y * 0.22 + 0.11, 0), Vector3(w, 0.22, w), Color("e6f2f6").lerp(c, 0.25), 0.45, 0.15, 0.35)
	s.glow_point(at + Vector3.UP * 2.0)


func _prisms(at: Vector3) -> void:
	for k in 5:
		var p := at + _jit(0.9)
		var h := rng.randi_range(3, 8)
		var c: Color = RAINBOW[k % RAINBOW.size()]
		for y in h:
			s.glow(p + Vector3(0, y * 0.16 + 0.08, 0), Vector3(0.18, 0.16, 0.18), c, 0.8, 0.3, 0.45)
		s.glow_point(p + Vector3.UP * 0.5)


func _mirror(at: Vector3) -> void:
	var dir := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * PI)
	for y in 10:
		for i in range(-3, 4):
			s.glow(at + dir * i * 0.2 + Vector3(0, y * 0.2 + 0.3, 0), Vector3(0.2, 0.2, 0.2) * Vector3(1, 1, 1) * 0.95,
				Color("f4f8ff") if (i + y) % 4 else Color("ffe08a"), 0.5, 0.2, 0.4)
	_stack(at, 2, 0.15, 0.6, Color("b8a888"))


func _glass_dune(at: Vector3) -> void:
	for k in 10:
		s._voxel(at + _jit(1.2) + Vector3(0, 0.08, 0), Vector3(0.6, 0.16 + rng.randf() * 0.15, 0.6), Color("f0e2c0"))
	for k in 6:
		s.glow(at + _jit(1.0) + Vector3(0, 0.3, 0), Vector3(0.06, 0.25, 0.12), RAINBOW[k % RAINBOW.size()], 0.8, 0.4, 0.3)


func _lens_stand(at: Vector3) -> void:
	_stack(at, 7, 0.2, 0.14, Color("b8902a"))
	for i in 12:
		var a := i * TAU / 12.0
		s._voxel(at + Vector3(cos(a) * 0.4, 1.8 + sin(a) * 0.4, 0), Vector3.ONE * 0.12, Color("d8b04a"))
	s.glow(at + Vector3(0, 1.8, 0), Vector3(0.6, 0.6, 0.06), Color("f4f8ff"), 0.9, 0.3, 0.6)
	s.glow_point(at + Vector3.UP * 1.8)


func _lens_lamp(at: Vector3) -> void:
	_stack(at, 9, 0.2, 0.16, Color("b8902a"))
	s.glow(at + Vector3(0, 2.0, 0), Vector3(0.32, 0.32, 0.32), Color("fff6d8"), 1.0, 0.3, 1.0)
	for k in 4:
		var d := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 4.0) * 0.32
		s.glow(at + Vector3(0, 2.0, 0) + d, Vector3.ONE * 0.1, RAINBOW[k], 1.0, 0.6, 0.6)
	s.glow_point(at + Vector3.UP * 2.0)


func _wall_prisms(base: Vector3, n: Vector3, t: Vector3) -> void:
	for k in rng.randi_range(2, 4):
		var p := base + t * rng.randf_range(-0.4, 0.4) - n * 0.1
		var h := rng.randi_range(2, 6)
		var c: Color = RAINBOW[rng.randi() % RAINBOW.size()]
		for y in h:
			s.glow(p + Vector3(0, y * 0.14 + 0.07, 0) - n * y * 0.02, Vector3(0.12, 0.14, 0.12), c, 0.8, 0.25, 0.3)
	s.glow_point(base + Vector3.UP * 0.4)


# --- The Unlit Cathedral ---------------------------------------------------------------

const WAX := Color("ece6d8")
const FLAME := Color("ffcf8a")


func _candle(p: Vector3, h: int) -> void:
	for y in h:
		s._voxel(p + Vector3(0, y * 0.08 + 0.04, 0), Vector3(0.07, 0.08, 0.07), WAX.darkened(0.04 * (y % 2)))
	s.glow(p + Vector3(0, h * 0.08 + 0.07, 0), Vector3(0.05, 0.1, 0.05), FLAME, 1.0, 2.4, 1.0)


func _candelabra(at: Vector3) -> void:
	var iron := Color("26242e")
	_stack(at, 10, 0.2, 0.12, iron)
	for side in [-1.0, 0.0, 1.0]:
		var arm := at + Vector3(side * 0.45, 2.0 - absf(side) * 0.2, 0)
		s._voxel(arm, Vector3(0.12, 0.08, 0.12), iron)
		s._voxel(at + Vector3(side * 0.22, 1.85, 0), Vector3(0.45, 0.06, 0.06), iron)
		_candle(arm + Vector3.UP * 0.05, 4)
	s.glow_point(at + Vector3.UP * 2.2)


func _pews(at: Vector3) -> void:
	for k in 3:
		s._voxel(at + Vector3(0, 0.35, k * 0.8 - 0.8), Vector3(1.8, 0.1, 0.4), Color("2a1e1a"))
		s._voxel(at + Vector3(0, 0.65, k * 0.8 - 0.6), Vector3(1.8, 0.5, 0.08), Color("221814"))
		for x in [-0.8, 0.8]:
			s._voxel(at + Vector3(x, 0.17, k * 0.8 - 0.8), Vector3(0.08, 0.35, 0.35), Color("221814"))


func _angel(at: Vector3) -> void:
	var stone := Color("4a4654")
	s._voxel(at + Vector3(0, 0.25, 0), Vector3(0.9, 0.5, 0.9), Color("2e2c36"))
	_stack(at + Vector3.UP * 0.5, 7, 0.2, 0.4, stone, 0.3)
	_blob(at + Vector3(0, 2.1, 0), 0.18, 0.08, stone)
	for side in [-1.0, 1.0]:
		for i in 6:
			s._voxel(at + Vector3(side * (0.3 + i * 0.12), 1.6 + i * 0.1 - (i * i) * 0.02, 0.15), Vector3(0.14, 0.5 - i * 0.05, 0.06), stone.lightened(0.05 * i))
	s.glow(at + Vector3(0, 2.1, -0.16), Vector3(0.1, 0.04, 0.04), Color("c070ff"), 0.8, 0.2, 0.3)


func _organ(at: Vector3) -> void:
	for i in 9:
		var h := 8 + int(abs(4 - i) * -1.5 + 6)
		for y in h:
			s._voxel(at + Vector3((i - 4) * 0.22, y * 0.22 + 0.11, 0), Vector3(0.18, 0.22, 0.18), Color("b8902a").darkened(0.15 if y % 4 == 0 else 0.0))
	s._voxel(at + Vector3(0, 0.5, -0.4), Vector3(2.0, 1.0, 0.5), Color("2a1e1a"))


func _fallen_bell(at: Vector3) -> void:
	for y in 6:
		var w := 0.5 + y * 0.18
		s._voxel(at + Vector3(0, 1.1 - y * 0.18, 0), Vector3(w, 0.18, w), Color("6a5a3a").darkened(y * 0.04))
	for k in 5: _candle(at + _jit(1.2), rng.randi_range(2, 5))


func _candle_tree(at: Vector3) -> void:
	var iron := Color("26242e")
	_stack(at, 12, 0.2, 0.14, iron)
	for ring in 2:
		var r := 0.5 - ring * 0.2
		for k in 6:
			var a := k * TAU / 6.0 + ring
			var p := at + Vector3(cos(a) * r, 1.6 + ring * 0.6, sin(a) * r)
			s._voxel(p, Vector3(0.1, 0.06, 0.1), iron)
			_candle(p + Vector3.UP * 0.03, 3 + ring)
	s.glow_point(at + Vector3.UP * 2.0)


func _wall_candles(base: Vector3, n: Vector3, t: Vector3) -> void:
	for k in rng.randi_range(3, 7):
		_candle(base + t * rng.randf_range(-0.45, 0.45) - n * rng.randf_range(0.0, 0.25), rng.randi_range(2, 7))
	for k in 3:  # wax pooled under them
		s._voxel(base + t * rng.randf_range(-0.4, 0.4) + Vector3.UP * 0.02 - n * 0.1, Vector3(0.2, 0.03, 0.2), WAX.darkened(0.1))
	s.glow_point(base + Vector3.UP * 0.4)


# --- The Reliquary -------------------------------------------------------------------

const CELLAR_OAK := Color("60402b")
const CELLAR_IRON := Color("292831")
const BLACK_WINE := Color("300e20")


func _wine_pool(at: Vector3, radius: float) -> void:
	for z in range(-2, 3):
		for x in range(-3, 4):
			if Vector2(x / 3.0, z / 2.0).length() > 1.0: continue
			s._voxel(at + Vector3(x * radius / 3.0, 0.025, z * radius * 0.33), Vector3(radius * 0.35, 0.035, radius * 0.35), BLACK_WINE.lightened(0.03 * ((x + z) % 2)))
	for k in 3:  # reflected candlelight on the black surface
		s.glow(at + Vector3((k - 1) * radius * 0.3, 0.05, -radius * 0.18), Vector3(radius * 0.2, 0.012, 0.04), Color("82374c"), 0.25, 0.15, 0.35)
	s.glow_point(at + Vector3.UP * 0.05)


func _cask_rack(at: Vector3) -> void:
	for x in [-0.9, 0.9]:
		for z in [-0.35, 0.35]:
			s._voxel(at + Vector3(x, 0.8, z), Vector3(0.12, 1.6, 0.12), CELLAR_OAK.darkened(0.2))
	for y in [0.25, 1.08]:
		s._voxel(at + Vector3(0, y, 0), Vector3(2.0, 0.12, 0.95), CELLAR_OAK)
	for k in 3:
		var p := at + Vector3((k - 0.5) * 0.88 if k < 2 else 0.0, 0.68 if k < 2 else 1.51, 0)
		for z in 7:
			var w := 0.68 if z in [0, 6] else 0.78
			var hoop := z in [1, 5]
			s._voxel(p + Vector3(0, 0, (z - 3) * 0.14), Vector3(w, w, 0.14), CELLAR_IRON if hoop else CELLAR_OAK.lightened(0.06 * (z % 2)))
		for x in [-0.2, 0.0, 0.2]:  # stave seams across the front ends
			s._voxel(p + Vector3(x, 0, -0.496), Vector3(0.025, 0.62, 0.018), CELLAR_OAK.darkened(0.3))
		if k == 0 or rng.randf() < 0.35:
			var tap := p + Vector3(0, -0.12, -0.6)
			s._voxel(tap, Vector3(0.1, 0.1, 0.25), CELLAR_IRON)
			s._voxel(tap + Vector3(0, 0.1, -0.04), Vector3(0.22, 0.06, 0.06), CELLAR_IRON.lightened(0.15))
			var drip := Vector3(tap.x, at.y, tap.z - 0.1)
			for y in 4:
				s._voxel(drip + Vector3.UP * (tap.y - at.y) * (y + 0.5) / 4.0, Vector3(0.035, (tap.y - at.y) / 4.0, 0.035), BLACK_WINE)
			_wine_pool(drip, 0.4)


func _wine_rack(at: Vector3) -> void:
	for x in [-0.75, 0.75]:
		_stack(at + Vector3(x, 0, 0), 14, 0.2, 0.14, CELLAR_OAK)
	for y in 4:
		var shelf := at + Vector3(0, 0.25 + y * 0.65, 0)
		s._voxel(shelf, Vector3(1.6, 0.1, 0.6), CELLAR_OAK.darkened(0.12))
		for x in 5:
			var bottle := shelf + Vector3((x - 2) * 0.28, 0.22, 0)
			s._voxel(bottle, Vector3(0.18, 0.34, 0.2), Color("18362d") if (x + y) % 2 else Color("291b31"))
			s._voxel(bottle + Vector3(0, 0.23, 0), Vector3(0.07, 0.12, 0.08), Color("111c21"))
			s._voxel(bottle + Vector3(0, 0, -0.105), Vector3(0.1, 0.12, 0.02), Color("a99877"))


func _reliquary_shelves(at: Vector3) -> void:
	for x in [-0.85, 0.85]:
		_stack(at + Vector3(x, 0, 0), 12, 0.2, 0.12, CELLAR_OAK.darkened(0.15))
	for y in 3:
		var shelf := at + Vector3(0, 0.22 + y * 0.75, 0)
		s._voxel(shelf, Vector3(1.8, 0.12, 0.65), CELLAR_OAK)
		for x in 3:
			var p := shelf + Vector3((x - 1) * 0.55, 0.06, 0)
			var silver := Color("a9a7b6") if (x + y) % 2 else Color("63405f")
			for k in 4:
				var w := 0.32 if k in [1, 2] else 0.22
				s._voxel(p + Vector3(0, k * 0.12 + 0.06, 0), Vector3(w, 0.12, w), silver.darkened(k * 0.03))
			s._voxel(p + Vector3(0, 0.53, 0), Vector3(0.28, 0.06, 0.28), Color("b8b0bc"))
			s.glow(p + Vector3(0, 0.26, -0.17), Vector3(0.09, 0.1, 0.025), Color("bd3f59"), 0.35, 0.2, 0.25)
		s.glow_point(shelf + Vector3.UP * 0.3)


func _tasting_table(at: Vector3) -> void:
	for x in [-1.05, 1.05]:
		for z in [-0.35, 0.35]:
			s._voxel(at + Vector3(x, 0.45, z), Vector3(0.15, 0.9, 0.15), CELLAR_OAK.darkened(0.15))
	for z in 5:
		s._voxel(at + Vector3(0, 0.96, (z - 2) * 0.2), Vector3(2.6, 0.15, 0.18), CELLAR_OAK.lightened(0.03 * (z % 2)))
	for x in [-0.9, -0.45, 0.45, 0.9]:
		var p := at + Vector3(x, 1.04, -0.2 if x < 0 else 0.2)
		s._voxel(p + Vector3.UP * 0.025, Vector3(0.18, 0.05, 0.18), Color("aaa4b2"))
		s._voxel(p + Vector3.UP * 0.13, Vector3(0.045, 0.18, 0.045), Color("aaa4b2"))
		s._voxel(p + Vector3.UP * 0.26, Vector3(0.19, 0.14, 0.19), Color("c4bcc6"))
		s._voxel(p + Vector3.UP * 0.335, Vector3(0.14, 0.015, 0.14), BLACK_WINE)
	_stack(at + Vector3.UP * 1.04, 3, 0.12, 0.08, CELLAR_IRON)
	s._voxel(at + Vector3(0, 1.4, 0), Vector3(0.7, 0.06, 0.07), CELLAR_IRON)
	for x in [-0.32, 0.0, 0.32]:
		_candle(at + Vector3(x, 1.44, 0), 5 if x == 0 else 3)
	s.glow_point(at + Vector3.UP * 1.8)


func _broken_wine(at: Vector3) -> void:
	_wine_pool(at, 1.1)
	for k in 11:
		var p := at + _jit(0.85) + Vector3.UP * 0.1
		s._voxel(p, Vector3(0.08, 0.1 + (k % 3) * 0.04, 0.18), Color("244c3e") if k % 2 else Color("44304e"))
		if k % 3 == 0:
			s.glow(p + Vector3.UP * 0.1, Vector3(0.07, 0.025, 0.1), Color("adc9bd"), 0.3, 0.35, 0.3)
	s._voxel(at + Vector3(0.4, 0.12, 0.2), Vector3(0.35, 0.14, 0.14), Color("182c29"))
	s._voxel(at + Vector3(0.62, 0.12, 0.2), Vector3(0.16, 0.07, 0.07), Color("182c29"))


func _cellar_sconce(base: Vector3, n: Vector3, t: Vector3) -> void:
	s._voxel(base, Vector3.ONE * 0.06 + t.abs() * 0.18 + Vector3.UP * 0.35, CELLAR_IRON)
	s._voxel(base - n * 0.16, Vector3.ONE * 0.07 + n.abs() * 0.32, CELLAR_IRON)
	var cup := base - n * 0.32
	s._voxel(cup, Vector3(0.26, 0.06, 0.26), CELLAR_IRON)
	_candle(cup + Vector3.UP * 0.04, 5)
	s.glow_point(cup + Vector3.UP * 0.45)


func _cellar_pillar(at: Vector3) -> void:
	_stack(at, 13, 0.22, 0.65, Color("777181"))
	for y in [0.12, 2.9]:
		s._voxel(at + Vector3.UP * y, Vector3(0.85, 0.2, 0.85), Color("98909e"))
	_cellar_sconce(at + Vector3(0, 1.7, -0.35), Vector3.BACK, Vector3.RIGHT)


func _cellar_chandelier(at: Vector3) -> void:
	for y in 8:
		var w := 0.14 if y % 2 else 0.07
		s._voxel(at + Vector3(0, 2.65 + y * 0.18, 0), Vector3(w, 0.2, 0.21 - w), CELLAR_IRON.lightened(0.08))
	for k in 16:
		var a := k * TAU / 16.0
		var p := at + Vector3(cos(a) * 0.85, 2.25, sin(a) * 0.85)
		s._voxel(p, Vector3(0.34, 0.12, 0.34), CELLAR_IRON)
		if k % 4 == 0:
			for i in 4:
				s._voxel(at + Vector3(cos(a) * i * 0.22, 2.65 - i * 0.12, sin(a) * i * 0.22), Vector3.ONE * 0.09, CELLAR_IRON)
		if k % 2 == 0: _candle(p + Vector3.UP * 0.08, 4)
	s.glow_point(at + Vector3.UP * 2.6)


func _cellar_wall(base: Vector3, n: Vector3, t: Vector3) -> void:
	var kind := rng.randf()
	if kind < 0.25:
		var glass := Color("b53b58") if rng.randf() < 0.5 else Color("48a774")
		for y in 6:
			var w := 0.5 if y < 5 else 0.26
			var p := base + Vector3.UP * (0.4 + y * 0.22) - n * 0.04
			s.glow(p, Vector3.ONE * 0.05 + t.abs() * w + Vector3.UP * 0.2, glass.lightened(0.12 * (y % 2)), 0.7, 0.15, 0.65)
			for side in [-1.0, 1.0]:
				s._voxel(p + t * side * (w * 0.5 + 0.05), Vector3.ONE * 0.09 + Vector3.UP * 0.15, CELLAR_OAK)
			s._voxel(p - n * 0.04, Vector3.ONE * 0.04 + Vector3.UP * 0.18, CELLAR_IRON)
		s._voxel(base + Vector3.UP * 0.25, Vector3.ONE * 0.1 + t.abs() * 0.65, CELLAR_OAK)
		s.glow_point(base + Vector3.UP)
	elif kind < 0.6:
		_cellar_sconce(base + Vector3.UP * 1.2, n, t)
	else:
		for k in 3:
			var h := rng.randi_range(5, 11)
			var p := base + t * (k - 1) * 0.22 - n * 0.08
			for y in h:
				s._voxel(p + Vector3.UP * (y * 0.16 + 0.09), Vector3.ONE * 0.04 + t.abs() * (0.06 + y * 0.006) + Vector3.UP * 0.13, BLACK_WINE)
			s.glow(p - n * 0.025 + Vector3.UP * 0.08, Vector3.ONE * 0.06, Color("852b45"), 0.3, 0.15, 0.25)
		s.glow_point(base + Vector3.UP * 0.2)


# --- The Hollow Heart ---------------------------------------------------------------

const HEART_NAVY := Color("202c48")
const HEART_GOLD := Color("d5ad51")
const HEART_TEAL := Color("48d6cb")


func _heart_column(at: Vector3) -> void:
	s._voxel(at + Vector3.UP * 0.12, Vector3(1.0, 0.24, 1.0), HEART_NAVY.lightened(0.12))
	_stack(at + Vector3.UP * 0.24, 15, 0.24, 0.54, HEART_NAVY)
	for y in 12:
		for side in [-1.0, 1.0]:
			for axis in [Vector3.RIGHT, Vector3.BACK]:
				s._voxel(at + axis * side * 0.3 + Vector3.UP * (0.42 + y * 0.28), Vector3(0.12, 0.28, 0.12), HEART_NAVY.lightened(0.1))
	for y in 3:
		var w := 0.72 + y * 0.18
		s._voxel(at + Vector3.UP * (3.9 + y * 0.14), Vector3(w, 0.14, w), HEART_GOLD.darkened(0.08 * (y % 2)))


func _heart_fire(at: Vector3) -> void:
	for k in 7:
		var w := 0.3 - k * 0.033
		s.glow(at + _jit(0.09) + Vector3.UP * (k * 0.12 + 0.1), Vector3(w, 0.2, w), Color("ce244e").lerp(Color("ffe0ae"), k / 7.0), 1.0, 1.8, 0.85)
	s.glow_point(at + Vector3.UP * 0.35)


func _heart_bowl(at: Vector3) -> void:
	for y in 3:
		var w := 0.32 + y * 0.18
		s._voxel(at + Vector3.UP * y * 0.1, Vector3(w, 0.1, w), HEART_GOLD.darkened(0.12 if y == 0 else 0.0))
	s._voxel(at + Vector3.UP * 0.26, Vector3(0.52, 0.04, 0.52), Color("381b2b"))
	_heart_fire(at + Vector3.UP * 0.28)


func _heart_brazier(at: Vector3) -> void:
	s._voxel(at + Vector3.UP * 0.08, Vector3(0.65, 0.16, 0.65), HEART_GOLD.darkened(0.18))
	_stack(at + Vector3.UP * 0.16, 5, 0.18, 0.24, HEART_GOLD, 0.3)
	_heart_bowl(at + Vector3.UP * 1.1)


func _courtier_statue(at: Vector3) -> void:
	s._voxel(at + Vector3.UP * 0.22, Vector3(1.0, 0.44, 0.85), HEART_NAVY.lightened(0.12))
	s._voxel(at + Vector3.UP * 0.49, Vector3(1.08, 0.1, 0.93), HEART_GOLD.darkened(0.15))
	_stack(at + Vector3.UP * 0.54, 7, 0.2, 0.65, HEART_NAVY, 0.5)
	s._voxel(at + Vector3(0, 2.12, 0), Vector3(0.35, 0.4, 0.32), HEART_NAVY.lightened(0.15))
	for side in [-1.0, 1.0]:
		s._voxel(at + Vector3(side * 0.4, 1.52, 0), Vector3(0.16, 0.8, 0.2), HEART_NAVY.lightened(0.06))
		for k in 4:
			s._voxel(at + Vector3(side * (0.22 + sin(k * 0.6) * 0.18), 2.3 + k * 0.14, 0.05 + k * 0.025), Vector3.ONE * (0.15 - k * 0.025), HEART_GOLD)
		s._voxel(at + Vector3(side * 0.09, 2.15, -0.17), Vector3(0.06, 0.035, 0.025), HEART_GOLD)
	s._voxel(at + Vector3(0, 1.7, -0.25), Vector3(0.2, 0.08, 0.06), HEART_GOLD)


func _heart_urn(at: Vector3) -> void:
	_stack(at, 4, 0.2, 0.55, HEART_NAVY)
	s._voxel(at + Vector3.UP * 0.85, Vector3(0.75, 0.1, 0.75), HEART_GOLD.darkened(0.15))
	for y in 7:
		var w := 0.6 if y in [2, 3, 4] else 0.36
		s._voxel(at + Vector3.UP * (1.0 + y * 0.14), Vector3(w, 0.14, w), HEART_GOLD.lightened(0.06 * (y % 2)))
	for side in [-1.0, 1.0]:
		for y in 3:
			s._voxel(at + Vector3(side * 0.4, 1.35 + y * 0.13, 0), Vector3(0.09, 0.14, 0.1), HEART_GOLD)
	s._voxel(at + Vector3.UP * 1.98, Vector3(0.46, 0.08, 0.46), HEART_GOLD)
	s._voxel(at + Vector3.UP * 2.08, Vector3.ONE * 0.13, HEART_GOLD.lightened(0.15))


func _fallen_column(at: Vector3) -> void:
	for k in 3:
		var p := at + Vector3((k - 1) * 0.9, 0.3, (k % 2) * 0.3)
		for x in 3:
			s._voxel(p + Vector3((x - 1) * 0.22, 0, 0), Vector3(0.22, 0.56, 0.56), HEART_NAVY.lightened(0.05 * (x % 2)))
		for side in [-1.0, 1.0]:
			s._voxel(p + Vector3(0, 0.31, side * 0.18), Vector3(0.62, 0.08, 0.08), HEART_NAVY.lightened(0.12))
	s._voxel(at + Vector3(1.0, 0.15, -0.6), Vector3(0.8, 0.28, 0.7), HEART_GOLD.darkened(0.1))
	for k in 5:
		s._voxel(at + _jit(1.1) + Vector3.UP * 0.08, Vector3(0.18, 0.16, 0.22), HEART_NAVY.lightened(0.08))


func _teal_shard(at: Vector3) -> void:
	for y in 11:
		var p := at + Vector3(0, y * 0.22 + 0.12, y * 0.045)
		var width := 3 if y < 7 else 2 if y < 9 else 1
		for x in width:
			s.glow(p + Vector3((x - 1) * 0.2, 0, 0), Vector3(0.18, 0.21, 0.07), Color("dbfff4") if (x + y) % 5 == 0 else HEART_TEAL, 0.7, 0.18, 0.7)
		s._voxel(p + Vector3(-0.34, 0, 0), Vector3(0.08, 0.22, 0.1), HEART_GOLD)
		if y % 3 == 0:
			s._voxel(p + Vector3(-0.1, 0, -0.05), Vector3(width * 0.2, 0.035, 0.035), HEART_GOLD.darkened(0.12))
	s.glow_point(at + Vector3.UP * 1.2)


func _heart_lamp(at: Vector3) -> void:
	s._voxel(at + Vector3.UP * 0.1, Vector3(0.65, 0.2, 0.65), HEART_GOLD.darkened(0.12))
	_stack(at + Vector3.UP * 0.2, 12, 0.2, 0.14, HEART_GOLD)
	for y in [0.4, 1.6, 2.5]:
		s._voxel(at + Vector3.UP * y, Vector3(0.28, 0.08, 0.28), HEART_GOLD.lightened(0.12))
	_heart_bowl(at + Vector3.UP * 2.65)


func _heart_wall(base: Vector3, n: Vector3, t: Vector3) -> void:
	var roll := rng.randf()
	if roll < 0.3:
		_heart_banner(base, n, t)
		return
	if roll < 0.75:
		for y in 11:
			var width := 3 if y < 9 else 1
			var p := base + Vector3.UP * (0.35 + y * 0.26) - n * 0.06
			for x in width:
				var pane := p + t * (x - (width - 1) * 0.5) * 0.22
				s.glow(pane, Vector3.ONE * 0.04 + t.abs() * 0.16 + Vector3.UP * 0.2, Color("e2fff9") if x == 1 and y % 3 == 1 else HEART_TEAL, 0.8, 0.15, 0.8)
			for side in [-1.0, 1.0]:
				s._voxel(p + t * side * (width * 0.11 + 0.04), Vector3.ONE * 0.08 + Vector3.UP * 0.18, HEART_GOLD)
			if y in [0, 3, 6, 8, 10]:
				s._voxel(p - n * 0.04, Vector3.ONE * 0.06 + t.abs() * width * 0.22, HEART_GOLD)
		s.glow_point(base + Vector3.UP * 1.7)
	else:
		var front := base - n * 0.13
		s._voxel(base + Vector3.UP * 2.8, Vector3.ONE * 0.08 + t.abs() * 0.85, HEART_GOLD)
		for y in 10:
			var w := 0.62 if y < 8 else 0.62 - (y - 7) * 0.18
			s._voxel(base + Vector3.UP * (2.65 - y * 0.2) - n * 0.06, Vector3.ONE * 0.04 + t.abs() * w + Vector3.UP * 0.18, HEART_NAVY.lightened(0.04 * (y % 2)))
		# An open palm: wrist, palm, four upright fingers and an outstretched thumb.
		s._voxel(front + Vector3.UP * 1.25, Vector3.ONE * 0.025 + t.abs() * 0.09 + Vector3.UP * 0.22, HEART_GOLD)
		s._voxel(front + Vector3.UP * 1.52, Vector3.ONE * 0.025 + t.abs() * 0.25 + Vector3.UP * 0.28, HEART_GOLD)
		for k in 4:
			var h := 0.22 if k in [0, 3] else 0.3
			s._voxel(front + t * (k - 1.5) * 0.078 + Vector3.UP * (1.68 + h * 0.5), Vector3.ONE * 0.018 + t.abs() * 0.035 + Vector3.UP * h, HEART_GOLD)
		s._voxel(front - t * 0.2 + Vector3.UP * 1.55, Vector3.ONE * 0.025 + t.abs() * 0.1 + Vector3.UP * 0.1, HEART_GOLD)


## A royal banner: crimson cloth with a gold border and crown, hung from a gold
## rod, a warm sconce burning either side.
func _heart_banner(base: Vector3, n: Vector3, t: Vector3) -> void:
	var red := Color("8e1f24")
	var front := base - n * 0.08
	s._voxel(front + Vector3.UP * 3.65, Vector3.ONE * 0.1 + t.abs() * 1.0, HEART_GOLD)
	for side: float in [-1.0, 1.0]:
		s._voxel(front + Vector3.UP * 3.65 + t * side * 0.55, Vector3.ONE * 0.16, HEART_GOLD.lightened(0.15))
	for y in 12:
		var w := 0.8 if y < 10 else 0.8 - (y - 9) * 0.26
		var at := front + Vector3.UP * (3.5 - y * 0.2)
		s._voxel(at, Vector3.ONE * 0.05 + t.abs() * w + Vector3.UP * 0.2, red.darkened(0.06 * (y % 2)))
		if y < 10:
			for side in [-1.0, 1.0]:
				s._voxel(at + t * side * (w * 0.5 - 0.04) - n * 0.02, Vector3.ONE * 0.06 + Vector3.UP * 0.2, HEART_GOLD)
	# The crown: a band and three points.
	var crown := front - n * 0.04 + Vector3.UP * 2.75
	s._voxel(crown, Vector3.ONE * 0.04 + t.abs() * 0.36 + Vector3.UP * 0.08, HEART_GOLD)
	for k in 3:
		s._voxel(crown + t * (k - 1) * 0.15 + Vector3.UP * (0.12 if k != 1 else 0.17), Vector3.ONE * 0.04 + t.abs() * 0.04 + Vector3.UP * (0.1 if k != 1 else 0.18), HEART_GOLD)
	for side in [-1.0, 1.0]:
		var sconce: Vector3 = base - n * 0.12 + t * side * 1.05 + Vector3.UP * 1.9
		s._voxel(sconce, Vector3(0.14, 0.3, 0.14), HEART_GOLD.darkened(0.2))
		s.glow(sconce + Vector3.UP * 0.24, Vector3.ONE * 0.12, Color("ffb050"), 1.4, 0.2, 1.0)
	s.glow_point(base - n * 0.5 + Vector3.UP * 2.0)


# --- The Starless Sepulchre -----------------------------------------------------------

const GOLD := Color("ffc24a")


func _floating_pillar(at: Vector3) -> void:
	var lift := rng.randf_range(0.3, 1.0)
	var tilt := rng.randf_range(-0.15, 0.15)
	for y in 14:
		var p := at + Vector3(tilt * y * 0.2, lift + y * 0.25 + 0.125, 0)
		if y in [4, 9]:
			s.glow(p, Vector3(0.7, 0.06, 0.7), GOLD, 1.0, 0.12, 0.6)
		else:
			s._voxel(p, Vector3(0.62, 0.25, 0.62), Color("18161e").lightened(0.04 * (y % 2)))
	s.glow_point(at + Vector3.UP * 2.0)


func _star_cluster(at: Vector3) -> void:
	for k in 14:
		var p := at + _jit(1.2) + Vector3.UP * rng.randf_range(0.4, 3.0)
		s.glow(p, Vector3.ONE * rng.randf_range(0.04, 0.1), Color("ffffff") if k % 3 else Color("fff0b0"), 1.0, rng.randf_range(0.3, 1.2), 0.5)
	s.glow_point(at + Vector3.UP * 1.5)


func _mended_statue(at: Vector3) -> void:
	var porcelain := Color("e8e4f0")
	_stack(at, 6, 0.22, 0.6, porcelain, 0.3)
	_blob(at + Vector3(0.3, 0.25, 0.5), 0.3, 0.1, porcelain)  # its fallen head
	for y in 6:
		s.glow(at + Vector3(sin(y * 1.3) * 0.2, y * 0.22 + 0.11, -0.31), Vector3(0.04, 0.22, 0.04), GOLD, 1.0, 0.1, 0.6)


func _void_crystal(at: Vector3) -> void:
	for k in 3:
		var p := at + _jit(0.6)
		var h := rng.randi_range(6, 12)
		for y in h:
			var w := 0.4 * (1.0 - float(y) / h) + 0.08
			s.glow(p + Vector3(0, y * 0.2 + 0.1, 0), Vector3(w, 0.2, w), Color("2a1a48").lerp(Color("8a7aff"), float(y) / h), 0.6, 0.2, 0.4)
		s.glow_point(p + Vector3.UP)


func _halo_piece(at: Vector3) -> void:
	var start := rng.randf() * TAU
	for i in 10:
		var a := start + i * 0.18
		s.glow(at + Vector3(cos(a) * 1.2, 0.15 + sin(a) * 0.1 + 0.2, sin(a) * 1.2), Vector3(0.24, 0.18, 0.24), GOLD, 0.8, 0.2, 0.6)


func _star_brazier(at: Vector3) -> void:
	var lift := Vector3.UP * 1.6
	_blob(at + lift, 0.3, 0.1, Color("fff6d8"), 1.0, 0.3, 1.0)
	for k in 6:
		var a := k * TAU / 6.0
		s._voxel(at + lift + Vector3(cos(a) * 0.5, -0.35, sin(a) * 0.5), Vector3(0.12, 0.12, 0.12), Color("18161e"))
	s.glow_point(at + lift)


func _gold_seam(base: Vector3, n: Vector3, t: Vector3) -> void:
	var h := rng.randi_range(8, 22)
	var x := 0.0
	for k in h:
		x += rng.randf_range(-0.12, 0.12)
		s.glow(base + Vector3.UP * (k * 0.12 + 0.06) + t * x + n * 0.06, Vector3(0.06, 0.13, 0.04) + n.abs() * 0.04, GOLD, 1.0, 0.1, 0.5)
	for k in 3:
		s.glow(base + Vector3.UP * rng.randf_range(0.5, 3.0) + t * rng.randf_range(-0.4, 0.4) - n * 0.1, Vector3.ONE * 0.05, Color("ffffff"), 1.0, 1.0, 0.3)
	s.glow_point(base + Vector3.UP * h * 0.06)


# --- Nocturne ---------------------------------------------------------------------

const MOON_TIMBER := Color("493b45")
const MOON_SILVER := Color("b7bdcf")
const MOON_BLUE := Color("b5e5ff")
const MOON_AMBER := Color("ffcb83")


func _paper_lantern(at: Vector3, blue := false) -> void:
	for y in 4:
		var w := 0.38 if y in [1, 2] else 0.28
		s.glow(at + Vector3.UP * (y * 0.125 - 0.1875), Vector3(w, 0.125, w), MOON_BLUE if blue else MOON_AMBER, 0.8, 0.22, 0.75)
	for y in [-0.27, 0.27]:
		s._voxel(at + Vector3.UP * y, Vector3(0.3, 0.05, 0.3), MOON_TIMBER)
	s._voxel(at - Vector3.UP * 0.38, Vector3(0.06, 0.18, 0.06), MOON_SILVER)


func _cottage_front(at: Vector3) -> void:
	# Shallow facades stay within a corner prop's footprint.
	for x in 11:
		s._voxel(at + Vector3((x - 5) * 0.25, 1.25, 0.15), Vector3(0.25, 2.5, 0.25), Color("847c92").darkened(0.04 * (x % 3)))
	for x in [-1.25, 0.0, 1.25]:
		s._voxel(at + Vector3(x, 1.25, -0.025), Vector3(0.16, 2.5, 0.14), MOON_TIMBER)
	for y in [0.125, 1.25, 2.5]:
		s._voxel(at + Vector3(0, y, -0.04), Vector3(2.75, 0.15, 0.16), MOON_TIMBER)
	for y in 5:
		s._voxel(at + Vector3(0, 2.625 + y * 0.125, 0.1), Vector3(3.0 - y * 0.5, 0.125, 0.75), Color("34334f").lightened(y * 0.025))
	for side in [-1.0, 1.0]:
		var p := at + Vector3(side * 0.65, 1.6, -0.15)
		s.glow(p, Vector3(0.5, 0.65, 0.06), MOON_AMBER, 0.5, 0.12, 0.8)
		for x in [-0.2, 0.2]:
			s._voxel(p + Vector3(x, 0, -0.05), Vector3(0.15, 0.75, 0.08), MOON_TIMBER)
		s._voxel(p + Vector3(0, 0, -0.06), Vector3(0.06, 0.65, 0.08), MOON_TIMBER)
	s.glow_point(at + Vector3.UP * 1.6)


func _lantern_string(at: Vector3) -> void:
	for side in [-1.0, 1.0]:
		_stack(at + Vector3(side * 1.25, 0, 0), 12, 0.25, 0.125, MOON_TIMBER)
	for k in 11:
		var p := at + Vector3((k - 5) * 0.25, 2.75 + absf(k - 5) * 0.05, 0)
		s._voxel(p, Vector3(0.26, 0.04, 0.04), MOON_TIMBER)
		if k % 2 == 1: _paper_lantern(p - Vector3.UP * 0.35, k % 4 == 1)
	s.glow_point(at + Vector3.UP * 2.5)


func _moon_well(at: Vector3) -> void:
	for k in 12:
		var a := TAU * k / 12.0
		for y in 3:
			s._voxel(at + Vector3(cos(a) * 0.65, y * 0.25 + 0.125, sin(a) * 0.65), Vector3(0.35, 0.25, 0.35), MOON_SILVER.darkened(0.08 * (k % 2)))
	s.glow(at + Vector3.UP * 0.15, Vector3(0.9, 0.04, 0.9), Color("657ab5"), 0.45, 0.15, 0.65)
	for side in [-1.0, 1.0]:
		_stack(at + Vector3(side * 0.8, 0, 0), 9, 0.25, 0.125, MOON_TIMBER)
	s._voxel(at + Vector3.UP * 2.25, Vector3(1.9, 0.16, 0.25), MOON_TIMBER)
	s._voxel(at + Vector3.UP * 1.6, Vector3(0.04, 1.2, 0.04), Color("af936e"))
	s.glow_point(at + Vector3.UP * 0.3)


func _village_cart(at: Vector3) -> void:
	for x in 7:
		s._voxel(at + Vector3((x - 3) * 0.25, 0.7, 0), Vector3(0.23, 0.16, 1.0), MOON_TIMBER.lightened(0.1 * (x % 2)))
	for z in [-0.5, 0.5]:
		for y in 2:
			s._voxel(at + Vector3(0, 0.9 + y * 0.25, z), Vector3(1.75, 0.2, 0.12), MOON_TIMBER)
		for k in 8:
			var a := TAU * k / 8.0
			s._voxel(at + Vector3(cos(a) * 0.4, 0.45 + sin(a) * 0.4, z * 1.3), Vector3(0.2, 0.2, 0.12), MOON_TIMBER.darkened(0.25))
		s._voxel(at + Vector3(0, 0.45, z * 1.3), Vector3(0.75, 0.1, 0.14), MOON_SILVER)
	s._voxel(at + Vector3(1.2, 0.6, 0), Vector3(1.0, 0.12, 0.12), MOON_TIMBER)
	_paper_lantern(at + Vector3(0.3, 1.1, 0), false)
	s.glow_point(at + Vector3.UP)


func _moon_graves(at: Vector3) -> void:
	for k in 3:
		var p := at + Vector3((k - 1) * 0.75, 0, (k % 2) * 0.5)
		_stack(p, 3 + k % 2, 0.25, 0.45, MOON_SILVER)
		s._voxel(p + Vector3(0, 0.9 + (k % 2) * 0.25, 0), Vector3(0.25, 0.25, 0.4), MOON_SILVER)
		s.glow(p + Vector3(0, 0.55, -0.24), Vector3(0.08, 0.25, 0.025), MOON_BLUE, 0.5, 0.12, 0.4)
	s.glow_point(at + Vector3.UP * 0.5)


func _paper_lanterns(at: Vector3) -> void:
	for k in 3:
		var p := at + Vector3((k - 1) * 0.6, 0.6 + (k % 2) * 0.4, (k % 2) * 0.35)
		_stack(Vector3(p.x, at.y, p.z), 2 + (k % 2) * 2, 0.25, 0.08, MOON_TIMBER)
		_paper_lantern(p, k == 1)
	s.glow_point(at + Vector3.UP * 0.7)


func _moon_lamp(at: Vector3) -> void:
	_stack(at, 11, 0.25, 0.125, MOON_TIMBER)
	s._voxel(at + Vector3.UP * 2.75, Vector3(1.0, 0.12, 0.12), MOON_TIMBER)
	for side in [-1.0, 1.0]:
		_paper_lantern(at + Vector3(side * 0.45, 2.35, 0), side > 0)
	s.glow_point(at + Vector3.UP * 2.3)


func _village_wall(base: Vector3, n: Vector3, t: Vector3) -> void:
	for y in 6:
		var p := base + Vector3.UP * (y * 0.25 + 0.25) + t * sin(y * 0.8) * 0.2 - n * 0.1
		s._voxel(p, Vector3.ONE * 0.1 + Vector3.UP * 0.2, Color("3c5965"))
		s._voxel(p + t * (0.15 if y % 2 else -0.15) - n * 0.05, Vector3.ONE * 0.15 + t.abs() * 0.1, Color("687e86"))
	var window := base + Vector3.UP * 2.0 - n * 0.12
	s.glow(window, Vector3.ONE * 0.05 + t.abs() * 0.6 + Vector3.UP * 0.7, MOON_AMBER, 0.4, 0.1, 0.8)
	for k in [-1.0, 0.0, 1.0]:
		s._voxel(window + t * k * 0.3 - n * 0.06, Vector3.ONE * 0.08 + t.abs() * 0.14 + Vector3.UP * 0.8, MOON_TIMBER)
	for y in [-0.4, 0.4]:
		s._voxel(window + Vector3.UP * y - n * 0.06, Vector3.ONE * 0.08 + t.abs() * 0.8, MOON_TIMBER)
	s.glow_point(window)


# --- The Pyre ----------------------------------------------------------------

const MANOR_WOOD := Color("36252b")
const HARVEST_GOLD := Color("bd8745")
const HARVEST_RED := Color("8d263c")


func _wicker_idol(at: Vector3) -> void:
	for y in 9:
		var w := 0.9 - y * 0.065
		for side in [-1.0, 1.0]:
			s._voxel(at + Vector3(side * w * 0.5, y * 0.25 + 0.125, 0), Vector3(0.1, 0.25, 0.4), HARVEST_GOLD.darkened(0.15 * (y % 2)))
		if y % 2 == 0: s._voxel(at + Vector3.UP * (y * 0.25 + 0.125), Vector3(w, 0.08, 0.5), HARVEST_GOLD)
	s._voxel(at + Vector3.UP * 1.25, Vector3(0.75, 0.8, 0.06), HARVEST_RED)
	for side in [-1.0, 1.0]:
		for k in 4:
			s._voxel(at + Vector3(side * (0.4 + k * 0.2), 1.6 + k * 0.125, 0), Vector3(0.25, 0.12, 0.12), HARVEST_GOLD)
		s.glow(at + Vector3(side * 0.1, 2.05, -0.24), Vector3.ONE * 0.07, MOON_AMBER, 0.7, 0.2, 0.6)
	s.glow_point(at + Vector3.UP * 2.0)


func _harvest_candles(at: Vector3) -> void:
	s._voxel(at + Vector3.UP * 0.125, Vector3(0.75, 0.25, 0.75), MANOR_WOOD)
	_stack(at + Vector3.UP * 0.25, 5, 0.25, 0.16, HARVEST_GOLD)
	s._voxel(at + Vector3.UP * 1.5, Vector3(1.3, 0.1, 0.25), HARVEST_GOLD)
	for k in 5: _candle(at + Vector3((k - 2) * 0.25, 1.55, 0), 3 + k % 3)
	s.glow_point(at + Vector3.UP * 1.8)


func _banquet_table(at: Vector3) -> void:
	for x in [-1.0, 1.0]:
		for z in [-0.4, 0.4]:
			s._voxel(at + Vector3(x, 0.5, z), Vector3(0.15, 1.0, 0.15), MANOR_WOOD)
	for z in 5:
		s._voxel(at + Vector3(0, 1.0, (z - 2) * 0.25), Vector3(2.5, 0.15, 0.23), MANOR_WOOD.lightened(0.05 * (z % 2)))
	s._voxel(at + Vector3.UP * 1.1, Vector3(0.5, 0.06, 1.3), HARVEST_RED)
	for x in [-0.8, 0.8]:
		s._voxel(at + Vector3(x, 1.12, 0), Vector3(0.4, 0.06, 0.4), HARVEST_GOLD)
		for k in 3:
			s._voxel(at + Vector3(x + (k - 1) * 0.1, 1.22, 0), Vector3.ONE * 0.14, Color("cf7536"))
	_candle(at + Vector3.UP * 1.14, 4)
	s.glow_point(at + Vector3.UP * 1.5)


func _straw_pile(at: Vector3) -> void:
	for k in 24:
		var p := at + _jit(0.9)
		s._voxel(p + Vector3.UP * (0.08 + (k % 3) * 0.1), Vector3(0.5, 0.06, 0.1) if k % 2 else Vector3(0.1, 0.06, 0.5), HARVEST_GOLD.lightened(0.08 * (k % 3)))
	for k in 3:
		var p := at + Vector3((k - 1) * 0.4, 0.35, 0.1)
		s._voxel(p, Vector3(0.3, 0.35, 0.3), Color("c3662e"))
		s._voxel(p + Vector3.UP * 0.23, Vector3(0.08, 0.12, 0.08), MANOR_WOOD)


func _manor_portrait(at: Vector3) -> void:
	for side in [-1.0, 1.0]:
		s._voxel(at + Vector3(side * 0.65, 1.5, 0), Vector3(0.15, 2.0, 0.2), HARVEST_GOLD)
	for y in [0.5, 2.5]:
		s._voxel(at + Vector3(0, y, 0), Vector3(1.45, 0.15, 0.2), HARVEST_GOLD)
	s._voxel(at + Vector3(0, 1.5, 0.05), Vector3(1.15, 1.85, 0.12), MANOR_WOOD)
	_stack(at + Vector3(0, 0.65, -0.05), 5, 0.25, 0.7, HARVEST_RED, 0.45)
	s._voxel(at + Vector3(0, 2.0, -0.1), Vector3(0.35, 0.45, 0.1), HARVEST_GOLD)
	for side in [-1.0, 1.0]:
		s.glow(at + Vector3(side * 0.1, 2.05, -0.17), Vector3.ONE * 0.04, MOON_AMBER, 0.6, 0.1, 0.5)
	s.glow_point(at + Vector3.UP * 2.0)


func _harvest_altar(at: Vector3) -> void:
	s._voxel(at + Vector3.UP * 0.025, Vector3(2.0, 0.05, 1.75), HARVEST_RED)
	_stack(at, 3, 0.25, 1.0, MANOR_WOOD)
	s._voxel(at + Vector3.UP * 0.8, Vector3(1.5, 0.15, 1.0), MANOR_WOOD.lightened(0.15))
	s._voxel(at + Vector3(0, 0.9, -0.55), Vector3(0.5, 0.9, 0.06), HARVEST_RED)
	for x in [-0.55, 0.55]: _candle(at + Vector3(x, 0.9, 0), 5)
	for k in 5:
		s._voxel(at + Vector3((k - 2) * 0.1, 1.05 + absf(k - 2) * 0.08, 0), Vector3(0.05, 0.35, 0.05), HARVEST_GOLD)
	s.glow_point(at + Vector3.UP * 1.1)


func _harvest_lamp(at: Vector3) -> void:
	_harvest_candles(at)
	for side in [-1.0, 1.0]:
		s._voxel(at + Vector3(side * 0.5, 1.35, 0), Vector3(0.25, 0.6, 0.06), HARVEST_RED)


func _manor_wall(base: Vector3, n: Vector3, t: Vector3) -> void:
	for k in 5:
		s._voxel(base + t * (k - 2) * 0.2 + Vector3.UP * 0.6 - n * 0.05, Vector3.ONE * 0.08 + t.abs() * 0.12 + Vector3.UP * 1.1, MANOR_WOOD.lightened(0.04 * (k % 2)))
	for y in [0.1, 1.2]:
		s._voxel(base + Vector3.UP * y - n * 0.12, Vector3.ONE * 0.1 + t.abs() * 1.1, HARVEST_GOLD.darkened(0.35))
	var shelf := base + Vector3.UP * 1.3 - n * 0.25
	s._voxel(shelf, Vector3.ONE * 0.15 + t.abs() * 0.8, MANOR_WOOD)
	for k in 3: _candle(shelf + t * (k - 1) * 0.3 + Vector3.UP * 0.1, 3 + k)
	s.glow_point(shelf + Vector3.UP * 0.4)


# --- The Fracture -------------------------------------------------------------

const THRONE_SLATE := Color("414356")
const THRONE_VIOLET := Color("a586ed")
const THRONE_ICE := Color("92dfff")


func _slate_pillar(at: Vector3) -> void:
	s._voxel(at + Vector3.UP * 0.125, Vector3(1.0, 0.25, 1.0), THRONE_SLATE.lightened(0.12))
	var h := rng.randi_range(8, 13)
	_stack(at + Vector3.UP * 0.25, h, 0.25, 0.6, THRONE_SLATE)
	for k in 3:
		s._voxel(at + Vector3((k - 1) * 0.2, h * 0.25 + 0.35 + (k % 2) * 0.25, 0), Vector3(0.2, 0.25, 0.6), THRONE_SLATE.lightened(0.08))
	for k in 4:
		s._voxel(at + _jit(0.9) + Vector3.UP * 0.125, Vector3(0.35, 0.25, 0.3), THRONE_SLATE)


func _throne_crystals(at: Vector3) -> void:
	for k in 5:
		var p := at + Vector3((k - 2) * 0.3, 0, (k % 2) * 0.35)
		var h := 4 + (k * 3) % 7
		for y in h:
			var w := 0.25 if y < h - 2 else 0.125
			s.glow(p + Vector3(y * 0.025 * (k - 2), y * 0.25 + 0.125, 0), Vector3(w, 0.25, w), THRONE_ICE if k % 2 else THRONE_VIOLET, 0.7, 0.18, 0.65)
	s.glow_point(at + Vector3.UP)


func _ruined_effigy(at: Vector3, stone: Color, accent: Color) -> void:
	s._voxel(at + Vector3.UP * 0.125, Vector3(1.0, 0.25, 0.85), stone.darkened(0.12))
	_stack(at + Vector3.UP * 0.25, 4, 0.25, 0.6, stone, 0.25)
	s._voxel(at + Vector3(0.65, 0.3, -0.4), Vector3(0.4, 0.5, 0.4), stone.lightened(0.12))
	s._voxel(at + Vector3(0.65, 0.35, -0.62), Vector3(0.3, 0.1, 0.04), accent)
	s._voxel(at + Vector3(-0.6, 0.15, 0.3), Vector3(0.8, 0.25, 0.25), stone)
	s._voxel(at + Vector3(0.3, 0.9, 0), Vector3(0.25, 0.5, 0.3), stone)


func _slate_statue(at: Vector3) -> void:
	_ruined_effigy(at, THRONE_SLATE, THRONE_VIOLET)


func _broken_banner(at: Vector3) -> void:
	_stack(at, 12, 0.25, 0.1, THRONE_SLATE.lightened(0.25))
	s._voxel(at + Vector3(0.3, 2.9, 0), Vector3(1.0, 0.1, 0.1), THRONE_SLATE)
	for x in 4:
		for y in 7 - x % 3:
			s._voxel(at + Vector3(0.125 + x * 0.25, 2.7 - y * 0.25, 0), Vector3(0.25, 0.25, 0.06), Color("4d3c70").lightened(0.04 * (x % 2)))
	s._voxel(at + Vector3(0.5, 2.2, -0.05), Vector3(0.1, 0.5, 0.04), THRONE_ICE)


func _chained_brazier(at: Vector3) -> void:
	for side in [-1.0, 1.0]:
		_stack(at + Vector3(side * 0.6, 0, 0), 11, 0.25, 0.125, THRONE_SLATE)
		for y in 6:
			s._voxel(at + Vector3(side * 0.35, 1.4 + y * 0.2, 0), Vector3(0.08, 0.16, 0.08) if y % 2 else Vector3(0.16, 0.08, 0.08), Color("8894aa"))
	s._voxel(at + Vector3.UP * 2.6, Vector3(1.4, 0.15, 0.25), THRONE_SLATE)
	for y in 3:
		s._voxel(at + Vector3.UP * (1.1 + y * 0.125), Vector3(0.4 + y * 0.2, 0.125, 0.4 + y * 0.2), THRONE_SLATE)
	for k in 5:
		s.glow(at + Vector3((k - 2) * 0.12, 1.6 + (k % 3) * 0.15, 0), Vector3(0.125, 0.35, 0.125), THRONE_ICE if k % 2 else THRONE_VIOLET, 1.0, 0.6, 0.65)
	s.glow_point(at + Vector3.UP * 1.7)


func _shattered_throne(at: Vector3) -> void:
	s._voxel(at + Vector3.UP * 0.125, Vector3(2.0, 0.25, 1.5), THRONE_SLATE)
	s._voxel(at + Vector3.UP * 0.65, Vector3(1.0, 0.25, 1.0), THRONE_SLATE.lightened(0.1))
	for side in [-1.0, 1.0]:
		_stack(at + Vector3(side * 0.65, 0.25, 0), 4, 0.25, 0.25, THRONE_SLATE)
		_stack(at + Vector3(side * 0.35, 0.75, 0.4), 4 + (2 if side < 0 else 0), 0.25, 0.35, THRONE_SLATE)
	for k in 5:
		s.glow(at + Vector3((k % 2) * 0.125, 0.9 + k * 0.25, 0.19), Vector3(0.125, 0.25, 0.08), THRONE_VIOLET, 0.6, 0.14, 0.5)
	s.glow_point(at + Vector3.UP * 1.5)


func _throne_lamp(at: Vector3) -> void:
	_chained_brazier(at)


func _slate_wall(base: Vector3, n: Vector3, t: Vector3) -> void:
	for k in 3:
		var p := base + t * (k - 1) * 0.25 - n * 0.15
		var h := 4 + k * 2
		for y in h:
			s.glow(p + Vector3.UP * (0.125 + y * 0.25) - n * y * 0.035, Vector3.ONE * (0.125 if y >= h - 2 else 0.25), THRONE_ICE if k % 2 else THRONE_VIOLET, 0.65, 0.16, 0.6)
	s.glow_point(base + Vector3.UP)


# --- Drowned Sun ----------------------------------------------------------

const LION_SAND := Color("c3a16c")
const LION_GOLD := Color("e5bd5c")
const LION_WATER := Color("39bcb9")
const LION_LAPIS := Color("304d88")


func _sandstone_column(at: Vector3) -> void:
	for y in 15:
		var w := 1.0 if y in [0, 13, 14] else 0.6
		s._voxel(at + Vector3.UP * (y * 0.25 + 0.125), Vector3(w, 0.25, w), LION_GOLD if y == 13 else LION_SAND.darkened(0.06 * (y % 3)))
	for side in [-1.0, 1.0]:
		s._voxel(at + Vector3(side * 0.22, 1.85, -0.32), Vector3(0.1, 2.8, 0.06), LION_SAND.lightened(0.15))
	s._voxel(at + Vector3(0, 0.5, -0.32), Vector3(0.3, 0.5, 0.05), LION_LAPIS)


func _lion_statue(at: Vector3) -> void:
	s._voxel(at + Vector3.UP * 0.125, Vector3(1.25, 0.25, 1.75), LION_SAND)
	s._voxel(at + Vector3(0, 0.65, 0.25), Vector3(0.65, 0.8, 1.0), LION_GOLD)
	for side in [-1.0, 1.0]:
		s._voxel(at + Vector3(side * 0.38, 0.4, -0.45), Vector3(0.3, 0.3, 0.7), LION_GOLD)
		s._voxel(at + Vector3(side * 0.32, 0.7, -0.3), Vector3(0.25, 0.6, 0.25), LION_GOLD)
	for y in 4:
		var w := 0.9 if y in [1, 2] else 0.65
		s._voxel(at + Vector3(0, 1.0 + y * 0.25, -0.25), Vector3(w, 0.25, 0.6), LION_GOLD.darkened(0.15))
	s._voxel(at + Vector3(0, 1.4, -0.6), Vector3(0.5, 0.45, 0.3), LION_GOLD.lightened(0.15))
	s._voxel(at + Vector3(0, 1.25, -0.8), Vector3(0.4, 0.15, 0.2), LION_GOLD)
	for side in [-1.0, 1.0]:
		s.glow(at + Vector3(side * 0.15, 1.5, -0.77), Vector3.ONE * 0.07, LION_WATER, 0.6, 0.1, 0.7)
	s.glow_point(at + Vector3.UP * 1.4)


func _lion_brazier(at: Vector3) -> void:
	_stack(at, 5, 0.25, 0.3, LION_GOLD, 0.2)
	for y in 3:
		var w := 0.4 + y * 0.2
		s._voxel(at + Vector3.UP * (1.25 + y * 0.125), Vector3(w, 0.125, w), LION_GOLD)
	for k in 5:
		s.glow(at + Vector3((k - 2) * 0.12, 1.7 + (k % 3) * 0.12, 0), Vector3(0.125, 0.35, 0.125), MOON_AMBER if k % 2 else Color("fff0bc"), 1.0, 1.6, 0.8)
	s.glow_point(at + Vector3.UP * 1.8)


func _turquoise_pool(at: Vector3) -> void:
	for z in range(-3, 4):
		for x in range(-4, 5):
			if Vector2(x / 4.0, z / 3.0).length() > 1.0: continue
			var edge := Vector2(x / 4.0, z / 3.0).length() > 0.7
			var p := at + Vector3(x * 0.25, 0.08 if edge else 0.04, z * 0.25)
			if edge: s._voxel(p, Vector3(0.25, 0.16, 0.25), LION_SAND)
			else: s.glow(p, Vector3(0.25, 0.04, 0.25), LION_WATER.darkened(0.08 * ((x + z) % 2)), 0.35, 0.12, 0.7)
	s.glow_point(at + Vector3.UP * 0.1)


func _sun_disc(at: Vector3) -> void:
	_stack(at, 4, 0.25, 0.25, LION_SAND)
	for y in range(-4, 5):
		for x in range(-4, 5):
			if Vector2(x, y).length() > 4.0: continue
			s._voxel(at + Vector3(x * 0.125, 1.6 + y * 0.125, 0), Vector3(0.125, 0.125, 0.15), LION_GOLD)
	for k in 8:
		var a := TAU * k / 8.0
		s._voxel(at + Vector3(cos(a) * 0.7, 1.6 + sin(a) * 0.7, 0), Vector3(0.2, 0.2, 0.125), LION_GOLD)
	s.glow(at + Vector3(0, 1.6, -0.1), Vector3(0.25, 0.25, 0.05), LION_WATER, 0.6, 0.12, 0.7)
	s.glow_point(at + Vector3.UP * 1.6)


func _lapis_urns(at: Vector3) -> void:
	for k in 3:
		var p := at + Vector3((k - 1) * 0.65, 0, (k % 2) * 0.4)
		for y in 6:
			var w := 0.5 if y in [1, 2, 3] else 0.3
			s._voxel(p + Vector3.UP * (y * 0.125 + 0.0625), Vector3(w, 0.125, w), LION_GOLD if y in [1, 4] else LION_LAPIS)
		s._voxel(p + Vector3.UP * 0.8, Vector3(0.4, 0.1, 0.4), LION_GOLD)


func _lion_lamp(at: Vector3) -> void:
	_stack(at, 4, 0.25, 0.6, LION_SAND)
	_lion_brazier(at + Vector3.UP)


func _lion_wall(base: Vector3, n: Vector3, t: Vector3) -> void:
	var p := base + Vector3.UP * 1.5 - n * 0.1
	s._voxel(p, Vector3.ONE * 0.12 + t.abs() * 0.8 + Vector3.UP * 1.4, LION_SAND.lightened(0.12))
	for y in 5:
		var glyph := p + Vector3.UP * (y - 2) * 0.25 - n * 0.09
		s.glow(glyph, Vector3.ONE * 0.04 + t.abs() * (0.25 if y % 2 else 0.45), LION_GOLD, 0.5, 0.14, 0.65)
		s.glow(glyph + t * (0.15 if y % 2 else -0.15) + Vector3.UP * 0.08, Vector3.ONE * 0.04 + Vector3.UP * 0.12, LION_GOLD, 0.5, 0.14, 0.65)
	for y in 7:
		var vine := base + t * (0.55 + sin(y * 0.8) * 0.15) + Vector3.UP * (0.25 + y * 0.25) - n * 0.16
		s._voxel(vine, Vector3.ONE * 0.1 + Vector3.UP * 0.2, Color("47675a"))
		if y % 2 == 0: s._voxel(vine - t * 0.12, Vector3.ONE * 0.16 + t.abs() * 0.12, Color("638777"))
	s.glow_point(p)


# --- The Undercroft ----------------------------------------------------------------

const VAULT_MARBLE := Color("e0dce5")
const VAULT_GOLD := Color("c7a85e")
const VAULT_VOID := Color("20152e")
const VAULT_VIOLET := Color("ab6bea")


func _marble_column(at: Vector3) -> void:
	for y in 16:
		var w := 0.95 if y in [0, 1, 14, 15] else 0.55
		s._voxel(at + Vector3.UP * (y * 0.25 + 0.125), Vector3(w, 0.25, w), VAULT_GOLD if y in [1, 14] else VAULT_MARBLE.darkened(0.04 * (y % 3)))
	for y in 8:
		s._voxel(at + Vector3(0.08 + (y % 3) * 0.06, 0.6 + y * 0.35, -0.29), Vector3(0.05, 0.35, 0.025), VAULT_GOLD)


func _floor_void(at: Vector3) -> void:
	# Surface inlays sit above the existing floor, without changing walkability.
	for k in 11:
		var p := at + Vector3((k - 5) * 0.25, 0.035, sin(k * 1.3) * 0.25)
		s._voxel(p, Vector3(0.4, 0.045, 0.4), VAULT_VOID)
		s.glow(p + Vector3.UP * 0.03, Vector3(0.25, 0.025, 0.08), VAULT_VIOLET, 0.8, 0.16, 0.55)
		if k % 3 == 0:
			s.glow(p + Vector3(0, 0.03, 0.25), Vector3(0.08, 0.025, 0.5), VAULT_VIOLET, 0.7, 0.16, 0.55)
	s.glow_point(at + Vector3.UP * 0.08)


func _vault_candles(at: Vector3) -> void:
	s._voxel(at + Vector3.UP * 0.05, Vector3(1.3, 0.1, 0.9), VAULT_VOID)
	for k in 5:
		var p := at + Vector3((k - 2) * 0.25, 0.1, (k % 2) * 0.25)
		var h := 2 + k % 3
		_stack(p, h, 0.125, 0.1, VAULT_MARBLE if k % 2 else Color("7950a1"))
		s._voxel(p + Vector3.UP * 0.06, Vector3(0.2, 0.06, 0.2), VAULT_GOLD)
		s.glow(p + Vector3.UP * (h * 0.125 + 0.08), Vector3(0.06, 0.15, 0.06), VAULT_VIOLET if k % 2 else MOON_AMBER, 0.9, 1.1, 0.7)
	s.glow_point(at + Vector3.UP * 0.6)


func _marble_statue(at: Vector3) -> void:
	_ruined_effigy(at, VAULT_MARBLE, VAULT_GOLD)
	_floor_void(at + Vector3(0, 0, 0.3))


func _vault_reliquary(at: Vector3) -> void:
	_stack(at, 3, 0.25, 0.75, VAULT_MARBLE)
	s._voxel(at + Vector3.UP * 0.8, Vector3(1.25, 0.15, 0.8), VAULT_GOLD)
	for side in [-1.0, 1.0]:
		_stack(at + Vector3(side * 0.45, 0.875, 0), 4, 0.25, 0.125, VAULT_GOLD)
	s._voxel(at + Vector3.UP * 1.9, Vector3(1.25, 0.15, 0.8), VAULT_GOLD)
	s._voxel(at + Vector3.UP * 2.05, Vector3(0.75, 0.15, 0.6), VAULT_MARBLE)
	s._voxel(at + Vector3.UP * 1.2, Vector3(0.35, 0.5, 0.35), VAULT_MARBLE)
	s.glow(at + Vector3(0, 1.4, -0.2), Vector3(0.15, 0.25, 0.04), VAULT_VIOLET, 0.7, 0.13, 0.6)
	s.glow_point(at + Vector3.UP * 1.4)


func _split_altar(at: Vector3) -> void:
	for side in [-1.0, 1.0]:
		_stack(at + Vector3(side * 0.5, 0, 0), 3, 0.25, 0.6, VAULT_MARBLE)
		s._voxel(at + Vector3(side * 0.55, 0.85, 0), Vector3(0.85, 0.2, 1.0), VAULT_MARBLE)
		s._voxel(at + Vector3(side * 0.55, 0.95, -0.48), Vector3(0.85, 0.06, 0.04), VAULT_GOLD)
	for y in 4:
		s.glow(at + Vector3((y % 2) * 0.08, 0.125 + y * 0.25, -0.2), Vector3(0.1, 0.25, 0.4), VAULT_VIOLET, 0.7, 0.13, 0.5)
	s.glow_point(at + Vector3.UP * 0.5)


func _vault_lamp(at: Vector3) -> void:
	_stack(at, 8, 0.25, 0.25, VAULT_MARBLE)
	s._voxel(at + Vector3.UP * 2.05, Vector3(1.4, 0.1, 0.8), VAULT_GOLD)
	_vault_candles(at + Vector3.UP * 2.1)


func _vault_wall(base: Vector3, n: Vector3, t: Vector3) -> void:
	for y in [0.25, 2.75]:
		s._voxel(base + Vector3.UP * y - n * 0.1, Vector3.ONE * 0.06 + t.abs() * 1.1, VAULT_GOLD)
	for y in 11:
		var p := base + Vector3.UP * (0.25 + y * 0.25) + t * sin(y * 1.4) * 0.25 - n * 0.12
		s._voxel(p, Vector3.ONE * 0.12 + Vector3.UP * 0.2, VAULT_VOID)
		s.glow(p - n * 0.08, Vector3.ONE * 0.05 + Vector3.UP * 0.2, VAULT_VIOLET, 0.7, 0.14, 0.5)
		if y % 3 == 0:
			s.glow(p + t * 0.2 - n * 0.08, Vector3.ONE * 0.05 + t.abs() * 0.35, VAULT_VIOLET, 0.65, 0.14, 0.5)
	s.glow_point(base + Vector3.UP * 1.5)



# --- The Forgotten (docs/dungeons/THE_FORGOTTEN.md): wet, grey, overcast -------------

const BARK_GREY := Color("2e2a27")
const MOSS_GREY := Color("5a6052")
const RUST := Color("6a4a3a")
const IRON := Color("3a3c40")
const TILE_GREY := Color("8a8a86")
const PUDDLE := Color("2a3036")
const REED := Color("6a6a4a")


## A dead tree, bare branches and grey moss: ringed round every room they wall it in.
func _dead_tree(at: Vector3) -> void:
	var height := rng.randi_range(18, 30)
	_stack(at, height, 0.25, rng.randf_range(0.55, 0.85), BARK_GREY, 0.45)
	for k in rng.randi_range(3, 5):
		var y := 1.0 + rng.randf_range(height * 0.45, height * 0.95) * 0.25
		var dir := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
		var reach := rng.randi_range(4, 9)
		for i in reach:
			var p := at + dir * (0.25 + i * 0.22) + Vector3.UP * (y + i * 0.09)
			s._voxel(p, Vector3.ONE * (0.2 - i * 0.012), BARK_GREY.lightened(0.04))
			if i == reach - 1 or rng.randf() < 0.18:
				for d in rng.randi_range(2, 5):  # hanging moss
					s._voxel(p - Vector3.UP * (0.15 + d * 0.15), Vector3(0.08, 0.15, 0.08), MOSS_GREY.darkened(rng.randf() * 0.2))
	for k in 4:  # roots
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 4.0 + rng.randf() * 0.6)
		for i in 4: s._voxel(at + dir * (0.4 + i * 0.22) + Vector3.UP * (1.02 + 0.05 * (3 - i)), Vector3(0.22, 0.12, 0.22), BARK_GREY)


## A rusted iron cage, its door hanging open.
func _iron_cage(at: Vector3) -> void:
	var h := 1.8
	for corner in [Vector3(-0.6, 0, -0.6), Vector3(0.6, 0, -0.6), Vector3(-0.6, 0, 0.6), Vector3(0.6, 0, 0.6)]:
		s._voxel(at + corner + Vector3.UP * (1.0 + h * 0.5), Vector3(0.1, h, 0.1), IRON)
	for x in range(-2, 3):
		for side: float in [-0.6, 0.6]:
			s._voxel(at + Vector3(x * 0.24, 1.0 + h * 0.5, side), Vector3(0.05, h, 0.05), RUST if x % 2 == 0 else IRON)
	s._voxel(at + Vector3(0, 1.0 + h, 0), Vector3(1.3, 0.1, 1.3), RUST)
	s._voxel(at + Vector3(0, 1.05, 0), Vector3(1.3, 0.1, 1.3), IRON)
	for y in 3: s._voxel(at + Vector3(0.9, 1.3 + y * 0.5, 0.35), Vector3(0.05, 0.4, 0.5), RUST)  # the door, open


## Old stone tiles showing through the mud.
func _stone_tiles(at: Vector3) -> void:
	for x in range(-3, 4):
		for z in range(-3, 4):
			if rng.randf() < 0.35 or Vector2(x, z).length() > 3.4: continue
			s._voxel(at + Vector3(x * 0.5, 1.02, z * 0.5), Vector3(0.46, 0.05, 0.46), TILE_GREY.darkened(rng.randf() * 0.25))


## A dark puddle with grey reeds.
func _puddle_reeds(at: Vector3) -> void:
	for x in range(-4, 5):
		for z in range(-3, 4):
			if Vector2(x * 0.8, z).length() > 3.2: continue
			s._voxel(at + Vector3(x * 0.25, 1.015, z * 0.25), Vector3(0.25, 0.03, 0.25), PUDDLE.lightened(rng.randf() * 0.06))
	for k in 9:
		var p := at + _jit(1.2)
		for y in rng.randi_range(3, 7): s._voxel(p + Vector3.UP * (1.05 + y * 0.12), Vector3(0.05, 0.12, 0.05), REED)


## A broken cart sunk in the mud, one wheel off.
func _broken_cart(at: Vector3) -> void:
	s._voxel(at + Vector3(0, 1.45, 0), Vector3(1.6, 0.1, 0.9), BARK_GREY.lightened(0.1))
	for side: float in [-0.45, 0.45]: s._voxel(at + Vector3(0, 1.7, side), Vector3(1.6, 0.4, 0.06), BARK_GREY.lightened(0.06))
	_blob(at + Vector3(-0.7, 1.35, 0.5), 0.36, 0.12, IRON)
	s._voxel(at + Vector3(0.9, 1.08, -0.7), Vector3(0.7, 0.12, 0.7), IRON)  # the lost wheel
	s._voxel(at + Vector3(1.2, 1.3, 0), Vector3(1.0, 0.08, 0.08), BARK_GREY)


## A crooked pole with a lantern of cold grey-white light.
func _grey_lantern(at: Vector3) -> void:
	for y in 9: s._voxel(at + Vector3(0.02 * y, 1.1 + y * 0.25, 0), Vector3(0.12, 0.25, 0.12), IRON)
	s._voxel(at + Vector3(0.35, 3.25, 0), Vector3(0.5, 0.08, 0.08), IRON)
	s.glow(at + Vector3(0.55, 2.95, 0), Vector3(0.22, 0.3, 0.22), Color("dfe6ee"), 1.4, 0.15, 0.8)


## Dead roots and twigs pushing out of the forest walls.
func _dead_roots(base: Vector3, n: Vector3, t: Vector3) -> void:
	var y := rng.randf_range(0.2, 3.5)
	for i in rng.randi_range(3, 7):
		var p := base + Vector3.UP * (y - i * 0.12) - n * (0.05 + i * 0.1) + t * sin(i * 1.3) * 0.1
		s._voxel(p, Vector3.ONE * (0.12 - i * 0.008), BARK_GREY.lightened(0.05))

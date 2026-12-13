class_name MountainCavern
extends RealmFeature
## A natural chamber under the Mother Mount, with an underground lake and
## suspended wooden routes meeting at a central platform. The surface above
## stays intact. Cavities use the same column segments in both generators;
## quarter-metre decks and rails use the existing native voxel overlay path.

const RADIUS := 345.0
const DECK := 46.0
const WATER := 24.0
const WIDTH := 6.0
const HUB_RADIUS := 16.0
var surface: SurfaceMap
var entrances: Array[Dictionary] = []
var routes: Array = []
var supports: Array[Vector3] = []
var platforms: Array[Vector3] = []
var guard_rings: Array[Dictionary] = []
var _decks := {}
var _rails := {}
var _biome: BiomeDef
var _pillars: Array[Vector2] = []


static func plan(map: SurfaceMap) -> MountainCavern:
	if not map.data.has("cavern"): return null
	var cave := MountainCavern.new()
	cave.surface = map
	cave.type = "mountain_cavern"
	cave.display_name = "The Rootwell"
	cave.bounds = Rect2i(-520, -520, 1040, 1040)
	cave.radius = 520.0
	for entry: Dictionary in map.data.cavern.entrances:
		var planned := entry.duplicate()
		# Keep the cave mouths separate from the cliff-side stone stair flights.
		planned.approach_angle = float(entry.get("approach_angle", entry.angle))
		planned.angle = float(planned.approach_angle) + 24.0
		planned.direction = Vector2.from_angle(deg_to_rad(float(planned.angle)))
		# The mouth opens in the face of the first riser (the baker finds it and
		# cuts a flat gravel yard in front of it).
		planned.portal = float(entry.get("portal", 435.0))
		var mouth: Vector2 = planned.direction * float(planned.portal)
		planned.at = [mouth.x, mouth.y]
		planned.floor = roundf(map.ground_y(mouth.x, mouth.y))
		cave.entrances.append(planned)
	cave._plan_bridges()
	return cave


func _plan_bridges() -> void:
	for i in entrances.size():
		var entry: Dictionary = entrances[i]
		var direction: Vector2 = entry.direction
		var normal := Vector2(-direction.y, direction.x)
		var bend := 1.0 if i % 2 == 0 else -1.0
		# The timber walkway starts just inside the mouth, level with the yard.
		var points: Array[Vector2] = [direction * (float(entry.portal) - 4.0),
			direction * 340.0 + normal * 12.0 * bend, direction * 210.0 + normal * 36.0 * bend,
			direction * 95.0 - normal * 18.0 * bend, direction * 14.0]
		var route: Array[Vector3] = []
		for segment in points.size() - 1:
			var a := points[segment]
			var b := points[segment + 1]
			var length := a.distance_to(b)
			var count := maxi(2, ceili(length / 1.5))
			for k in count:
				var u := float(k) / count
				var p := a.lerp(b, u)
				var y := _approach_height(p, entry)
				if segment > 0: y -= sin(PI * u) * sin(PI * u) * 1.25
				route.append(Vector3(p.x, snappedf(y, 0.25), p.y))
			var anchor_y := _approach_height(a, entry)
			platforms.append(Vector3(a.x, anchor_y, a.y))
			var exits: Array[Dictionary] = [{direction = (b - a).normalized(), at = Vector2.ZERO}]
			var incoming: Vector2 = (points[segment - 1] - a).normalized() if segment > 0 else direction
			exits.append({direction = incoming, at = Vector2.ZERO})
			guard_rings.append({center = Vector3(a.x, anchor_y, a.y), radius = 5.2, exits = exits})
		var end := points[-1]
		route.append(Vector3(end.x, DECK, end.y))
		routes.append(route)
	for pillar: Vector2 in [Vector2(-130, -110), Vector2(130, -130), Vector2(160, 95), Vector2(-170, 90), Vector2(60, 210), Vector2(-80, -220)]:
		var clear := true
		for route: Array in routes:
			for k in route.size() - 1:
				var a: Vector3 = route[k]
				var b: Vector3 = route[k + 1]
				if Geometry2D.get_closest_point_to_segment(pillar, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(pillar) < 18.0:
					clear = false
		if clear: _pillars.append(pillar)
	# More natural columns from the lake to the vault, wherever the bridges leave room.
	for cz in range(-6, 7):
		for cx in range(-6, 7):
			if SurfaceMap.hash01(cx, cz, 581) < 0.55: continue
			var pillar := Vector2(cx * 52.0 + (SurfaceMap.hash01(cx, cz, 583) - 0.5) * 30.0, cz * 52.0 + (SurfaceMap.hash01(cx, cz, 587) - 0.5) * 30.0)
			if pillar.length() > RADIUS - 40.0 or pillar.length() < HUB_RADIUS + 30.0: continue
			var clear := true
			for other in _pillars:
				if other.distance_to(pillar) < 40.0: clear = false
			for route: Array in routes:
				for k in route.size() - 1:
					var a: Vector3 = route[k]
					var b: Vector3 = route[k + 1]
					if Geometry2D.get_closest_point_to_segment(pillar, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(pillar) < 20.0:
						clear = false
			if clear: _pillars.append(pillar)
	# Decks are prepared once per map. A second realm reuses the fine columns.
	for route: Array in routes:
		for i in route.size() - 1: _bridge_segment(route[i], route[i + 1])
	# Outside, a baked gravel road leads along the foothill to each mouth
	# (bake_surface.py mount_road); the timber starts inside the mouth.
	for p in platforms: _platform(p, 5.2)
	_platform(Vector3(0, DECK, 0), HUB_RADIUS)
	var hub_exits: Array[Dictionary] = []
	for route: Array in routes:
		var end: Vector3 = route[-1]
		var before: Vector3 = route[-2]
		hub_exits.append({direction = Vector2(before.x - end.x, before.z - end.z).normalized(), at = Vector2(end.x, end.z)})
	guard_rings.append({center = Vector3(0, DECK, 0), radius = HUB_RADIUS, exits = hub_exits})
	for ring in guard_rings: _platform_rail(ring)
	if not surface.data.get("_cavern_overlays", false):
		for column: Vector2i in _decks:
			var top: int = _decks[column]
			surface._add_overlay(column, top - 1, top, SurfaceBlocks.PLANKS)
		for column: Vector2i in _rails:
			var spans: Array = _rails[column]
			for span: Vector2i in spans: surface._add_overlay(column, span.x, span.y, Blocks.TIMBER)
		surface.data["_cavern_overlays"] = true


func _approach_height(p: Vector2, entry: Dictionary) -> float:
	return lerpf(DECK, float(entry.floor), smoothstep(335.0, float(entry.portal) - 4.0, p.length()))


## Half the width of a mouth's passage `along` its bearing: a 13 m opening in
## the cliff that widens as it nears the chamber.
func _entry_width(entry: Dictionary, along: float) -> float:
	return lerpf(26.0, 6.5, smoothstep(330.0, float(entry.portal), along)) + sin(along * 0.13) * 1.0


func _bridge_segment(a: Vector3, b: Vector3) -> void:
	var direction := Vector2(b.x - a.x, b.z - a.z)
	var length := direction.length()
	if length < 0.01: return
	var normal := Vector2(-direction.y, direction.x) / length
	var count := maxi(1, ceili(length * 8.0))
	for i in count + 1:
		var p := a.lerp(b, float(i) / count)
		var top := roundi(p.y * 4.0)
		for w in range(-12, 13):
			var at := Vector2(p.x, p.z) + normal * float(w) * 0.25
			_decks[Vector2i(floori(at.x * 4.0), floori(at.y * 4.0))] = top
		if rails_skip(Vector2(p.x, p.z)): continue
		for side: float in [-1.0, 1.0]:
			var edge := Vector2(p.x, p.z) + normal * side * (WIDTH * 0.5 + 0.25)
			var column := Vector2i(floori(edge.x * 4.0), floori(edge.y * 4.0))
			_rails[column] = [Vector2i(top + 2, top + 3), Vector2i(top + 6, top + 7)]
	# Posts and roof hangers, spaced independently of the fine voxel sampling.
	if (roundi(a.x * 4.0) + roundi(a.z * 4.0)) % 16 == 0:
		if rails_skip(Vector2(a.x, a.z)): return
		for side: float in [-1.0, 1.0]:
			var edge := Vector2(a.x, a.z) + normal * side * (WIDTH * 0.5 + 0.25)
			var column := Vector2i(floori(edge.x * 4.0), floori(edge.y * 4.0))
			_rails[column] = [Vector2i(roundi(a.y * 4), roundi(a.y * 4) + 8)]
			# Hangers to the vault only where the walkway is suspended, not on
			# the rock floor of a mouth's passage.
			if not grounded(a): supports.append(Vector3(edge.x, a.y, edge.y))


func _platform(at: Vector3, reach: float) -> void:
	var r := ceili(reach * 4.0)
	var center := Vector2i(roundi(at.x * 4.0), roundi(at.z * 4.0))
	for z in range(-r, r + 1):
		for x in range(-r, r + 1):
			if x * x + z * z <= r * r: _decks[center + Vector2i(x, z)] = roundi(at.y * 4.0)


## The walkway at `p` lies on the rock floor (a mouth's passage), not in the air.
func grounded(p: Vector3) -> bool:
	return floor_at(Vector2(p.x, p.z)) + 1.0 >= p.y - 1.5


func rails_skip(p: Vector2) -> bool:
	if p.length() < HUB_RADIUS - 0.4: return true
	for at in platforms:
		if p.distance_squared_to(Vector2(at.x, at.z)) < 4.0 * 4.0: return true
	return false


func guard_open(relative: Vector2, exits: Array) -> bool:
	for port: Dictionary in exits:
		var direction: Vector2 = port.direction
		var anchor: Vector2 = port.at
		if relative.dot(direction) > 0.0 and absf((relative - anchor).cross(direction)) < WIDTH * 0.5 + 0.05: return true
	return false


func _platform_rail(ring: Dictionary) -> void:
	var center: Vector3 = ring.center
	var reach := float(ring.radius) + 0.125
	var count := ceili(TAU * reach * 8.0)
	var top := roundi(center.y * 4.0)
	for i in count:
		var p := Vector2.from_angle(TAU * i / count) * reach
		if guard_open(p, ring.exits): continue
		var at := p + Vector2(center.x, center.z)
		var column := Vector2i(floori(at.x * 4.0), floori(at.y * 4.0))
		_rails[column] = [Vector2i(top + 2, top + 3), Vector2i(top + 6, top + 7)]
		if i % 24 == 0:
			_rails[column] = [Vector2i(top, top + 8)]


func _entry_for(p: Vector2) -> Dictionary:
	var distance := p.length()
	if distance < 300.0 or distance > 475.0: return {}
	for entry: Dictionary in entrances:
		var direction: Vector2 = entry.direction
		var along := p.dot(direction)
		# The passage ends at the cliff face: outside it is the baked yard.
		if along <= 300.0 or along > float(entry.portal) + 0.5: continue
		if absf(p.cross(direction)) < _entry_width(entry, along): return entry
	return {}


func _rim_at(p: Vector2) -> float:
	var a := p.angle()
	return RADIUS + sin(a * 3.0) * 14.0 + sin(a * 7.0 + 1.2) * 9.0


## In a mouth's passage, outside the chamber's own rim.
func in_passage(p: Vector2) -> bool:
	return p.length() > _rim_at(p) - 6.0 and not _entry_for(p).is_empty()


func inside(p: Vector2) -> bool:
	return p.length() < _rim_at(p) or not _entry_for(p).is_empty()


func intersects_cell(cx: int, cz: int) -> bool:
	var p := Vector2(cx * 16 + 8, cz * 16 + 8)
	if p.length() < RADIUS + 36.0: return true
	for entry in entrances:
		var direction: Vector2 = entry.direction
		if p.dot(direction) > 300.0 and p.dot(direction) < 460.0 and absf(p.cross(direction)) < 46.0: return true
		var a := fposmod(rad_to_deg(p.angle()) - float(entry.approach_angle), 360.0)
		if a < 29.0 and p.length() > 425.0 and p.length() < 505.0: return true
	return false


func ceiling_at(p: Vector2) -> float:
	var ground := surface.cell_height(floori(p.x), floori(p.y)) / 4.0
	var roof := minf(ground - 5.0, 122.0 + sin(p.x * 0.027) * 10.0 + cos(p.y * 0.031) * 12.0)
	var entry := _entry_for(p)
	var deck := DECK if entry.is_empty() else _approach_height(p, entry)
	if entry.is_empty():
		# The vault folds down into a broken shoreline instead of ending in
		# one tall vertical cylinder. Mouths keep their full walking clearance.
		var edge := smoothstep(_rim_at(p) - 42.0, _rim_at(p), p.length())
		roof = lerpf(roof, DECK + 17.0 + sin(p.angle() * 11.0) * 5.0, edge)
	# Clusters of tapering stalactites; bridges always retain headroom.
	var cell := Vector2i(floori(p.x / 32.0), floori(p.y / 32.0))
	if SurfaceMap.hash01(cell.x, cell.y, 547) > 0.7:
		var center := (Vector2(cell) + Vector2(0.35, 0.55)) * 32.0
		roof -= maxf(0.0, 1.0 - p.distance_to(center) / 5.0) * 24.0
	# A second, finer field of stalactites of every length.
	var fine := Vector2i(floori(p.x / 13.0), floori(p.y / 13.0))
	if SurfaceMap.hash01(fine.x, fine.y, 549) > 0.55:
		var tip := (Vector2(fine) + Vector2(SurfaceMap.hash01(fine.x, fine.y, 551), SurfaceMap.hash01(fine.x, fine.y, 553)) * 0.7 + Vector2(0.15, 0.15)) * 13.0
		var reach := lerpf(2.0, 4.0, SurfaceMap.hash01(fine.x, fine.y, 555))
		roof -= pow(maxf(0.0, 1.0 - p.distance_to(tip) / reach), 1.6) * lerpf(6.0, 18.0, SurfaceMap.hash01(fine.x, fine.y, 557))
	var top := floorf(maxf(deck + 9.0, roof))
	if not entry.is_empty():
		# The passage: an arched bore about 9.5 m high at the mouth, its vault
		# rising as it opens into the chamber.
		var direction: Vector2 = entry.direction
		var along := p.dot(direction)
		var k := absf(p.cross(direction)) / _entry_width(entry, along)
		var arch := sqrt(maxf(0.0, 1.0 - k * k))
		var inward := 1.0 - smoothstep(_rim_at(p) - 6.0, float(entry.portal) - 8.0, along)
		top = minf(top, floorf(deck + (3.0 + 6.5 * arch) + inward * 14.0))
	# Never thinner than 4 m of rock under the ground above (rivers cut deep
	# over the chamber's rim, the mouths run in under the cliff): no holes to
	# fall through from the Surface and no roofless trenches.
	var capped := minf(top, floorf(ground - 4.0))
	if not entry.is_empty() and capped <= floor_at(p) + 2.0 and ground < float(entry.floor) + 13.0 \
			and p.dot(entry.direction) > float(entry.portal) - 5.0:
		# The threshold between the gravel yard and the bore: too low for a
		# roof, so open to the sky like the yard (left solid, the fine terrain's
		# smoothing stood thin rock rods across the way in).
		return floorf(ground) + 30.0
	return capped


func floor_at(p: Vector2) -> float:
	var floor_y := 11.0 + sin(p.x * 0.047) * 3.0 + cos(p.y * 0.036) * 4.0 + sin((p.x + p.y) * 0.022) * 3.0
	var cell := Vector2i(floori(p.x / 38.0), floori(p.y / 38.0))
	if SurfaceMap.hash01(cell.x, cell.y, 563) > 0.65:
		var center := (Vector2(cell) + Vector2(0.6, 0.4)) * 38.0
		floor_y += maxf(0.0, 1.0 - p.distance_to(center) / 8.0) * 22.0
	var shore := smoothstep(_rim_at(p) - 32.0, _rim_at(p), p.length())
	floor_y = lerpf(floor_y, WATER + 9.0 + sin(p.angle() * 13.0) * 3.0, shore)
	var entry := _entry_for(p)
	if not entry.is_empty():
		# The passage floor is rock just under the timber walkway (nothing to
		# fall into, no water), breaking off as a ledge where the chamber opens.
		var walk := floorf(_approach_height(p, entry) - 0.25) - 1.0
		floor_y = lerpf(floor_y, walk, smoothstep(_rim_at(p) - 14.0, _rim_at(p) + 4.0, p.length()))
	return floorf(floor_y)


func contains_actor(p: Vector3) -> bool:
	var at := Vector2(p.x, p.z)
	return inside(at) and p.y < ceiling_at(at) + 0.5 and p.y >= floor_at(at) - 4.0


func walking_height(p: Vector3) -> float:
	var at := Vector2(p.x, p.z)
	var column := Vector2i(floori(p.x * 4.0), floori(p.z * 4.0))
	if _decks.has(column):
		var y := int(_decks[column]) / 4.0
		if p.y >= y - 3.0: return y
	return floor_at(at) + 1.0


func deck_top(p: Vector3) -> float:
	var column := Vector2i(floori(p.x * 4.0), floori(p.z * 4.0))
	if not _decks.has(column): return NAN
	return int(_decks[column]) / 4.0


func deep_inside(p: Vector3) -> bool:
	return contains_actor(p) and Vector2(p.x, p.z).length() < 290.0


func biome() -> BiomeDef:
	if _biome == null:
		_biome = Biomes.get_biome(Biomes.WOODS).duplicate() as BiomeDef
		_biome.biome_name = "The Rootwell"
		_biome.retain_day_sky = true
		_biome.indoor = true
		_biome.mood = 1.0
		_biome.sun_energy = 0.0
		_biome.ambient_energy = 0.65
		_biome.ambient_color = Color("8ca7c4")
		_biome.ambient_sky_contribution = 0.0
		_biome.fog_color = Color("142b3c")
		_biome.fog_density = 0.0015
		_biome.volumetric_fog_density = 0.0008
		_biome.fog_of_war_opacity = 0.0
		_biome.particle_color = Color(0.3, 0.7, 0.8, 0.3)
		_biome.particle_size = 0.025
		_biome.particle_hue_variation = 0.0
		_biome.torch_energy = 1.0
		_biome.exposure = 1.2
		# No SDFGI under the mountain: it re-scans the whole chamber as you go in
		# (heavy, and an NVIDIA RTX 50 driver threw a GPU exception there,
		# 2026-12-08); the cave is lit by its own lanterns, crystals and water.
		_biome.set_meta("no_gi", true)
	return _biome


func covers(x: int, z: int) -> bool:
	# Surface trees and packs above the roof remain part of the outdoor world.
	var p := Vector2(x + 0.5, z + 0.5)
	return not _entry_for(p).is_empty()


func shape(x: int, z: int, col: Array) -> bool:
	var p := Vector2(x + 0.5, z + 0.5)
	if not inside(p): return false
	# Massive irregular rock columns support the vault between the bridges:
	# hourglass shapes, flaring where they meet the lake and the vault.
	var open := pillar_opening(p)
	if open <= 0.0: return false
	var floor_y := int(floor_at(p))
	var ceiling := int(ceiling_at(p))
	if ceiling <= floor_y + 2: return false  # the vault comes down to the floor: solid rock
	if open < 1.0:
		var span := float(ceiling - floor_y - 1)
		var lo := floor_y + 1 + int(span * (0.5 - open * 0.5))
		var hi := floor_y + 1 + int(ceilf(span * (0.5 + open * 0.5)))
		if hi - lo < 2: return false
		col.append_array([lo, hi, 0])
		return true
	col.append_array([floor_y, floor_y + 1, SurfaceBlocks.RIVER_STONE, floor_y + 1, ceiling, 0])
	if floor_y > WATER - 2.0 and floor_y < DECK - 6.0 and SurfaceMap.hash01(x >> 2, z >> 2, 577) > 0.9:
		col.append_array([floor_y + 1, floor_y + 4, Blocks.BLUE_GLOW])
	return true


func is_pillar(p: Vector2) -> bool:
	return pillar_opening(p) <= 0.0


## How much of this column's height is open cave beside the pillars: 1 clear
## of them, 0 inside a pillar's waist, between where only the middle is open
## (a pillar's flared foot and crown).
func pillar_opening(p: Vector2) -> float:
	var open := 1.0
	for i in _pillars.size():
		var pillar := _pillars[i]
		var d := p.distance_to(pillar)
		if d > 22.0: continue
		var a := (p - pillar).angle()
		var waist := 8.0 + sin(p.x * 0.27 + p.y * 0.16) * 1.5 + sin(a * 5.0 + i) * 1.5 + sin(a * 3.0 - i * 2.0) * 1.0
		var k := (d - waist) / (waist * 1.1)
		if k <= 0.0: return 0.0
		if k < 1.0: open = minf(open, sqrt(k))
	return open

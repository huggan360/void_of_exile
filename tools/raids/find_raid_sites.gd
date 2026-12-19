extends Node
## Lists flat, quiet places for the raid entrances (RaidSites.SITES) per biome.
## godot_voxel_editor --headless --path . res://tools/raids/find_raid_sites.tscn
const WANT := {3: "Woods", 4: "Jungle", 7: "Fosen", 15: "Pale Ruins", 11: "Moonmoor", 10: "Deep Dark", 12: "Emberleaf"}

func _ready() -> void:
	var gen := IslandGenerator.new(WorldServer.MAP_SEED)
	var map := gen.map
	var towns: Array[Vector2] = []
	for s: Dictionary in map.data.get("settlements", []): towns.append(Vector2(s.center[0], s.center[1]))
	var found := {}
	for z in range(-1900, 1900, 12):
		for x in range(-1900, 1900, 12):
			var b := map.cell_biome(x, z)
			if not WANT.has(b): continue
			var at := Vector2(x, z)
			if not gen.enemies_allowed(at): continue
			var near_town := INF
			for t in towns: near_town = minf(near_town, at.distance_to(t))
			if near_town < 160.0: continue
			var low := INF
			var high := -INF
			var ok := true
			for r: float in [0.0, 6.0, 12.0]:
				for k in 8:
					var p := at + Vector2(cos(TAU * k / 8.0), sin(TAU * k / 8.0)) * r
					var px := floori(p.x)
					var pz := floori(p.y)
					if map.cell_biome(px, pz) != b or map.cell_water(px, pz) > 0: ok = false
					if map.cell_flags(px, pz) & (IslandGenerator.BUSY | SurfaceMap.CLEAR | SurfaceMap.BRIDGE): ok = false
					if map.cell_shape(px, pz) & (SurfaceMap.CLIFF | SurfaceMap.CLIFF_BASE): ok = false
					if gen.feature_at(px, pz) != null: ok = false
					var y := gen.ground_y(p.x, p.y)
					low = minf(low, y)
					high = maxf(high, y)
				if not ok: break
			if not ok or high - low > 1.6 or low < 10.5: continue
			if not found.has(b): found[b] = []
			found[b].append([high - low, near_town, x, z, gen.ground_y(x, z)])
	for b: int in found:
		var list: Array = found[b]
		list.sort_custom(func(a: Array, c: Array) -> bool: return a[0] + absf(a[1] - 380.0) * 0.004 < c[0] + absf(c[1] - 380.0) * 0.004)
		print("== %s (%d spots)" % [WANT[b], list.size()])
		for i in mini(6, list.size()): print("  at (%d, %d) y %.1f  bump %.2f  town %.0f m" % [list[i][2], list[i][3], list[i][4], list[i][0], list[i][1]])
	get_tree().quit()

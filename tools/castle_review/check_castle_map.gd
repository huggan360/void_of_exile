extends SceneTree
## The castle's grid must join both camps to the court, the alcoves and the
## throne hall, for any seed (barriers ignored). `--script` run, no autoloads needed.
func _init() -> void:
	var failed := false
	for seed_value in [0, 1, 2, 7, 1234, 3445221447, 2624946626]:
		var map := CastleMap.new(seed_value)
		for spawn in map.spawns:
			var seen := {}
			var queue: Array[Vector2i] = [Vector2i(floori(spawn.x), floori(spawn.z))]
			seen[queue[0]] = true
			while not queue.is_empty():
				var c: Vector2i = queue.pop_back()
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n := c + d
					if seen.has(n) or not map.walkable(n.x + 0.5, n.y + 0.5): continue
					seen[n] = true
					queue.append(n)
			for target: Vector3 in [CastleMap.BRIDGEHEAD, Vector3(0, 0, 0), CastleMap.COURT_CENTER, CastleMap.ALCOVES[0], CastleMap.ALCOVES[1], CastleMap.ARENA]:
				if not seen.has(Vector2i(floori(target.x), floori(target.z))):
					print("[castle-map] seed %d camp %s cannot reach %s" % [seed_value, spawn, target])
					failed = true
		print("[castle-map] seed %d camps %s ok=%s" % [seed_value, map.spawns, not failed])
	quit(1 if failed else 0)

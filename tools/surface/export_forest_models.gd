extends Node
## Export the source palettes for the CPU impostor baker. No rendering needed.

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var models := {}
	for biome_id: int in IslandGenerator.TREES:
		var biome := Biomes.get_biome(biome_id)
		var kinds := {}
		for group: Dictionary in IslandGenerator.TREES[biome_id]:
			for kind: String in group: kinds[kind] = true
		if biome_id in [Biomes.WOODS, Biomes.JUNGLE, Biomes.BLUELAY]:
			for kind: String in IslandGenerator.WATERSIDE: kinds[kind] = true
		if biome_id == Biomes.WOODS:
			for kind: String in IslandGenerator.MOUNT_TREES: kinds[kind] = true
		for kind: String in kinds:
			var prefab := ObstacleLibrary.get_prefab(kind)
			var colors: Array = []
			for slot in 256:
				var c := prefab.slot_color(slot, biome)
				colors.append([roundi(c.r * 255), roundi(c.g * 255), roundi(c.b * 255)])
			models["%s|%d" % [kind, biome_id]] = {source = "obstacles/" + kind + ".vox", voxel = prefab.voxel_size,
				size = [prefab.size.x, prefab.size.y, prefab.size.z], colors = colors}
	var file := FileAccess.open("/home/hugo/tmp/world-review/forest-models.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(models))
	print("Exported %d forest model palettes" % models.size())
	get_tree().quit()

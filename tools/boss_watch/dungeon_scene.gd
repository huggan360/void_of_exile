extends "res://scripts/main.gd"
## Offline preview of a dungeon's boss fight in its own generated dungeon.
@export var watched_dungeon := "afterlife"
## Winged dungeons (the Hollow Heart): watch this wing's courtier (its miniboss)
## instead of the dungeon's boss. -1 watches the boss.
@export var watched_wing := -1

func _parse_args() -> void:
	super._parse_args()
	_args.erase("online")
	_args["watch-dungeon"] = watched_dungeon
	if watched_wing >= 0:
		_args["watch-miniboss"] = "1"
		# The first seed whose run opens that wing.
		var definition := Dungeons.definition(watched_dungeon)
		for seed_value in range(1, 200):
			if DungeonLayout.new(definition, seed_value).wing == watched_wing:
				_args["seed"] = str(seed_value)
				break
